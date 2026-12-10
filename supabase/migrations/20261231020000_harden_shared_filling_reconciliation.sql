-- Settlement charges measured waste to the order that generated it, excludes
-- value physically returned to its source lot, and refuses unresolved surplus.
BEGIN;

CREATE OR REPLACE FUNCTION
public.settle_production_cost_standard(
  p_production_order_id uuid,
  p_labor_cost numeric,
  p_overhead_cost numeric,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  order_row
    public.production_orders%ROWTYPE;
  output_row
    public.production_outputs%ROWTYPE;
  existing_operation
    public.production_cost_settlement_operations%ROWTYPE;
  v_labor_cost numeric(18,4);
  v_overhead_cost numeric(18,4);
  v_material_cost numeric(18,4);
  v_total_cost numeric(18,4);
  v_unit_cost numeric(18,4);
  v_consumption_count integer;
  v_cost_id uuid;
  v_version integer;
  v_now timestamptz := now();
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE =
        'Production cost settlement requires an administrator.';
  END IF;

  IF p_production_order_id IS NULL THEN
    RAISE EXCEPTION
      'Production order is required.'
      USING ERRCODE = '22023';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION
      'Idempotency key is required.'
      USING ERRCODE = '22023';
  END IF;

  IF (
    p_labor_cost IS NULL
    OR p_overhead_cost IS NULL
    OR p_labor_cost < 0
    OR p_overhead_cost < 0
    OR p_labor_cost::text IN (
      'NaN',
      'Infinity',
      '-Infinity'
    )
    OR p_overhead_cost::text IN (
      'NaN',
      'Infinity',
      '-Infinity'
    )
  ) THEN
    RAISE EXCEPTION
      'Production costs must be finite non-negative values.'
      USING ERRCODE = '22023';
  END IF;

  v_labor_cost :=
    round(p_labor_cost, 4);

  v_overhead_cost :=
    round(p_overhead_cost, 4);

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      p_idempotency_key::text,
      0
    )
  );

  SELECT *
  INTO existing_operation
  FROM
    public.production_cost_settlement_operations
  WHERE idempotency_key =
    p_idempotency_key;

  IF FOUND THEN
    IF (
      existing_operation.production_order_id
        IS DISTINCT FROM
          p_production_order_id
      OR existing_operation.labor_cost
        IS DISTINCT FROM
          v_labor_cost
      OR existing_operation.overhead_cost
        IS DISTINCT FROM
          v_overhead_cost
    ) THEN
      RAISE EXCEPTION
        'Idempotency key was reused with different data.'
        USING ERRCODE = '23505';
    END IF;

    RETURN
      existing_operation.production_cost_id;
  END IF;

  SELECT *
  INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'Production order was not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF order_row.production_status
    IS DISTINCT FROM 'completed'
  THEN
    RAISE EXCEPTION
      'Production order must be completed.'
      USING ERRCODE = '23514';
  END IF;

  IF coalesce(
    order_row.produced_quantity,
    0
  ) <= 0 THEN
    RAISE EXCEPTION
      'Produced quantity must be positive.'
      USING ERRCODE = '23514';
  END IF;

  SELECT *
  INTO output_row
  FROM public.production_outputs
  WHERE production_order_id =
    order_row.id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'Production output was not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF output_row.quality_status
    IS DISTINCT FROM 'pending'
  THEN
    RAISE EXCEPTION
      'Production cost is frozen after quality disposition.'
      USING ERRCODE = '23514';
  END IF;

  PERFORM 1
  FROM
    public.production_order_consumptions
      AS consumption
  JOIN public.production_order_items
      AS item
    ON item.id =
      consumption.production_order_item_id
  WHERE item.production_order_id =
    order_row.id
  FOR UPDATE OF consumption;

  PERFORM 1
  FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.production_order_id = order_row.id
  FOR UPDATE;

  IF EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = order_row.id
      AND reservation.surplus_quantity > 0
      AND coalesce(reservation.surplus_disposition, 'unresolved') = 'unresolved'
  ) THEN
    RAISE EXCEPTION
      'Measured intermediate surplus must have a documented disposition before cost settlement.'
      USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = order_row.id
      AND reservation.reserved_value IS NULL
  ) THEN
    RAISE EXCEPTION
      'An intermediate-product source lot has no known value snapshot.'
      USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id =
      order_row.id
  ) OR EXISTS (
    SELECT 1
    FROM public.production_order_items
      AS item
    WHERE item.production_order_id =
      order_row.id
      AND (
        item.status
          IS DISTINCT FROM 'completed'
        OR item.consumed_quantity
          IS DISTINCT FROM
            coalesce((
              SELECT sum(consumption.quantity)
              FROM public.production_order_consumptions AS consumption
              WHERE consumption.production_order_item_id = item.id
            ), 0)
            + coalesce((
              SELECT sum(reservation.consumed_quantity)
              FROM public.production_order_product_lot_reservations AS reservation
              WHERE reservation.production_order_item_id = item.id
            ), 0)
      )
  ) THEN
    RAISE EXCEPTION
      'Production consumption is incomplete.'
      USING ERRCODE = '23514';
  END IF;

  SELECT
    round(
      coalesce((
        SELECT sum(consumption.total_cost)
        FROM public.production_order_consumptions AS consumption
        JOIN public.production_order_items AS item
          ON item.id = consumption.production_order_item_id
        WHERE item.production_order_id = order_row.id
      ), 0)
      + coalesce((
        SELECT sum(CASE
          WHEN reservation.surplus_disposition = 'returned_to_source'
            THEN reservation.consumed_value
          ELSE reservation.reserved_value
        END)
        FROM public.production_order_product_lot_reservations AS reservation
        WHERE reservation.production_order_id = order_row.id
      ), 0),
      4
    ),
    coalesce((
      SELECT count(*)::integer
      FROM public.production_order_consumptions AS consumption
      JOIN public.production_order_items AS item
        ON item.id = consumption.production_order_item_id
      WHERE item.production_order_id = order_row.id
    ), 0)
    + coalesce((
      SELECT count(*)::integer
      FROM public.production_order_product_lot_reservations AS reservation
      WHERE reservation.production_order_id = order_row.id
    ), 0)
  INTO v_material_cost, v_consumption_count;

  IF (
    v_consumption_count = 0
    OR v_material_cost IS NULL
  ) THEN
    RAISE EXCEPTION
      'Production order has no consumption snapshots.'
      USING ERRCODE = '23514';
  END IF;

  v_total_cost := round(
    v_material_cost +
      v_labor_cost +
      v_overhead_cost,
    4
  );

  v_unit_cost := round(
    v_total_cost /
      order_row.produced_quantity,
    4
  );

  SELECT
    cost.id,
    cost.calculation_version + 1
  INTO
    v_cost_id,
    v_version
  FROM public.production_costs
    AS cost
  WHERE cost.production_order_id =
    order_row.id;

  v_version := coalesce(
    v_version,
    1
  );

  INSERT INTO public.production_costs (
    production_order_id,
    material_cost,
    labor_cost,
    overhead_cost,
    total_cost,
    unit_cost,
    calculated_by,
    calculated_at,
    calculation_version,
    source_consumption_count
  )
  VALUES (
    order_row.id,
    v_material_cost,
    v_labor_cost,
    v_overhead_cost,
    v_total_cost,
    v_unit_cost,
    auth.uid(),
    v_now,
    v_version,
    v_consumption_count
  )
  ON CONFLICT (production_order_id)
  DO UPDATE
  SET
    material_cost =
      EXCLUDED.material_cost,
    labor_cost =
      EXCLUDED.labor_cost,
    overhead_cost =
      EXCLUDED.overhead_cost,
    total_cost =
      EXCLUDED.total_cost,
    unit_cost =
      EXCLUDED.unit_cost,
    calculated_by =
      EXCLUDED.calculated_by,
    calculated_at =
      EXCLUDED.calculated_at,
    calculation_version =
      EXCLUDED.calculation_version,
    source_consumption_count =
      EXCLUDED.source_consumption_count,
    updated_at = v_now
  RETURNING id
  INTO v_cost_id;

  INSERT INTO
    public.production_cost_history (
      production_cost_id,
      production_order_id,
      version,
      material_cost,
      labor_cost,
      overhead_cost,
      total_cost,
      unit_cost,
      source_consumption_count,
      calculated_by,
      calculated_at
    )
  VALUES (
    v_cost_id,
    order_row.id,
    v_version,
    v_material_cost,
    v_labor_cost,
    v_overhead_cost,
    v_total_cost,
    v_unit_cost,
    v_consumption_count,
    auth.uid(),
    v_now
  );

  UPDATE public.production_orders
  SET
    actual_cost = v_total_cost,
    updated_at = v_now
  WHERE id = order_row.id;

  UPDATE public.production_outputs
  SET
    unit_cost = v_unit_cost,
    total_cost = v_total_cost
  WHERE id = output_row.id;

  INSERT INTO
    public.production_cost_settlement_operations (
      idempotency_key,
      production_cost_id,
      production_order_id,
      production_output_id,
      calculation_version,
      material_cost,
      labor_cost,
      overhead_cost,
      total_cost,
      unit_cost,
      source_consumption_count,
      settled_by,
      settled_at
    )
  VALUES (
    p_idempotency_key,
    v_cost_id,
    order_row.id,
    output_row.id,
    v_version,
    v_material_cost,
    v_labor_cost,
    v_overhead_cost,
    v_total_cost,
    v_unit_cost,
    v_consumption_count,
    auth.uid(),
    v_now
  );

  RETURN v_cost_id;
END;
$$;
REVOKE ALL ON FUNCTION public.settle_production_cost_standard(uuid, numeric, numeric, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

-- Revalidate expiration atomically when physical withdrawal is confirmed.
CREATE OR REPLACE FUNCTION public.reject_expired_reserved_product_lot_withdrawals()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  PERFORM 1
  FROM public.production_order_product_lot_reservations AS reservation
  JOIN public.product_lots AS lot ON lot.id = reservation.product_lot_id
  WHERE reservation.id = ANY(NEW.reservation_ids)
    AND reservation.production_order_id = NEW.production_order_id
    AND reservation.withdrawal_status = 'reserved'
    AND lot.expiration_date IS NOT NULL
    AND lot.expiration_date < CURRENT_DATE
  ORDER BY lot.id
  FOR UPDATE OF lot;
  IF FOUND THEN
    RAISE EXCEPTION 'No se puede confirmar el retiro físico de un lote vencido.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.reject_expired_reserved_product_lot_withdrawals()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER reject_expired_reserved_product_lot_withdrawals
BEFORE INSERT ON public.production_order_product_lot_withdrawal_operations
FOR EACH ROW EXECUTE FUNCTION public.reject_expired_reserved_product_lot_withdrawals();

-- A source lot can be replenished only while its current location still meets
-- the prepared product's active use and storage policy.
CREATE OR REPLACE FUNCTION public.validate_returned_intermediate_surplus_location()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  source_lot public.product_lots%ROWTYPE;
  material_policy public.raw_materials%ROWTYPE;
  location_row public.inventory_locations%ROWTYPE;
BEGIN
  IF NEW.surplus_disposition IS DISTINCT FROM 'returned_to_source'
    OR OLD.surplus_disposition IS NOT DISTINCT FROM 'returned_to_source' THEN
    RETURN NEW;
  END IF;
  SELECT * INTO source_lot
  FROM public.product_lots AS lot
  WHERE lot.id = NEW.product_lot_id
  FOR UPDATE;
  IF NOT FOUND OR source_lot.inventory_location_id IS NULL THEN
    RAISE EXCEPTION 'El lote de origen no tiene una ubicación física compatible para recibir el sobrante.'
      USING ERRCODE = '23514';
  END IF;
  SELECT * INTO material_policy
  FROM public.raw_materials AS material
  WHERE material.prepared_product_id = source_lot.product_id
    AND material.default_storage_use = 'prepared_ingredient'
    AND material.required_storage_condition IS NOT NULL
  ORDER BY material.id
  LIMIT 1
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El producto intermedio no tiene una política de almacenamiento configurada.'
      USING ERRCODE = '23514';
  END IF;
  SELECT * INTO location_row
  FROM public.inventory_locations AS location
  WHERE location.id = source_lot.inventory_location_id
  FOR SHARE;
  IF NOT FOUND OR location_row.is_active IS DISTINCT FROM true
    OR location_row.deleted_at IS NOT NULL
    OR location_row.location_use IS DISTINCT FROM material_policy.default_storage_use
    OR location_row.storage_condition IS DISTINCT FROM material_policy.required_storage_condition THEN
    RAISE EXCEPTION 'La ubicación física del lote ya no es compatible; el sobrante permanece apartado.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.validate_returned_intermediate_surplus_location()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER validate_returned_intermediate_surplus_location
BEFORE UPDATE OF surplus_disposition
ON public.production_order_product_lot_reservations
FOR EACH ROW EXECUTE FUNCTION public.validate_returned_intermediate_surplus_location();

-- Protect the 50/50 recipe at the persisted completion transition, using
-- actual incorporated quantities rather than planned or withdrawn weights.
CREATE OR REPLACE FUNCTION public.validate_filling_batch_component_ratio()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  output_code text;
  ingredient_count integer;
  planned_min numeric;
  planned_max numeric;
  consumed_min numeric;
  consumed_max numeric;
BEGIN
  IF NEW.production_status IS DISTINCT FROM 'completed'
    OR OLD.production_status IS NOT DISTINCT FROM 'completed' THEN
    RETURN NEW;
  END IF;
  SELECT product.internal_code INTO output_code
  FROM public.recipes AS recipe
  JOIN public.products AS product ON product.id = recipe.product_id
  WHERE recipe.id = NEW.recipe_id;
  IF output_code IS DISTINCT FROM 'RELL-50-50-JAM-QUESO' THEN
    RETURN NEW;
  END IF;
  SELECT count(*)::integer, min(item.planned_quantity), max(item.planned_quantity),
    min(item.consumed_quantity), max(item.consumed_quantity)
  INTO ingredient_count, planned_min, planned_max, consumed_min, consumed_max
  FROM public.production_order_items AS item
  WHERE item.production_order_id = NEW.id;
  IF ingredient_count <> 2 OR planned_min IS DISTINCT FROM planned_max
    OR consumed_min IS NULL OR consumed_min IS DISTINCT FROM consumed_max THEN
    RAISE EXCEPTION 'El relleno 50/50 requiere incorporar cantidades iguales de jamón y queso.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.validate_filling_batch_component_ratio()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER validate_filling_batch_component_ratio
BEFORE UPDATE OF production_status ON public.production_orders
FOR EACH ROW EXECUTE FUNCTION public.validate_filling_batch_component_ratio();

COMMIT;
