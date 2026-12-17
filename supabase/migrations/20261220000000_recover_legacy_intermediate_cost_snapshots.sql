-- Recover one-time cost snapshots for Quality-released intermediate outputs
-- that predate production cost settlement. Quantities and Quality decisions
-- remain unchanged; values are reconstructed from the source order's actual
-- consumption snapshots and the measured output mass.

ALTER TABLE public.production_cost_settlement_operations
  ADD COLUMN recovery_reason text DEFAULT NULL,
  ADD CONSTRAINT production_cost_settlement_recovery_reason_check
    CHECK (recovery_reason IS NULL OR length(btrim(recovery_reason)) > 0);

CREATE OR REPLACE FUNCTION public.initialize_released_product_lot_value()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  output_total_cost numeric(18,4);
BEGIN
  IF NEW.unit_cost IS NULL OR (
    NEW.unit_cost IS NOT DISTINCT FROM OLD.unit_cost
    AND NEW.total_cost IS NOT DISTINCT FROM OLD.total_cost
  ) THEN
    RETURN NEW;
  END IF;

  SELECT coalesce(cost.total_cost, NEW.total_cost)
  INTO output_total_cost
  FROM (SELECT 1) AS singleton
  LEFT JOIN public.production_costs AS cost
    ON cost.production_order_id = NEW.production_order_id;

  IF output_total_cost IS NULL OR output_total_cost < 0 THEN
    RETURN NEW;
  END IF;

  -- Repair only missing snapshots on intermediate lots. The final reserved
  -- slice receives the rounding residual after the physical remainder, so all
  -- reservations plus the remaining lot value reconcile to the output cost.
  WITH reservation_allocations AS (
    SELECT
      reservation.id,
      lot.id AS lot_id,
      lot.initial_quantity,
      lot.quantity,
      reservation.reserved_quantity,
      reservation.consumed_quantity,
      reservation.surplus_quantity,
      row_number() OVER (
        PARTITION BY lot.id ORDER BY reservation.created_at, reservation.id
      ) AS reservation_number,
      count(*) OVER (PARTITION BY lot.id) AS reservation_count,
      sum(reservation.reserved_quantity) OVER (
        PARTITION BY lot.id ORDER BY reservation.created_at, reservation.id
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
      ) AS cumulative_quantity,
      coalesce(sum(reservation.reserved_quantity) OVER (
        PARTITION BY lot.id ORDER BY reservation.created_at, reservation.id
        ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
      ), 0) AS prior_quantity,
      round(output_total_cost * lot.quantity / lot.initial_quantity, 4)
        AS remaining_value
    FROM public.production_order_product_lot_reservations AS reservation
    JOIN public.product_lots AS lot ON lot.id = reservation.product_lot_id
    WHERE lot.production_output_id = NEW.id
      AND lot.initial_quantity > 0
      AND reservation.reserved_value IS NULL
      AND reservation.consumed_value IS NULL
      AND reservation.surplus_value IS NULL
      AND EXISTS (
        SELECT 1
        FROM public.recipe_items AS item
        WHERE item.product_id = lot.product_id
      )
  ), allocated_values AS (
    SELECT
      allocation.id,
      CASE
        WHEN allocation.reservation_number = allocation.reservation_count THEN
          output_total_cost - allocation.remaining_value
            - round(output_total_cost * allocation.prior_quantity
              / allocation.initial_quantity, 4)
        ELSE round(output_total_cost * allocation.cumulative_quantity
              / allocation.initial_quantity, 4)
          - round(output_total_cost * allocation.prior_quantity
              / allocation.initial_quantity, 4)
      END AS reserved_value,
      allocation.initial_quantity,
      allocation.consumed_quantity,
      allocation.surplus_quantity,
      allocation.reserved_quantity
    FROM reservation_allocations AS allocation
  )
  UPDATE public.production_order_product_lot_reservations AS reservation
  SET reserved_value = allocated.reserved_value,
      surplus_value = CASE
        WHEN allocated.consumed_quantity IS NULL THEN NULL
        WHEN allocated.surplus_quantity = allocated.reserved_quantity THEN
          allocated.reserved_value
        WHEN allocated.surplus_quantity = 0 THEN 0
        WHEN allocated.consumed_quantity = allocated.reserved_quantity THEN 0
        ELSE round(
          allocated.reserved_value * allocated.surplus_quantity
            / allocated.reserved_quantity,
          4
        )
      END,
      consumed_value = CASE
        WHEN allocated.consumed_quantity IS NULL THEN NULL
        ELSE allocated.reserved_value - coalesce(
          CASE
            WHEN allocated.surplus_quantity = allocated.reserved_quantity THEN
              allocated.reserved_value
            WHEN allocated.surplus_quantity = 0
              OR allocated.consumed_quantity = allocated.reserved_quantity THEN 0
            ELSE round(
              allocated.reserved_value * allocated.surplus_quantity
                / allocated.reserved_quantity,
              4
            )
          END,
          0
        )
      END
  FROM allocated_values AS allocated
  WHERE reservation.id = allocated.id;

  UPDATE public.product_lots AS lot
  SET remaining_value = round(
        output_total_cost - coalesce((
          SELECT sum(reservation.reserved_value)
          FROM public.production_order_product_lot_reservations AS reservation
          WHERE reservation.product_lot_id = lot.id
        ), 0),
        4
      ),
      updated_at = now()
  WHERE lot.production_output_id = NEW.id
    AND lot.remaining_value IS NULL
    AND lot.initial_quantity > 0
    AND lot.quantity <= lot.initial_quantity
    AND EXISTS (
      SELECT 1
      FROM public.recipe_items AS item
      WHERE item.product_id = lot.product_id
    );

  RETURN NEW;
END;
$function$;

ALTER FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid)
  RENAME TO settle_production_cost_standard;

REVOKE ALL ON FUNCTION public.settle_production_cost_standard(uuid, numeric, numeric, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.recover_legacy_intermediate_output_cost(
  p_production_order_id uuid,
  p_labor_cost numeric,
  p_overhead_cost numeric,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  output_row public.production_outputs%ROWTYPE;
  existing_operation public.production_cost_settlement_operations%ROWTYPE;
  material_cost numeric(18,4);
  labor_cost numeric(18,4);
  overhead_cost numeric(18,4);
  v_total_cost numeric(18,4);
  v_unit_cost numeric(18,4);
  output_quantity numeric(18,4);
  consumption_count integer;
  cost_id uuid;
  settled_at timestamptz := now();
  recovery_note constant text :=
    'One-time recovery of missing cost snapshots for a Quality-released legacy intermediate output.';
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production cost recovery requires an administrator.';
  END IF;

  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Production order and idempotency key are required.'
      USING ERRCODE = '22023';
  END IF;

  IF p_labor_cost IS NULL OR p_overhead_cost IS NULL
    OR p_labor_cost < 0 OR p_overhead_cost < 0
    OR p_labor_cost::text IN ('NaN', 'Infinity', '-Infinity')
    OR p_overhead_cost::text IN ('NaN', 'Infinity', '-Infinity') THEN
    RAISE EXCEPTION 'Production costs must be finite non-negative values.'
      USING ERRCODE = '22023';
  END IF;

  labor_cost := round(p_labor_cost, 4);
  overhead_cost := round(p_overhead_cost, 4);

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );

  SELECT * INTO existing_operation
  FROM public.production_cost_settlement_operations
  WHERE idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF existing_operation.production_order_id IS DISTINCT FROM p_production_order_id
      OR existing_operation.labor_cost IS DISTINCT FROM labor_cost
      OR existing_operation.overhead_cost IS DISTINCT FROM overhead_cost THEN
      RAISE EXCEPTION 'Idempotency key was reused with different data.'
        USING ERRCODE = '23505';
    END IF;
    RETURN existing_operation.production_cost_id;
  END IF;

  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002';
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'completed' THEN
    RAISE EXCEPTION 'Production order must be completed.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO output_row
  FROM public.production_outputs
  WHERE production_order_id = order_row.id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production output was not found.' USING ERRCODE = 'P0002';
  END IF;
  IF output_row.quality_status IS DISTINCT FROM 'released'
    OR output_row.mass_quantity_produced IS NULL
    OR output_row.mass_quantity_produced <= 0
    OR output_row.unit_cost IS NOT NULL
    OR output_row.total_cost IS NOT NULL
    OR EXISTS (
      SELECT 1 FROM public.production_costs AS cost
      WHERE cost.production_order_id = order_row.id
    ) THEN
    RAISE EXCEPTION
      'Recovery is limited to an unreconciled, Quality-released intermediate mass output.'
      USING ERRCODE = '23514';
  END IF;

  output_quantity := output_row.mass_quantity_produced;

  IF (
    SELECT count(*)
    FROM public.product_lots AS lot
    WHERE lot.production_output_id = output_row.id
      AND EXISTS (
        SELECT 1 FROM public.recipe_items AS item
        WHERE item.product_id = lot.product_id
      )
  ) <> 1 OR NOT EXISTS (
    SELECT 1 FROM public.product_lots AS lot
    WHERE lot.production_output_id = output_row.id
      AND lot.initial_quantity = output_quantity
      AND lot.quantity <= lot.initial_quantity
      AND EXISTS (
        SELECT 1 FROM public.recipe_items AS item
        WHERE item.product_id = lot.product_id
      )
  ) OR EXISTS (
    SELECT 1 FROM public.product_lots AS lot
    WHERE lot.production_output_id = output_row.id
      AND EXISTS (
        SELECT 1 FROM public.recipe_items AS item
        WHERE item.product_id = lot.product_id
      )
      AND (
        lot.remaining_value IS NOT NULL
        OR lot.quantity + coalesce((
          SELECT sum(reservation.reserved_quantity)
          FROM public.production_order_product_lot_reservations AS reservation
          WHERE reservation.product_lot_id = lot.id
        ), 0) <> lot.initial_quantity
        OR EXISTS (
          SELECT 1 FROM public.production_order_product_lot_reservations AS reservation
          WHERE reservation.product_lot_id = lot.id
            AND (
              reservation.reserved_value IS NOT NULL
              OR reservation.consumed_value IS NOT NULL
              OR reservation.surplus_value IS NOT NULL
            )
        )
      )
  ) THEN
    RAISE EXCEPTION
      'No legacy intermediate lot with missing value snapshots qualifies for recovery.'
      USING ERRCODE = '23514';
  END IF;

  PERFORM 1 FROM public.production_order_consumptions AS consumption
  JOIN public.production_order_items AS item
    ON item.id = consumption.production_order_item_id
  WHERE item.production_order_id = order_row.id
  FOR UPDATE OF consumption;

  PERFORM 1 FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.production_order_id = order_row.id
  FOR UPDATE;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    WHERE item.production_order_id = order_row.id
  ) OR EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    WHERE item.production_order_id = order_row.id
      AND (
        item.status IS DISTINCT FROM 'completed'
        OR item.consumed_quantity IS DISTINCT FROM
          coalesce((
            SELECT sum(consumption.quantity)
            FROM public.production_order_consumptions AS consumption
            WHERE consumption.production_order_item_id = item.id
          ), 0) + coalesce((
            SELECT sum(reservation.consumed_quantity)
            FROM public.production_order_product_lot_reservations AS reservation
            WHERE reservation.production_order_item_id = item.id
          ), 0)
      )
  ) OR EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = order_row.id
      AND reservation.reserved_value IS NULL
  ) THEN
    RAISE EXCEPTION 'Production consumption is incomplete or has unknown source value.'
      USING ERRCODE = '23514';
  END IF;

  SELECT round(
    coalesce((
      SELECT sum(consumption.total_cost)
      FROM public.production_order_consumptions AS consumption
      JOIN public.production_order_items AS item
        ON item.id = consumption.production_order_item_id
      WHERE item.production_order_id = order_row.id
    ), 0) + coalesce((
      SELECT sum(reservation.reserved_value)
      FROM public.production_order_product_lot_reservations AS reservation
      WHERE reservation.production_order_id = order_row.id
    ), 0),
    4
  ), coalesce((
    SELECT count(*)::integer
    FROM public.production_order_consumptions AS consumption
    JOIN public.production_order_items AS item
      ON item.id = consumption.production_order_item_id
    WHERE item.production_order_id = order_row.id
  ), 0) + coalesce((
    SELECT count(*)::integer
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = order_row.id
  ), 0)
  INTO material_cost, consumption_count;

  IF consumption_count = 0 OR material_cost IS NULL THEN
    RAISE EXCEPTION 'Production order has no consumption snapshots.'
      USING ERRCODE = '23514';
  END IF;

  v_total_cost := round(material_cost + labor_cost + overhead_cost, 4);
  v_unit_cost := round(v_total_cost / output_quantity, 4);

  INSERT INTO public.production_costs (
    production_order_id, material_cost, labor_cost, overhead_cost,
    total_cost, unit_cost, calculated_by, calculated_at,
    calculation_version, source_consumption_count
  ) VALUES (
    order_row.id, material_cost, labor_cost, overhead_cost,
    v_total_cost, v_unit_cost, auth.uid(), settled_at, 1, consumption_count
  ) RETURNING id INTO cost_id;

  INSERT INTO public.production_cost_history (
    production_cost_id, production_order_id, version,
    material_cost, labor_cost, overhead_cost, total_cost, unit_cost,
    source_consumption_count, calculated_by, calculated_at
  ) VALUES (
    cost_id, order_row.id, 1,
    material_cost, labor_cost, overhead_cost, v_total_cost, v_unit_cost,
    consumption_count, auth.uid(), settled_at
  );

  UPDATE public.production_orders
  SET actual_cost = v_total_cost, updated_at = settled_at
  WHERE id = order_row.id;

  UPDATE public.production_outputs AS target_output
  SET unit_cost = v_unit_cost,
      total_cost = v_total_cost
  WHERE target_output.id = output_row.id;

  INSERT INTO public.production_cost_settlement_operations (
    idempotency_key, production_cost_id, production_order_id,
    production_output_id, calculation_version, material_cost,
    labor_cost, overhead_cost, total_cost, unit_cost,
    source_consumption_count, settled_by, settled_at, recovery_reason
  ) VALUES (
    p_idempotency_key, cost_id, order_row.id,
    output_row.id, 1, material_cost,
    labor_cost, overhead_cost, v_total_cost, v_unit_cost,
    consumption_count, auth.uid(), settled_at, recovery_note
  );

  RETURN cost_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.recover_legacy_intermediate_output_cost(uuid, numeric, numeric, uuid)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.settle_production_cost(
  p_production_order_id uuid,
  p_labor_cost numeric,
  p_overhead_cost numeric,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  quality_state text;
BEGIN
  SELECT output.quality_status
  INTO quality_state
  FROM public.production_outputs AS output
  WHERE output.production_order_id = p_production_order_id;

  IF quality_state = 'released' THEN
    RETURN public.recover_legacy_intermediate_output_cost(
      p_production_order_id, p_labor_cost, p_overhead_cost, p_idempotency_key
    );
  END IF;

  RETURN public.settle_production_cost_standard(
    p_production_order_id, p_labor_cost, p_overhead_cost, p_idempotency_key
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid)
  TO authenticated;

REVOKE ALL ON FUNCTION public.settle_production_cost_standard(uuid, numeric, numeric, uuid)
  FROM PUBLIC, anon, service_role, authenticated;

COMMENT ON COLUMN public.production_cost_settlement_operations.recovery_reason IS
  'Non-null only when an administrator performs the constrained one-time recovery of a released legacy intermediate output with missing cost snapshots.';
