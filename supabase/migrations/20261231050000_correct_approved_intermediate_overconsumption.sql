BEGIN;

-- Keep the original manager approval as history while recording a controlled
-- correction when measured excess was withdrawn but not incorporated.
CREATE TABLE public.production_intermediate_consumption_corrections (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key uuid NOT NULL UNIQUE,
  production_order_id uuid NOT NULL
    REFERENCES public.production_orders(id) ON DELETE RESTRICT,
  production_order_item_id uuid NOT NULL
    REFERENCES public.production_order_items(id) ON DELETE RESTRICT,
  original_review_id uuid NOT NULL UNIQUE
    REFERENCES public.production_intermediate_consumption_reviews(id) ON DELETE RESTRICT,
  reservation_id uuid NOT NULL UNIQUE
    REFERENCES public.production_order_product_lot_reservations(id) ON DELETE RESTRICT,
  source_product_lot_id uuid NOT NULL
    REFERENCES public.product_lots(id) ON DELETE RESTRICT,
  recipe_quantity numeric(18,4) NOT NULL CHECK (recipe_quantity > 0),
  previous_incorporated_quantity numeric(18,4) NOT NULL,
  corrected_incorporated_quantity numeric(18,4) NOT NULL,
  returned_quantity numeric(18,4) NOT NULL CHECK (returned_quantity > 0),
  returned_value numeric(18,4) NOT NULL CHECK (returned_value >= 0),
  original_lot_number text NOT NULL,
  original_expiration_date date,
  original_review_reason text NOT NULL,
  correction_reason text NOT NULL CHECK (char_length(btrim(correction_reason)) BETWEEN 1 AND 500),
  conservation_evidence text NOT NULL CHECK (char_length(btrim(conservation_evidence)) BETWEEN 1 AND 500),
  corrected_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  corrected_at timestamptz NOT NULL DEFAULT now(),
  CHECK (previous_incorporated_quantity > corrected_incorporated_quantity),
  CHECK (corrected_incorporated_quantity = recipe_quantity),
  CHECK (previous_incorporated_quantity - corrected_incorporated_quantity = returned_quantity)
);

ALTER TABLE public.production_intermediate_consumption_corrections ENABLE ROW LEVEL SECURITY;
CREATE POLICY production_intermediate_consumption_corrections_admin_read
  ON public.production_intermediate_consumption_corrections
  FOR SELECT TO authenticated USING (public.is_admin(auth.uid()));
REVOKE ALL ON public.production_intermediate_consumption_corrections
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON public.production_intermediate_consumption_corrections TO authenticated;

CREATE FUNCTION public.correct_approved_production_intermediate_overconsumption_as_returned_surplus(
  p_production_order_item_id uuid,
  p_reservation_id uuid,
  p_correction_reason text,
  p_conservation_evidence text,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  existing_correction public.production_intermediate_consumption_corrections%ROWTYPE;
  item_row public.production_order_items%ROWTYPE;
  order_row public.production_orders%ROWTYPE;
  output_row public.production_outputs%ROWTYPE;
  review_row public.production_intermediate_consumption_reviews%ROWTYPE;
  reservation_row public.production_order_product_lot_reservations%ROWTYPE;
  source_lot public.product_lots%ROWTYPE;
  reservation_order_id uuid;
  family_slug text;
  correction_id uuid;
  excess_quantity numeric(18,4);
  corrected_quantity numeric(18,4);
  returned_value numeric(18,4);
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'La corrección del sobreconsumo requiere una cuenta administradora.';
  END IF;
  IF p_production_order_item_id IS NULL OR p_reservation_id IS NULL
    OR p_idempotency_key IS NULL
    OR NULLIF(btrim(p_correction_reason), '') IS NULL
    OR char_length(btrim(p_correction_reason)) > 500
    OR NULLIF(btrim(p_conservation_evidence), '') IS NULL
    OR char_length(btrim(p_conservation_evidence)) > 500 THEN
    RAISE EXCEPTION 'Indica el motivo de la corrección y la evidencia positiva de conservación.'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO existing_correction
  FROM public.production_intermediate_consumption_corrections
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_correction.production_order_item_id = p_production_order_item_id
      AND existing_correction.reservation_id = p_reservation_id
      AND existing_correction.correction_reason = btrim(p_correction_reason)
      AND existing_correction.conservation_evidence = btrim(p_conservation_evidence) THEN
      RETURN existing_correction.id;
    END IF;
    RAISE unique_violation USING MESSAGE = 'La clave de idempotencia ya se usó con otra corrección.';
  END IF;

  -- Use the same order/output/reservation/lot lock order as return and cost settlement.
  SELECT production_order_id INTO reservation_order_id
  FROM public.production_order_items
  WHERE id = p_production_order_item_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No se encontró el producto intermedio de la orden.' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = reservation_order_id
  FOR UPDATE;
  IF NOT FOUND OR order_row.production_status IS DISTINCT FROM 'completed' THEN
    RAISE EXCEPTION 'La orden debe estar completada para corregir el sobreconsumo.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO output_row
  FROM public.production_outputs
  WHERE production_order_id = order_row.id
  FOR UPDATE;
  IF NOT FOUND OR output_row.quality_status = 'released'
    OR EXISTS (SELECT 1 FROM public.product_lots WHERE production_output_id = output_row.id) THEN
    RAISE EXCEPTION 'La salida ya se liberó a inventario y no admite esta corrección.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO item_row
  FROM public.production_order_items
  WHERE id = p_production_order_item_id
    AND production_order_id = order_row.id
  FOR UPDATE;
  IF NOT FOUND OR item_row.product_id IS NULL OR item_row.raw_material_id IS NOT NULL THEN
    RAISE EXCEPTION 'No se encontró el producto intermedio de la orden.' USING ERRCODE = 'P0002';
  END IF;
  IF EXISTS (SELECT 1 FROM public.production_costs WHERE production_order_id = order_row.id)
    OR EXISTS (SELECT 1 FROM public.production_cost_settlement_operations WHERE production_order_id = order_row.id) THEN
    RAISE EXCEPTION 'El costo ya se cerró; la corrección debe resolverse antes del cierre de costos.' USING ERRCODE = '23514';
  END IF;

  SELECT family.slug INTO family_slug
  FROM public.products AS product
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  WHERE product.id = item_row.product_id;
  IF family_slug IS DISTINCT FROM 'ingredientes-preparados'
    OR item_row.consumed_quantity IS NULL
    OR item_row.consumed_quantity <= item_row.planned_quantity THEN
    RAISE EXCEPTION 'La orden no tiene un sobreconsumo vigente de producto intermedio.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO review_row
  FROM public.production_intermediate_consumption_reviews
  WHERE production_order_item_id = item_row.id
    AND production_order_id = order_row.id
    AND recipe_quantity = item_row.planned_quantity
    AND incorporated_quantity = item_row.consumed_quantity
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El sobreconsumo debe tener una revisión de Jefatura vigente antes de corregirlo.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO reservation_row
  FROM public.production_order_product_lot_reservations
  WHERE id = p_reservation_id
    AND production_order_id = order_row.id
    AND production_order_item_id = item_row.id
  FOR UPDATE;
  IF NOT FOUND OR reservation_row.consumed_quantity IS NULL
    OR reservation_row.consumed_quantity <= 0
    OR coalesce(reservation_row.surplus_quantity, 0) <> 0
    OR reservation_row.surplus_disposition IS NOT NULL
    OR reservation_row.reserved_value IS NULL
    OR reservation_row.consumed_value IS NULL
    OR reservation_row.surplus_value IS NULL
    OR reservation_row.consumed_value + reservation_row.surplus_value <> reservation_row.reserved_value THEN
    RAISE EXCEPTION 'Selecciona un lote de origen con retiro cerrado, sin otra disposición y con costo conocido.' USING ERRCODE = '23514';
  END IF;
  excess_quantity := round(item_row.consumed_quantity - item_row.planned_quantity, 4);
  IF excess_quantity <= 0 OR reservation_row.consumed_quantity < excess_quantity THEN
    RAISE EXCEPTION 'El lote elegido no contiene el sobrante completo que se desea devolver.' USING ERRCODE = '23514';
  END IF;
  corrected_quantity := reservation_row.consumed_quantity - excess_quantity;
  returned_value := CASE
    WHEN excess_quantity = reservation_row.reserved_quantity THEN reservation_row.reserved_value
    ELSE round(reservation_row.reserved_value * excess_quantity / reservation_row.reserved_quantity, 4)
  END;
  SELECT * INTO source_lot
  FROM public.product_lots
  WHERE id = reservation_row.product_lot_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No se encontró el lote original del retiro.' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.production_intermediate_consumption_corrections (
    idempotency_key, production_order_id, production_order_item_id,
    original_review_id, reservation_id, source_product_lot_id,
    recipe_quantity, previous_incorporated_quantity, corrected_incorporated_quantity,
    returned_quantity, returned_value, original_lot_number, original_expiration_date,
    original_review_reason, correction_reason, conservation_evidence, corrected_by
  ) VALUES (
    p_idempotency_key, order_row.id, item_row.id,
    review_row.id, reservation_row.id, source_lot.id,
    item_row.planned_quantity, item_row.consumed_quantity, item_row.planned_quantity,
    excess_quantity, returned_value, source_lot.lot_number, source_lot.expiration_date,
    review_row.reason, btrim(p_correction_reason), btrim(p_conservation_evidence), auth.uid()
  ) RETURNING id INTO correction_id;

  -- Re-open only this reservation so existing valuation and item-total triggers
  -- recalculate the incorporated and returned portions from the original snapshot.
  UPDATE public.production_order_product_lot_reservations
  SET consumed_quantity = NULL, surplus_quantity = NULL,
      consumed_value = NULL, surplus_value = NULL
  WHERE id = reservation_row.id;
  UPDATE public.production_order_product_lot_reservations
  SET consumed_quantity = corrected_quantity, surplus_quantity = excess_quantity
  WHERE id = reservation_row.id;

  IF (SELECT consumed_quantity FROM public.production_order_items WHERE id = item_row.id)
    IS DISTINCT FROM item_row.planned_quantity THEN
    RAISE EXCEPTION 'La cantidad corregida no concilia con lo incorporado al producto.' USING ERRCODE = '23514';
  END IF;

  PERFORM public.return_production_intermediate_surplus_to_source_lot(
    reservation_row.id, btrim(p_conservation_evidence)
  );
  RETURN correction_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.correct_approved_production_intermediate_overconsumption_as_returned_surplus(uuid, uuid, text, text, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.correct_approved_production_intermediate_overconsumption_as_returned_surplus(uuid, uuid, text, text, uuid)
  TO authenticated;

COMMIT;
