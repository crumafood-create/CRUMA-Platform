ALTER TABLE public.production_order_product_lot_reservations
  ADD COLUMN withdrawal_status text NOT NULL DEFAULT 'withdrawn'
    CHECK (withdrawal_status IN ('reserved', 'withdrawn')),
  ADD COLUMN physical_withdrawal_idempotency_key uuid,
  ADD COLUMN physically_withdrawn_at timestamptz,
  ADD COLUMN physically_withdrawn_by uuid REFERENCES public.profiles(id) ON DELETE RESTRICT;

CREATE FUNCTION public.require_prepared_product_physical_withdrawal_confirmation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  ingredient_family_slug text;
BEGIN
  SELECT family.slug INTO ingredient_family_slug
  FROM public.production_order_items AS item
  JOIN public.products AS product ON product.id = item.product_id
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  WHERE item.id = NEW.production_order_item_id;

  IF ingredient_family_slug = 'ingredientes-preparados'
    AND NEW.withdrawal_status IS DISTINCT FROM 'reserved' THEN
    RAISE EXCEPTION 'Confirma el retiro físico del producto preparado antes de marcarlo como retirado.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_order_prepared_product_requires_withdrawal_confirmation
  BEFORE INSERT ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.require_prepared_product_physical_withdrawal_confirmation();
REVOKE ALL ON FUNCTION public.require_prepared_product_physical_withdrawal_confirmation()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE VIEW public.inventory_product_lots_available_fefo
WITH (security_invoker = true) AS
SELECT lot.id,
  lot.product_id,
  lot.lot_number,
  greatest(lot.quantity - coalesce(reservation.reserved_quantity, 0), 0)::numeric(18,4) AS quantity,
  lot.quantity AS physical_quantity,
  lot.expiration_date,
  location.name AS location_name,
  lot.remaining_value
FROM public.product_lots AS lot
LEFT JOIN public.inventory_locations AS location ON location.id = lot.inventory_location_id
LEFT JOIN LATERAL (
  SELECT sum(active.reserved_quantity) AS reserved_quantity,
    sum(active.reserved_value) AS reserved_value
  FROM public.production_order_product_lot_reservations AS active
  WHERE active.product_lot_id = lot.id
    AND active.withdrawal_status = 'reserved'
) AS reservation ON true
WHERE lot.status = 'available'
  AND (lot.expiration_date IS NULL OR lot.expiration_date >= CURRENT_DATE)
  AND public.prepared_product_lot_has_quality_release(lot.id, lot.product_id)
  AND lot.quantity > coalesce(reservation.reserved_quantity, 0);

GRANT SELECT ON public.inventory_product_lots_available_fefo TO authenticated;

CREATE FUNCTION public.require_physical_intermediate_withdrawal_before_close()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.consumed_quantity IS NULL AND NEW.consumed_quantity IS NOT NULL
    AND OLD.withdrawal_status IS DISTINCT FROM 'withdrawn' THEN
    RAISE EXCEPTION 'Confirma el retiro físico de todos los lotes antes de cerrar la orden.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_order_product_lot_requires_physical_withdrawal
  BEFORE UPDATE OF consumed_quantity, surplus_quantity
  ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.require_physical_intermediate_withdrawal_before_close();
REVOKE ALL ON FUNCTION public.require_physical_intermediate_withdrawal_before_close()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.snapshot_intermediate_lot_reservation_value()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  prior_reserved_quantity numeric(18,4);
  available_quantity numeric(18,4);
  allocated_value numeric(18,4);
BEGIN
  SELECT * INTO lot
  FROM public.product_lots
  WHERE id = NEW.product_lot_id
  FOR UPDATE;
  IF NOT FOUND OR lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'Intermediate-product lot has no known value; resolve its production cost before consumption.'
      USING ERRCODE = '23514';
  END IF;
  SELECT coalesce(sum(reservation.reserved_quantity), 0)
  INTO prior_reserved_quantity
  FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.product_lot_id = lot.id
    AND reservation.withdrawal_status = 'reserved';
  available_quantity := lot.quantity - prior_reserved_quantity;
  IF available_quantity < NEW.reserved_quantity OR available_quantity <= 0 THEN
    RAISE EXCEPTION 'Intermediate-product lot has insufficient unreserved quantity.'
      USING ERRCODE = '23514';
  END IF;
  allocated_value := CASE
    WHEN NEW.reserved_quantity = available_quantity THEN lot.remaining_value
    ELSE round(lot.remaining_value * NEW.reserved_quantity / available_quantity, 4)
  END;
  NEW.reserved_value := allocated_value;
  UPDATE public.product_lots
  SET remaining_value = lot.remaining_value - allocated_value,
    updated_at = now()
  WHERE id = lot.id;
  RETURN NEW;
END;
$function$;

CREATE FUNCTION public.start_production_order_with_measured_product_withdrawals(
  p_production_order_id uuid,
  p_product_withdrawals jsonb,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  item_row public.production_order_items%ROWTYPE;
  lot_row public.product_lots%ROWTYPE;
  existing_operation public.production_order_lifecycle_operations%ROWTYPE;
  family_slug text;
  output_family_slug text;
  requested_quantity numeric(18,4);
  pending_quantity numeric(18,4);
  allocated_quantity numeric(18,4);
  already_reserved_quantity numeric(18,4);
  requested_withdrawals jsonb;
  stored_withdrawals jsonb;
  requested_count integer;
  distinct_count integer;
  allocation_count integer := 0;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production order start requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL
    OR p_product_withdrawals IS NULL
    OR jsonb_typeof(p_product_withdrawals) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_product_withdrawals) = 0 THEN
    RAISE EXCEPTION 'Registra el peso retirado de cada producto intermedio.'
      USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_product_withdrawals) AS entry(value)
    WHERE jsonb_typeof(entry.value) IS DISTINCT FROM 'object'
      OR NOT (entry.value ? 'productId')
      OR NOT (entry.value ? 'quantity')
  ) THEN
    RAISE EXCEPTION 'La lista de pesos retirados no es válida.'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    jsonb_agg(jsonb_build_object(
      'productId', input."productId",
      'quantity', input.quantity
    ) ORDER BY input."productId"),
    count(*)::integer,
    count(DISTINCT input."productId")::integer
  INTO requested_withdrawals, requested_count, distinct_count
  FROM jsonb_to_recordset(p_product_withdrawals)
    AS input("productId" uuid, quantity numeric);

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_product_withdrawals)
      AS input("productId" uuid, quantity numeric)
    WHERE input."productId" IS NULL
      OR input.quantity IS NULL
      OR input.quantity <= 0
      OR input.quantity::text IN ('NaN', 'Infinity', '-Infinity')
      OR input.quantity <> round(input.quantity, 4)
  ) OR requested_count <> distinct_count THEN
    RAISE EXCEPTION 'Cada retiro debe ser positivo, único por producto y tener hasta cuatro decimales.'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO existing_operation
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.production_order_id IS DISTINCT FROM p_production_order_id
      OR existing_operation.operation IS DISTINCT FROM 'start' THEN
      RAISE EXCEPTION 'Idempotency key was reused with different data.'
        USING ERRCODE = '23505';
    END IF;
    SELECT jsonb_agg(jsonb_build_object(
      'productId', stored.product_id,
      'quantity', stored.quantity
    ) ORDER BY stored.product_id)
    INTO stored_withdrawals
    FROM (
      SELECT lot.product_id, round(sum(reservation.reserved_quantity), 4) AS quantity
      FROM public.production_order_product_lot_reservations AS reservation
      JOIN public.product_lots AS lot ON lot.id = reservation.product_lot_id
      WHERE reservation.production_order_id = p_production_order_id
      GROUP BY lot.product_id
    ) AS stored;
    IF stored_withdrawals IS DISTINCT FROM requested_withdrawals THEN
      RAISE EXCEPTION 'Idempotency key was reused with different measured withdrawals.'
        USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;

  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;
  IF NOT FOUND OR order_row.production_status IS DISTINCT FROM 'released' THEN
    RAISE EXCEPTION 'Only released production orders can reserve intermediate product lots.'
      USING ERRCODE = '23514';
  END IF;

  SELECT family.slug INTO output_family_slug
  FROM public.recipes AS recipe
  JOIN public.products AS output_product ON output_product.id = recipe.product_id
  LEFT JOIN public.product_families AS family ON family.id = output_product.family_id
  WHERE recipe.id = order_row.recipe_id;

  PERFORM item.id
  FROM public.production_order_items AS item
  WHERE item.production_order_id = order_row.id
    AND item.product_id IS NOT NULL
  ORDER BY item.product_id, item.id
  FOR UPDATE OF item;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
  ) OR requested_count <> (
    SELECT count(*) FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
  ) OR EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_product_withdrawals)
      AS input("productId" uuid, quantity numeric)
    LEFT JOIN public.production_order_items AS item
      ON item.production_order_id = order_row.id
      AND item.product_id = input."productId"
    WHERE item.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Registra exactamente un retiro para cada producto intermedio de la orden.'
      USING ERRCODE = '22023';
  END IF;

  -- Lock all eligible lots in stable order; every concurrent order recalculates
  -- its FEFO assignment after the previous reservation commits.
  PERFORM lot.id
  FROM public.product_lots AS lot
  WHERE lot.product_id IN (
      SELECT item.product_id
      FROM public.production_order_items AS item
      WHERE item.production_order_id = order_row.id
        AND item.product_id IS NOT NULL
    )
    AND lot.status = 'available'
    AND lot.quantity > 0
    AND lot.remaining_value IS NOT NULL
    AND (lot.expiration_date IS NULL OR lot.expiration_date >= CURRENT_DATE)
    AND public.prepared_product_lot_has_quality_release(lot.id, lot.product_id)
  ORDER BY lot.product_id, lot.id
  FOR UPDATE OF lot;

  FOR item_row IN
    SELECT * FROM public.production_order_items AS item
    WHERE item.production_order_id = order_row.id
      AND item.product_id IS NOT NULL
    ORDER BY item.product_id
  LOOP
    SELECT input.quantity INTO requested_quantity
    FROM jsonb_to_recordset(p_product_withdrawals)
      AS input("productId" uuid, quantity numeric)
    WHERE input."productId" = item_row.product_id;
    pending_quantity := round(greatest(
      item_row.planned_quantity - coalesce(item_row.consumed_quantity, 0), 0
    ), 4);
    SELECT family.slug INTO family_slug
    FROM public.products AS product
    LEFT JOIN public.product_families AS family ON family.id = product.family_id
    WHERE product.id = item_row.product_id;

    IF requested_quantity < pending_quantity THEN
      RAISE EXCEPTION 'El retiro de % no puede ser menor que la cantidad requerida por receta (%).',
        item_row.product_id, pending_quantity
        USING ERRCODE = '23514';
    END IF;
    IF requested_quantity IS DISTINCT FROM pending_quantity
      AND (family_slug IS DISTINCT FROM 'ingredientes-preparados'
        OR output_family_slug IS NOT DISTINCT FROM 'ingredientes-preparados') THEN
      RAISE EXCEPTION 'El retiro de % debe coincidir con la cantidad pendiente de receta (%).',
        item_row.product_id, pending_quantity
        USING ERRCODE = '23514';
    END IF;

    pending_quantity := requested_quantity;
    FOR lot_row IN
      SELECT lot.*
      FROM public.product_lots AS lot
      WHERE lot.product_id = item_row.product_id
        AND lot.status = 'available'
        AND lot.quantity > 0
        AND lot.remaining_value IS NOT NULL
        AND (lot.expiration_date IS NULL OR lot.expiration_date >= CURRENT_DATE)
        AND public.prepared_product_lot_has_quality_release(lot.id, lot.product_id)
      ORDER BY lot.expiration_date NULLS LAST,
        lot.quantity ASC,
        lot.lot_number ASC,
        lot.id ASC
      FOR UPDATE OF lot
    LOOP
      EXIT WHEN pending_quantity <= 0;
      SELECT coalesce(sum(reservation.reserved_quantity), 0)
      INTO already_reserved_quantity
      FROM public.production_order_product_lot_reservations AS reservation
      WHERE reservation.product_lot_id = lot_row.id
        AND reservation.withdrawal_status = 'reserved';
      allocated_quantity := least(
        greatest(lot_row.quantity - already_reserved_quantity, 0),
        pending_quantity
      );
      IF allocated_quantity <= 0 THEN CONTINUE; END IF;

      INSERT INTO public.production_order_product_lot_reservations (
        production_order_id,
        production_order_item_id,
        product_lot_id,
        reserved_quantity,
        created_by,
        withdrawal_status
      ) VALUES (
        order_row.id,
        item_row.id,
        lot_row.id,
        allocated_quantity,
        auth.uid(),
        'reserved'
      );
      pending_quantity := round(pending_quantity - allocated_quantity, 4);
      allocation_count := allocation_count + 1;
    END LOOP;

    IF pending_quantity > 0 THEN
      RAISE EXCEPTION
        'Saldo costeado insuficiente para el producto intermedio %. Faltan % unidades base.',
        item_row.product_id, pending_quantity
        USING ERRCODE = '23514';
    END IF;
  END LOOP;

  IF allocation_count = 0 THEN
    RAISE EXCEPTION 'La orden no tiene cantidades pendientes de producto intermedio.'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.transition_production_order_lifecycle(
    order_row.id, 'start', NULL, p_idempotency_key
  );
  RETURN order_row.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.start_production_order_with_measured_product_withdrawals(uuid, jsonb, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.start_production_order_with_measured_product_withdrawals(uuid, jsonb, uuid)
  TO authenticated;

CREATE TABLE public.production_order_product_lot_withdrawal_operations (
  idempotency_key uuid PRIMARY KEY,
  production_order_id uuid NOT NULL
    REFERENCES public.production_orders(id) ON DELETE RESTRICT,
  reservation_ids uuid[] NOT NULL,
  created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (cardinality(reservation_ids) > 0)
);
ALTER TABLE public.production_order_product_lot_withdrawal_operations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.production_order_product_lot_withdrawal_operations
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.confirm_production_order_product_lot_withdrawals(
  p_production_order_id uuid,
  p_reservation_ids uuid[],
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  reservation_row public.production_order_product_lot_reservations%ROWTYPE;
  existing_operation public.production_order_product_lot_withdrawal_operations%ROWTYPE;
  expected_ids uuid[];
  requested_ids uuid[];
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Physical product withdrawal requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL
    OR p_reservation_ids IS NULL OR cardinality(p_reservation_ids) = 0
    OR array_position(p_reservation_ids, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'Confirma los lotes asignados antes de registrar su retiro físico.'
      USING ERRCODE = '22023';
  END IF;

  SELECT array_agg(id ORDER BY id) INTO requested_ids
  FROM (SELECT DISTINCT unnest(p_reservation_ids) AS id) AS ids;
  IF cardinality(requested_ids) <> cardinality(p_reservation_ids) THEN
    RAISE EXCEPTION 'Cada lote reservado debe confirmarse una sola vez.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO order_row FROM public.production_orders
  WHERE id = p_production_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO existing_operation
  FROM public.production_order_product_lot_withdrawal_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.production_order_id IS DISTINCT FROM p_production_order_id
      OR existing_operation.reservation_ids IS DISTINCT FROM requested_ids THEN
      RAISE EXCEPTION 'La clave de idempotencia se reutilizó con otros lotes.' USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'in_progress' THEN
    RAISE EXCEPTION 'Solo una orden en producción puede confirmar el retiro físico.'
      USING ERRCODE = '23514';
  END IF;

  SELECT array_agg(reservation.id ORDER BY reservation.id) INTO expected_ids
  FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.production_order_id = p_production_order_id
    AND reservation.withdrawal_status = 'reserved';
  IF expected_ids IS NULL OR expected_ids IS DISTINCT FROM requested_ids THEN
    RAISE EXCEPTION 'Confirma exactamente los lotes FEFO que se reservaron para esta orden.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.production_order_product_lot_withdrawal_operations (
    idempotency_key, production_order_id, reservation_ids, created_by
  ) VALUES (p_idempotency_key, p_production_order_id, requested_ids, auth.uid());

  FOR reservation_row IN
    SELECT reservation.*
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.id = ANY(requested_ids)
      AND reservation.production_order_id = p_production_order_id
      AND reservation.withdrawal_status = 'reserved'
    ORDER BY reservation.product_lot_id
    FOR UPDATE
  LOOP
    UPDATE public.product_lots AS lot
    SET quantity = lot.quantity - reservation_row.reserved_quantity,
      status = CASE WHEN lot.quantity = reservation_row.reserved_quantity THEN 'depleted' ELSE lot.status END,
      updated_at = now()
    WHERE lot.id = reservation_row.product_lot_id
      AND lot.quantity >= reservation_row.reserved_quantity
      AND lot.status = 'available';
    IF NOT FOUND THEN
      RAISE EXCEPTION 'El saldo físico del lote % ya no cubre su reserva.', reservation_row.product_lot_id
        USING ERRCODE = '23514';
    END IF;
    UPDATE public.production_order_product_lot_reservations
    SET withdrawal_status = 'withdrawn',
      physical_withdrawal_idempotency_key = p_idempotency_key,
      physically_withdrawn_at = now(),
      physically_withdrawn_by = auth.uid()
    WHERE id = reservation_row.id;
  END LOOP;
  RETURN p_production_order_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.confirm_production_order_product_lot_withdrawals(uuid, uuid[], uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.confirm_production_order_product_lot_withdrawals(uuid, uuid[], uuid)
  TO authenticated;

CREATE FUNCTION public.complete_production_order_with_measured_intermediate_output(
  p_production_order_id uuid,
  p_actual_mass_quantity numeric,
  p_lot_surpluses jsonb,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  reservation_row public.production_order_product_lot_reservations%ROWTYPE;
  existing_output public.production_outputs%ROWTYPE;
  existing_completion public.production_mass_output_completion_operations%ROWTYPE;
  input_surplus record;
  requested_surpluses jsonb;
  stored_surpluses jsonb;
  input_count integer;
  distinct_count integer;
  reservation_count integer;
  output_product_id uuid;
  output_id uuid;
  family_slug text;
  unit_code text;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production completion requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL
    OR p_actual_mass_quantity IS NULL OR p_actual_mass_quantity <= 0
    OR p_actual_mass_quantity::text IN ('NaN', 'Infinity', '-Infinity')
    OR p_actual_mass_quantity <> round(p_actual_mass_quantity, 4)
    OR p_lot_surpluses IS NULL
    OR jsonb_typeof(p_lot_surpluses) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Los datos de cierre del producto intermedio no son válidos.'
      USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(p_lot_surpluses) AS entry(value)
    WHERE jsonb_typeof(entry.value) IS DISTINCT FROM 'object'
      OR NOT (entry.value ? 'product_lot_id')
      OR NOT (entry.value ? 'surplus_quantity')
  ) THEN
    RAISE EXCEPTION 'La lista de sobrantes por lote no es válida.'
      USING ERRCODE = '22023';
  END IF;
  SELECT
    jsonb_agg(jsonb_build_object(
      'product_lot_id', input.product_lot_id,
      'surplus_quantity', input.surplus_quantity
    ) ORDER BY input.product_lot_id),
    count(*)::integer,
    count(DISTINCT input.product_lot_id)::integer
  INTO requested_surpluses, input_count, distinct_count
  FROM jsonb_to_recordset(p_lot_surpluses)
    AS input(product_lot_id uuid, surplus_quantity numeric);
  IF EXISTS (
    SELECT 1 FROM jsonb_to_recordset(p_lot_surpluses)
      AS input(product_lot_id uuid, surplus_quantity numeric)
    WHERE input.product_lot_id IS NULL
      OR input.surplus_quantity IS NULL
      OR input.surplus_quantity < 0
      OR input.surplus_quantity::text IN ('NaN', 'Infinity', '-Infinity')
      OR input.surplus_quantity <> round(input.surplus_quantity, 4)
  ) OR input_count <> distinct_count THEN
    RAISE EXCEPTION 'Cada sobrante debe ser no negativo, único por lote y tener hasta cuatro decimales.'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO existing_output
  FROM public.production_outputs
  WHERE production_order_id = order_row.id
    AND mass_quantity_produced IS NOT NULL;
  IF FOUND THEN
    SELECT * INTO existing_completion
    FROM public.production_mass_output_completion_operations
    WHERE production_order_id = order_row.id;
    SELECT jsonb_agg(jsonb_build_object(
      'product_lot_id', reservation.product_lot_id,
      'surplus_quantity', reservation.surplus_quantity
    ) ORDER BY reservation.product_lot_id)
    INTO stored_surpluses
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = order_row.id;
    IF existing_output.mass_quantity_produced IS DISTINCT FROM p_actual_mass_quantity
      OR existing_completion.idempotency_key IS DISTINCT FROM p_idempotency_key
      OR stored_surpluses IS DISTINCT FROM requested_surpluses THEN
      RAISE unique_violation USING MESSAGE = 'Intermediate output was already completed with different data.';
    END IF;
    RETURN existing_output.id;
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'in_progress' THEN
    RAISE EXCEPTION 'Production order must be in progress.' USING ERRCODE = '23514';
  END IF;
  SELECT recipe.product_id INTO output_product_id
  FROM public.recipes AS recipe WHERE recipe.id = order_row.recipe_id;
  SELECT family.slug, unit.code INTO family_slug, unit_code
  FROM public.products AS product
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  JOIN public.units_of_measure AS unit ON unit.id = product.unit_of_measure_id
  WHERE product.id = output_product_id;
  IF output_product_id IS NULL OR unit_code IS DISTINCT FROM 'kg'
    OR NOT (
      family_slug = 'ingredientes-preparados'
      OR EXISTS (
        SELECT 1 FROM public.recipe_items AS ingredient
        WHERE ingredient.product_id = output_product_id
      )
    ) THEN
    RAISE EXCEPTION 'La orden no produce un producto intermedio medido en kg.'
      USING ERRCODE = '23514';
  END IF;

  SELECT count(*)::integer INTO reservation_count
  FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.production_order_id = order_row.id;
  IF reservation_count = 0 OR input_count <> reservation_count THEN
    RAISE EXCEPTION 'Registra el sobrante de cada lote retirado.'
      USING ERRCODE = '22023';
  END IF;

  FOR reservation_row IN
    SELECT * FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = order_row.id
    ORDER BY reservation.product_lot_id
    FOR UPDATE
  LOOP
    IF reservation_row.withdrawal_status IS DISTINCT FROM 'withdrawn' THEN
      RAISE EXCEPTION 'Confirma el retiro físico de todos los lotes antes de cerrar la orden.'
        USING ERRCODE = '23514';
    END IF;
    SELECT input.surplus_quantity INTO input_surplus
    FROM jsonb_to_recordset(p_lot_surpluses)
      AS input(product_lot_id uuid, surplus_quantity numeric)
    WHERE input.product_lot_id = reservation_row.product_lot_id;
    IF NOT FOUND OR reservation_row.consumed_quantity IS NOT NULL
      OR input_surplus.surplus_quantity > reservation_row.reserved_quantity THEN
      RAISE EXCEPTION 'El sobrante no concilia con el retiro del lote %.',
        reservation_row.product_lot_id
        USING ERRCODE = '23514';
    END IF;
    UPDATE public.production_order_product_lot_reservations
    SET consumed_quantity = reservation_row.reserved_quantity - input_surplus.surplus_quantity,
        surplus_quantity = input_surplus.surplus_quantity
    WHERE id = reservation_row.id;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    WHERE item.production_order_id = order_row.id
      AND item.status IS DISTINCT FROM 'completed'
  ) THEN
    RAISE EXCEPTION 'Todos los ingredientes deben quedar conciliados antes del cierre.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.production_outputs (
    production_order_id, product_id, quantity_produced,
    mass_quantity_produced, quality_status
  ) VALUES (order_row.id, output_product_id, 1, p_actual_mass_quantity, 'pending')
  RETURNING id INTO output_id;
  UPDATE public.production_order_product_lot_reservations
  SET surplus_destination_output_id = output_id
  WHERE surplus_disposition = 'reuse'
    AND surplus_destination_production_order_id = order_row.id;
  UPDATE public.production_orders
  SET production_status = 'completed', completed_at = now(), updated_at = now()
  WHERE id = order_row.id;
  INSERT INTO public.production_mass_output_completion_operations (
    idempotency_key, production_order_id, production_output_id,
    actual_mass_quantity, completed_by
  ) VALUES (
    p_idempotency_key, order_row.id, output_id,
    p_actual_mass_quantity, auth.uid()
  );
  RETURN output_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.complete_production_order_with_measured_intermediate_output(uuid, numeric, jsonb, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.complete_production_order_with_measured_intermediate_output(uuid, numeric, jsonb, uuid)
  TO authenticated;
