-- Keep measured intermediate product differences auditable, return recovered
-- quantities to their source lot without extending expiry, and gate Quality
-- release on unresolved surplus or unreviewed consumption above recipe.

ALTER TABLE public.production_order_product_lot_reservations
  DROP CONSTRAINT production_mass_surplus_disposition_check;

ALTER TABLE public.production_order_product_lot_reservations
  ADD CONSTRAINT production_mass_surplus_disposition_check CHECK (
    (surplus_disposition IS NULL
      AND surplus_disposition_reason IS NULL
      AND surplus_disposition_at IS NULL
      AND surplus_disposition_by IS NULL
      AND surplus_destination_production_order_id IS NULL
      AND surplus_destination_output_id IS NULL
      AND surplus_destination_product_lot_id IS NULL)
    OR
    (surplus_quantity IS NOT NULL
      AND surplus_quantity > 0
      AND surplus_disposition_at IS NOT NULL
      AND surplus_disposition_by IS NOT NULL
      AND (
        (surplus_disposition IN ('waste', 'unresolved', 'returned_to_source')
          AND surplus_disposition_reason IS NOT NULL
          AND surplus_destination_production_order_id IS NULL
          AND surplus_destination_output_id IS NULL
          AND (surplus_destination_product_lot_id IS NULL
            OR (surplus_disposition = 'returned_to_source'
              AND surplus_destination_product_lot_id = product_lot_id)))
        OR
        (surplus_disposition = 'reuse'
          AND surplus_disposition_reason IS NULL
          AND surplus_destination_production_order_id IS NOT NULL
          AND (surplus_destination_product_lot_id IS NULL
            OR surplus_destination_output_id IS NOT NULL))
      ))
  );

CREATE TABLE public.production_intermediate_consumption_reviews (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key uuid NOT NULL UNIQUE,
  production_order_id uuid NOT NULL
    REFERENCES public.production_orders(id) ON DELETE RESTRICT,
  production_order_item_id uuid NOT NULL UNIQUE
    REFERENCES public.production_order_items(id) ON DELETE RESTRICT,
  recipe_quantity numeric(18,4) NOT NULL CHECK (recipe_quantity > 0),
  incorporated_quantity numeric(18,4) NOT NULL,
  reason text NOT NULL CHECK (char_length(btrim(reason)) BETWEEN 1 AND 500),
  reviewed_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  reviewed_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (incorporated_quantity > recipe_quantity)
);

ALTER TABLE public.production_intermediate_consumption_reviews ENABLE ROW LEVEL SECURITY;
CREATE POLICY production_intermediate_consumption_reviews_admin_read
  ON public.production_intermediate_consumption_reviews
  FOR SELECT TO authenticated USING (public.is_admin(auth.uid()));
REVOKE ALL ON public.production_intermediate_consumption_reviews
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.production_intermediate_consumption_reviews TO authenticated;

CREATE FUNCTION public.approve_production_intermediate_overconsumption(
  p_production_order_item_id uuid,
  p_reason text,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  item_row public.production_order_items%ROWTYPE;
  order_row public.production_orders%ROWTYPE;
  existing_review public.production_intermediate_consumption_reviews%ROWTYPE;
  output_row public.production_outputs%ROWTYPE;
  product_family_slug text;
  review_id uuid;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'La revisión de sobreconsumo requiere una cuenta administradora.';
  END IF;
  IF p_production_order_item_id IS NULL OR p_idempotency_key IS NULL
    OR NULLIF(btrim(p_reason), '') IS NULL OR char_length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'Indica el motivo de la revisión del sobreconsumo.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO item_row FROM public.production_order_items
  WHERE id = p_production_order_item_id FOR UPDATE;
  IF NOT FOUND OR item_row.product_id IS NULL OR item_row.raw_material_id IS NOT NULL THEN
    RAISE EXCEPTION 'No se encontró el producto intermedio de la orden.' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO order_row FROM public.production_orders
  WHERE id = item_row.production_order_id FOR UPDATE;
  IF order_row.production_status IS DISTINCT FROM 'completed' THEN
    RAISE EXCEPTION 'La orden debe estar completada antes de revisar el sobreconsumo.' USING ERRCODE = '23514';
  END IF;
  SELECT family.slug INTO product_family_slug
  FROM public.products AS product
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  WHERE product.id = item_row.product_id;
  IF product_family_slug IS DISTINCT FROM 'ingredientes-preparados'
    OR item_row.consumed_quantity IS NULL
    OR item_row.consumed_quantity <= item_row.planned_quantity THEN
    RAISE EXCEPTION 'La cantidad incorporada no supera la receta del ingrediente preparado.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO existing_review
  FROM public.production_intermediate_consumption_reviews
  WHERE production_order_item_id = item_row.id;
  IF FOUND THEN
    IF existing_review.idempotency_key = p_idempotency_key
      AND existing_review.production_order_id = order_row.id
      AND existing_review.recipe_quantity = item_row.planned_quantity
      AND existing_review.incorporated_quantity = item_row.consumed_quantity
      AND existing_review.reason = btrim(p_reason) THEN
      RETURN existing_review.id;
    END IF;
    RAISE unique_violation USING MESSAGE = 'El sobreconsumo ya tiene una revisión registrada.';
  END IF;

  SELECT * INTO output_row FROM public.production_outputs
  WHERE production_order_id = order_row.id FOR UPDATE;
  IF NOT FOUND OR output_row.quality_status = 'released'
    OR EXISTS (SELECT 1 FROM public.product_lots WHERE production_output_id = output_row.id) THEN
    RAISE EXCEPTION 'La salida ya fue liberada y no admite revisión de sobreconsumo.' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.production_intermediate_consumption_reviews (
    idempotency_key, production_order_id, production_order_item_id,
    recipe_quantity, incorporated_quantity, reason, reviewed_by
  ) VALUES (
    p_idempotency_key, order_row.id, item_row.id,
    item_row.planned_quantity, item_row.consumed_quantity, btrim(p_reason), auth.uid()
  ) RETURNING id INTO review_id;
  RETURN review_id;
END;
$function$;

CREATE FUNCTION public.return_production_intermediate_surplus_to_source_lot(
  p_reservation_id uuid,
  p_conservation_evidence text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  reservation_row public.production_order_product_lot_reservations%ROWTYPE;
  source_lot public.product_lots%ROWTYPE;
  output_row public.production_outputs%ROWTYPE;
  order_row public.production_orders%ROWTYPE;
  reservation_order_id uuid;
  product_family_slug text;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'La devolución al lote requiere una cuenta administradora.';
  END IF;
  IF p_reservation_id IS NULL OR NULLIF(btrim(p_conservation_evidence), '') IS NULL
    OR char_length(btrim(p_conservation_evidence)) > 500 THEN
    RAISE EXCEPTION 'Registra evidencia positiva de conservación para devolver el sobrante.' USING ERRCODE = '22023';
  END IF;
  -- Match cost settlement's lock order: order, output, reservation, source lot.
  -- Read the order id without locking first so this transaction never holds a
  -- reservation while waiting for settlement's order/output locks.
  SELECT production_order_id INTO reservation_order_id
  FROM public.production_order_product_lot_reservations
  WHERE id = p_reservation_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No se encontro la reserva del sobrante.' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO order_row FROM public.production_orders
  WHERE id = reservation_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No se encontro la orden del sobrante.' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO output_row FROM public.production_outputs AS output
  WHERE output.production_order_id = order_row.id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No se encontro la salida de produccion.' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO reservation_row FROM public.production_order_product_lot_reservations
  WHERE id = p_reservation_id FOR UPDATE;
  IF NOT FOUND OR reservation_row.production_order_id IS DISTINCT FROM order_row.id THEN
    RAISE EXCEPTION 'La reserva ya no pertenece a la orden indicada.' USING ERRCODE = '23514';
  END IF;
  IF reservation_row.surplus_disposition = 'returned_to_source'
    AND reservation_row.surplus_disposition_reason = btrim(p_conservation_evidence) THEN
    RETURN reservation_row.id;
  END IF;
  IF NOT FOUND OR reservation_row.surplus_quantity IS NULL
    OR reservation_row.surplus_quantity <= 0 OR reservation_row.consumed_quantity IS NULL
    OR reservation_row.surplus_value IS NULL
    OR reservation_row.surplus_disposition NOT IN ('unresolved')
       AND reservation_row.surplus_disposition IS NOT NULL THEN
    RAISE EXCEPTION 'El sobrante debe estar pendiente de decisión y conservar su costo de origen.' USING ERRCODE = '23514';
  END IF;
  IF output_row.quality_status = 'released' THEN
    RAISE EXCEPTION 'La salida ya fue liberada; no se puede devolver el sobrante al lote.' USING ERRCODE = '23514';
  END IF;
  SELECT family.slug INTO product_family_slug
  FROM public.production_order_items AS item
  JOIN public.products AS product ON product.id = item.product_id
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  WHERE item.id = reservation_row.production_order_item_id;
  IF order_row.production_status IS DISTINCT FROM 'completed'
    OR product_family_slug IS DISTINCT FROM 'ingredientes-preparados' THEN
    RAISE EXCEPTION 'Solo se puede devolver al origen el sobrante cerrado de un ingrediente preparado.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO source_lot FROM public.product_lots
  WHERE id = reservation_row.product_lot_id FOR UPDATE;
  IF NOT FOUND OR source_lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'No se encontró el lote original o su costo no está disponible.' USING ERRCODE = '23514';
  END IF;

  UPDATE public.product_lots
  SET quantity = quantity + reservation_row.surplus_quantity,
      remaining_value = remaining_value + reservation_row.surplus_value,
      status = CASE WHEN status = 'depleted' THEN 'available' ELSE status END,
      updated_at = now()
  WHERE id = source_lot.id;
  INSERT INTO public.inventory_movements (
    item_type, item_id, product_id, movement_type, quantity,
    reference_type, reference_id, warehouse_id, created_by, notes
  ) VALUES (
    'product', source_lot.product_id, source_lot.product_id, 'entry',
    reservation_row.surplus_quantity,
    'production_intermediate_surplus_return', reservation_row.id,
    source_lot.warehouse_id, auth.uid(), btrim(p_conservation_evidence)
  );
  UPDATE public.production_order_product_lot_reservations
  SET surplus_disposition = 'returned_to_source',
      surplus_disposition_reason = btrim(p_conservation_evidence),
      surplus_disposition_at = now(),
      surplus_disposition_by = auth.uid(),
      surplus_destination_product_lot_id = source_lot.id
  WHERE id = reservation_row.id;
  RETURN reservation_row.id;
END;
$function$;

CREATE FUNCTION public.record_production_intermediate_surplus_unresolved(
  p_reservation_id uuid,
  p_reason text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  reservation_row public.production_order_product_lot_reservations%ROWTYPE;
  product_family_slug text;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'La conciliación requiere una cuenta administradora.';
  END IF;
  IF p_reservation_id IS NULL OR NULLIF(btrim(p_reason), '') IS NULL
    OR char_length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'Registra el motivo de la diferencia pendiente.' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO reservation_row FROM public.production_order_product_lot_reservations
  WHERE id = p_reservation_id FOR UPDATE;
  IF FOUND AND reservation_row.surplus_disposition = 'unresolved'
    AND reservation_row.surplus_disposition_reason = btrim(p_reason) THEN
    RETURN reservation_row.id;
  END IF;
  IF NOT FOUND OR reservation_row.surplus_quantity IS NULL
    OR reservation_row.surplus_quantity <= 0 OR reservation_row.consumed_quantity IS NULL
    OR reservation_row.surplus_disposition IS NOT NULL THEN
    RAISE EXCEPTION 'El sobrante ya tiene un destino o no está disponible.' USING ERRCODE = '23514';
  END IF;
  SELECT family.slug INTO product_family_slug
  FROM public.production_order_items AS item
  JOIN public.products AS product ON product.id = item.product_id
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  WHERE item.id = reservation_row.production_order_item_id;
  IF product_family_slug IS DISTINCT FROM 'ingredientes-preparados' THEN
    RAISE EXCEPTION 'La diferencia sin resolver debe pertenecer a un ingrediente preparado.' USING ERRCODE = '23514';
  END IF;
  UPDATE public.production_order_product_lot_reservations
  SET surplus_disposition = 'unresolved',
      surplus_disposition_reason = btrim(p_reason),
      surplus_disposition_at = now(),
      surplus_disposition_by = auth.uid()
  WHERE id = reservation_row.id;
  RETURN reservation_row.id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.dispose_production_mass_surplus_as_waste(
  p_reservation_id uuid,
  p_reason text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  reservation public.production_order_product_lot_reservations%ROWTYPE;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Production surplus disposition requires an administrator.';
  END IF;
  IF p_reservation_id IS NULL OR NULLIF(btrim(p_reason), '') IS NULL
    OR char_length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'Indica el sobrante y el motivo del descarte.' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO reservation FROM public.production_order_product_lot_reservations
  WHERE id = p_reservation_id FOR UPDATE;
  IF FOUND AND reservation.surplus_disposition = 'waste'
    AND reservation.surplus_disposition_reason = btrim(p_reason) THEN
    RETURN reservation.id;
  END IF;
  IF NOT FOUND OR reservation.surplus_quantity IS NULL OR reservation.surplus_quantity <= 0
    OR reservation.consumed_quantity IS NULL
    OR reservation.surplus_disposition NOT IN ('unresolved')
       AND reservation.surplus_disposition IS NOT NULL THEN
    RAISE EXCEPTION 'El sobrante debe estar pendiente de decisión.' USING ERRCODE = '23514';
  END IF;
  UPDATE public.production_order_product_lot_reservations
  SET surplus_disposition = 'waste', surplus_disposition_reason = btrim(p_reason),
      surplus_disposition_at = now(), surplus_disposition_by = auth.uid()
  WHERE id = reservation.id;
  RETURN reservation.id;
END;
$function$;

CREATE FUNCTION public.guard_prepared_intermediate_quality_release()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  order_id uuid;
BEGIN
  IF NEW.quality_status IS DISTINCT FROM 'released'
    OR OLD.quality_status IS NOT DISTINCT FROM 'released' THEN
    RETURN NEW;
  END IF;
  order_id := NEW.production_order_id;

  IF EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations AS reservation
    JOIN public.production_order_items AS item
      ON item.id = reservation.production_order_item_id
    JOIN public.products AS product ON product.id = item.product_id
    JOIN public.product_families AS family ON family.id = product.family_id
    WHERE reservation.production_order_id = order_id
      AND family.slug = 'ingredientes-preparados'
      AND reservation.surplus_quantity > 0
      AND (reservation.surplus_disposition IS NULL
        OR reservation.surplus_disposition NOT IN ('waste', 'returned_to_source'))
  ) THEN
    RAISE EXCEPTION 'Calidad no puede liberar: hay sobrante de producto intermedio sin disposición resuelta.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.production_order_items AS item
    JOIN public.products AS product ON product.id = item.product_id
    JOIN public.product_families AS family ON family.id = product.family_id
    WHERE item.production_order_id = order_id
      AND family.slug = 'ingredientes-preparados'
      AND item.consumed_quantity > item.planned_quantity
      AND NOT EXISTS (
        SELECT 1 FROM public.production_intermediate_consumption_reviews AS review
        WHERE review.production_order_item_id = item.id
          AND review.production_order_id = order_id
          AND review.recipe_quantity = item.planned_quantity
          AND review.incorporated_quantity = item.consumed_quantity
      )
  ) THEN
    RAISE EXCEPTION 'Calidad no puede liberar: el sobreconsumo requiere revisión del Jefe de Producción.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_output_guard_prepared_intermediate_release
  BEFORE UPDATE OF quality_status ON public.production_outputs
  FOR EACH ROW EXECUTE FUNCTION public.guard_prepared_intermediate_quality_release();

CREATE UNIQUE INDEX inventory_movements_intermediate_surplus_return_once
  ON public.inventory_movements (reference_type, reference_id)
  WHERE reference_type = 'production_intermediate_surplus_return';

REVOKE ALL ON FUNCTION public.approve_production_intermediate_overconsumption(uuid, text, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.approve_production_intermediate_overconsumption(uuid, text, uuid)
  TO authenticated;
REVOKE ALL ON FUNCTION public.return_production_intermediate_surplus_to_source_lot(uuid, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.return_production_intermediate_surplus_to_source_lot(uuid, text)
  TO authenticated;
REVOKE ALL ON FUNCTION public.record_production_intermediate_surplus_unresolved(uuid, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_production_intermediate_surplus_unresolved(uuid, text)
  TO authenticated;
