-- Keep a value balance on manufactured lots and carry its cost through
-- intermediate-product reservations into the consuming production order.

-- Intermediate recipes such as the 50/50 filling are measured in kilograms,
-- so their production plans need fractional quantities. Finished-piece orders
-- retain their integer rule. Recreate the two dependent MRP views around the
-- type change so their public contracts and grants remain intact.
DROP VIEW public.mrp_purchase_requirements;
DROP VIEW public.mrp_requirements;
DROP VIEW public.business_production_rates;

ALTER TABLE public.production_orders
  ALTER COLUMN planned_quantity TYPE numeric(18,4)
  USING planned_quantity::numeric(18,4);

ALTER TABLE public.production_order_lifecycle_operations
  ALTER COLUMN planned_quantity TYPE numeric(18,4)
  USING planned_quantity::numeric(18,4);

CREATE VIEW public.mrp_requirements AS
SELECT
  material.id AS raw_material_id,
  material.name AS raw_material_name,
  sum(recipe_item.quantity * production_order.planned_quantity) AS required_quantity
FROM public.production_orders AS production_order
JOIN public.recipes AS recipe
  ON recipe.id = production_order.recipe_id
JOIN public.recipe_items AS recipe_item
  ON recipe_item.recipe_id = recipe.id
JOIN public.raw_materials AS material
  ON material.id = recipe_item.raw_material_id
WHERE production_order.production_status IN ('released', 'in_progress')
GROUP BY material.id, material.name
ORDER BY material.name;
ALTER VIEW public.mrp_requirements OWNER TO postgres;
GRANT ALL ON TABLE public.mrp_requirements TO anon, authenticated, service_role;

CREATE VIEW public.mrp_purchase_requirements AS
SELECT
  requirements.raw_material_id,
  requirements.raw_material_name,
  requirements.required_quantity,
  coalesce(stock.quantity, 0::numeric) AS available_quantity,
  greatest(requirements.required_quantity - coalesce(stock.quantity, 0::numeric), 0::numeric)
    AS purchase_quantity
FROM public.mrp_requirements AS requirements
LEFT JOIN public.inventory_stock_by_item AS stock
  ON stock.item_type = 'raw_material'
  AND stock.item_id = requirements.raw_material_id
WHERE greatest(requirements.required_quantity - coalesce(stock.quantity, 0::numeric), 0::numeric) > 0::numeric
ORDER BY requirements.raw_material_name;
ALTER VIEW public.mrp_purchase_requirements OWNER TO postgres;
GRANT ALL ON TABLE public.mrp_purchase_requirements TO anon, authenticated, service_role;

CREATE VIEW public.business_production_rates
WITH (security_invoker = true)
AS
SELECT
  created_at::date AS day,
  planned_quantity::numeric AS planned,
  coalesce(produced_quantity, 0)::numeric AS produced,
  production_status AS status
FROM public.production_orders;
ALTER VIEW public.business_production_rates OWNER TO postgres;
REVOKE ALL ON TABLE public.business_production_rates FROM anon;
GRANT SELECT ON TABLE public.business_production_rates TO authenticated, service_role;

DROP FUNCTION public.create_production_order_draft(uuid, integer, text, uuid);

CREATE FUNCTION public.create_production_order_draft(
  p_recipe_id uuid,
  p_planned_quantity numeric,
  p_notes text,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  recipe_row public.recipes%ROWTYPE;
  existing_operation public.production_order_lifecycle_operations%ROWTYPE;
  v_notes text;
  v_order_id uuid;
  v_item_count integer;
  v_is_intermediate boolean;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production order creation requires an administrator.';
  END IF;
  IF p_recipe_id IS NULL THEN
    RAISE EXCEPTION 'Production recipe is required.' USING ERRCODE = '22023';
  END IF;
  IF p_planned_quantity IS NULL OR p_planned_quantity <= 0
    OR p_planned_quantity::text IN ('NaN', 'Infinity', '-Infinity')
    OR p_planned_quantity <> round(p_planned_quantity, 4) THEN
    RAISE EXCEPTION 'Planned quantity must be a positive finite value.' USING ERRCODE = '22023';
  END IF;
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Idempotency key is required.' USING ERRCODE = '22023';
  END IF;

  v_notes := NULLIF(btrim(p_notes), '');
  IF char_length(v_notes) > 500 THEN
    RAISE EXCEPTION 'Production order notes cannot exceed 500 characters.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO existing_operation
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.operation IS DISTINCT FROM 'create'
      OR existing_operation.recipe_id IS DISTINCT FROM p_recipe_id
      OR existing_operation.planned_quantity IS DISTINCT FROM p_planned_quantity
      OR existing_operation.notes IS DISTINCT FROM v_notes THEN
      RAISE EXCEPTION 'Idempotency key was reused with different data.' USING ERRCODE = '23505';
    END IF;
    RETURN existing_operation.production_order_id;
  END IF;

  SELECT * INTO recipe_row
  FROM public.recipes
  WHERE id = p_recipe_id AND coalesce(is_active, true)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production recipe was not found or is inactive.' USING ERRCODE = 'P0002';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.recipe_items WHERE recipe_id = recipe_row.id
  ) THEN
    RAISE EXCEPTION 'Production recipe has no items.' USING ERRCODE = '23514';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.recipe_items AS ingredient
    WHERE ingredient.product_id = recipe_row.product_id
  ) INTO v_is_intermediate;
  IF NOT v_is_intermediate AND p_planned_quantity <> trunc(p_planned_quantity) THEN
    RAISE EXCEPTION 'Finished-product order quantities must be whole pieces.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.production_orders (
    production_number, recipe_id, production_status, planned_quantity,
    produced_quantity, notes, created_by
  ) VALUES (
    'OP-' || upper(replace(p_idempotency_key::text, '-', '')),
    recipe_row.id, 'draft', p_planned_quantity, 0, v_notes, auth.uid()
  ) RETURNING id INTO v_order_id;

  INSERT INTO public.production_order_items (
    production_order_id, raw_material_id, product_id, planned_quantity,
    consumed_quantity, status
  )
  SELECT
    v_order_id, recipe_item.raw_material_id, recipe_item.product_id,
    round(recipe_item.quantity * p_planned_quantity / recipe_row.yield_quantity, 4),
    0, 'pending'
  FROM public.recipe_items AS recipe_item
  WHERE recipe_item.recipe_id = recipe_row.id;
  GET DIAGNOSTICS v_item_count = ROW_COUNT;
  IF v_item_count = 0 THEN
    RAISE EXCEPTION 'Production recipe has no items.' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.production_order_lifecycle_operations (
    idempotency_key, production_order_id, operation, recipe_id,
    planned_quantity, notes, previous_status, new_status, performed_by
  ) VALUES (
    p_idempotency_key, v_order_id, 'create', recipe_row.id,
    p_planned_quantity, v_notes, NULL, 'draft', auth.uid()
  );
  RETURN v_order_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.create_production_order_draft(uuid, numeric, text, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.create_production_order_draft(uuid, numeric, text, uuid)
  TO authenticated;

ALTER TABLE public.product_lots
  ADD COLUMN remaining_value numeric(18,4),
  ADD CONSTRAINT product_lots_remaining_value_check
    CHECK (remaining_value IS NULL OR remaining_value >= 0);

UPDATE public.product_lots AS lot
SET remaining_value = round(
  coalesce(cost.total_cost, output.total_cost, lot.initial_quantity * output.unit_cost)
    * lot.quantity / nullif(lot.initial_quantity, 0),
  4
)
FROM public.production_outputs AS output
LEFT JOIN public.production_costs AS cost
  ON cost.production_order_id = output.production_order_id
WHERE output.id = lot.production_output_id
  AND output.unit_cost IS NOT NULL
  AND lot.initial_quantity > 0
  AND lot.quantity <= lot.initial_quantity
  AND EXISTS (
    SELECT 1 FROM public.recipe_items AS item
    WHERE item.product_id = lot.product_id
  );

CREATE OR REPLACE VIEW public.inventory_product_lots_fefo
WITH (security_invoker = true) AS
SELECT product_lot.id,
  product_lot.product_id,
  product_lot.lot_number,
  product_lot.quantity,
  product_lot.expiration_date,
  inventory_location.name AS location_name,
  product_lot.remaining_value
FROM public.product_lots AS product_lot
LEFT JOIN public.inventory_locations AS inventory_location
  ON inventory_location.id = product_lot.inventory_location_id
WHERE product_lot.quantity > 0
  AND product_lot.status = 'available'
  AND (product_lot.expiration_date IS NULL
    OR product_lot.expiration_date >= CURRENT_DATE)
  AND EXISTS (
    SELECT 1 FROM public.production_outputs AS production_output
    WHERE production_output.id = product_lot.production_output_id
      AND production_output.quality_status = 'released'
  )
ORDER BY product_lot.expiration_date NULLS LAST, product_lot.created_at;

ALTER TABLE public.production_order_product_lot_reservations
  ADD COLUMN reserved_value numeric(18,4),
  ADD COLUMN consumed_value numeric(18,4),
  ADD COLUMN surplus_value numeric(18,4),
  ADD CONSTRAINT production_order_product_lot_reservation_values_check
    CHECK (
      (reserved_value IS NULL AND consumed_value IS NULL AND surplus_value IS NULL)
      OR (
        reserved_value IS NOT NULL AND reserved_value >= 0
        AND (
          (consumed_value IS NULL AND surplus_value IS NULL)
          OR (
            consumed_value IS NOT NULL AND consumed_value >= 0
            AND surplus_value IS NOT NULL AND surplus_value >= 0
            AND consumed_value + surplus_value = reserved_value
          )
        )
      )
    );

CREATE OR REPLACE FUNCTION public.initialize_product_lot_value()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  output_unit_cost numeric(18,4);
BEGIN
  IF NEW.remaining_value IS NULL AND NEW.production_output_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.recipe_items AS item
      WHERE item.product_id = NEW.product_id
    ) THEN
    SELECT output.unit_cost
    INTO output_unit_cost
    FROM public.production_outputs AS output
    WHERE output.id = NEW.production_output_id;

    IF output_unit_cost IS NOT NULL THEN
      NEW.remaining_value := round(
        coalesce((
          SELECT cost.total_cost
          FROM public.production_outputs AS output
          JOIN public.production_costs AS cost
            ON cost.production_order_id = output.production_order_id
          WHERE output.id = NEW.production_output_id
        ), (
          SELECT output.total_cost
          FROM public.production_outputs AS output
          WHERE output.id = NEW.production_output_id
        ), NEW.initial_quantity * output_unit_cost)
          * NEW.quantity / nullif(NEW.initial_quantity, 0),
        4
      );
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER product_lots_initialize_value
  BEFORE INSERT ON public.product_lots
  FOR EACH ROW EXECUTE FUNCTION public.initialize_product_lot_value();

CREATE OR REPLACE FUNCTION public.initialize_released_product_lot_value()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF NEW.unit_cost IS NOT NULL AND (
    NEW.unit_cost IS DISTINCT FROM OLD.unit_cost
    OR NEW.total_cost IS DISTINCT FROM OLD.total_cost
  ) THEN
    UPDATE public.product_lots AS lot
    SET remaining_value = round(
      coalesce((
        SELECT cost.total_cost
        FROM public.production_costs AS cost
        WHERE cost.production_order_id = NEW.production_order_id
      ), NEW.total_cost, lot.initial_quantity * NEW.unit_cost),
      4
    )
    WHERE lot.production_output_id = NEW.id
      AND lot.remaining_value IS NULL
      AND lot.quantity = lot.initial_quantity
      AND EXISTS (
        SELECT 1 FROM public.recipe_items AS item
        WHERE item.product_id = lot.product_id
      );
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_outputs_initialize_lot_value
  AFTER UPDATE OF unit_cost, total_cost ON public.production_outputs
  FOR EACH ROW EXECUTE FUNCTION public.initialize_released_product_lot_value();

CREATE OR REPLACE FUNCTION public.snapshot_intermediate_lot_reservation_value()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  before_quantity numeric(18,4);
  allocated_value numeric(18,4);
BEGIN
  SELECT * INTO lot
  FROM public.product_lots
  WHERE id = NEW.product_lot_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Intermediate-product lot was not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF lot.remaining_value IS NULL THEN
    RAISE EXCEPTION
      'Intermediate-product lot has no known value; resolve its production cost before consumption.'
      USING ERRCODE = '23514';
  END IF;

  before_quantity := lot.quantity + NEW.reserved_quantity;
  IF before_quantity <= 0 THEN
    RAISE EXCEPTION 'Intermediate-product lot value cannot be allocated.'
      USING ERRCODE = '23514';
  END IF;

  allocated_value := CASE
    WHEN lot.quantity = 0 THEN lot.remaining_value
    ELSE round(lot.remaining_value * NEW.reserved_quantity / before_quantity, 4)
  END;

  NEW.reserved_value := allocated_value;
  UPDATE public.product_lots
  SET remaining_value = lot.remaining_value - allocated_value,
      updated_at = now()
  WHERE id = lot.id;

  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_order_product_lot_reservation_value
  BEFORE INSERT ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.snapshot_intermediate_lot_reservation_value();

CREATE OR REPLACE FUNCTION public.allocate_intermediate_reservation_value()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.consumed_quantity IS NULL AND NEW.consumed_quantity IS NOT NULL THEN
    IF NEW.reserved_value IS NULL THEN
      NEW.consumed_value := NULL;
      NEW.surplus_value := NULL;
    ELSE
      NEW.surplus_value := CASE
        WHEN NEW.surplus_quantity = NEW.reserved_quantity THEN NEW.reserved_value
        ELSE round(NEW.reserved_value * NEW.surplus_quantity / NEW.reserved_quantity, 4)
      END;
      NEW.consumed_value := NEW.reserved_value - NEW.surplus_value;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_order_product_lot_reservation_close_value
  BEFORE UPDATE OF consumed_quantity, surplus_quantity
  ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.allocate_intermediate_reservation_value();

CREATE OR REPLACE FUNCTION public.complete_intermediate_order_item_from_reservations()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  order_item_id uuid;
  total_consumed numeric(18,4);
BEGIN
  IF OLD.consumed_quantity IS NULL AND NEW.consumed_quantity IS NOT NULL THEN
    order_item_id := NEW.production_order_item_id;
    IF NOT EXISTS (
      SELECT 1
      FROM public.production_order_product_lot_reservations AS reservation
      WHERE reservation.production_order_item_id = order_item_id
        AND reservation.consumed_quantity IS NULL
    ) THEN
      SELECT coalesce(sum(reservation.consumed_quantity), 0)
      INTO total_consumed
      FROM public.production_order_product_lot_reservations AS reservation
      WHERE reservation.production_order_item_id = order_item_id;

      UPDATE public.production_order_items
      SET consumed_quantity = total_consumed,
          status = 'completed'
      WHERE id = order_item_id;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER production_order_product_lot_reservation_complete_item
  AFTER UPDATE OF consumed_quantity
  ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.complete_intermediate_order_item_from_reservations();

-- Historical lots without a cost snapshot remain NULL. New costed intermediate
-- lots retain their full value at output and release, then reserve it here.
COMMENT ON COLUMN public.product_lots.remaining_value IS
  'Remaining carrying value for costed produced lots; NULL means historical or unknown value.';
COMMENT ON COLUMN public.production_order_product_lot_reservations.reserved_value IS
  'Value removed from the source intermediate lot; NULL preserves unknown historical value.';

CREATE OR REPLACE FUNCTION
public.settle_production_cost(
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
        SELECT sum(reservation.reserved_value)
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
REVOKE ALL ON FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION
public.start_production_order_with_mass_lot_reservations(
  p_production_order_id uuid,
  p_lot_allocations jsonb,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  item_row public.production_order_items%ROWTYPE;
  lot_row public.product_lots%ROWTYPE;
  lot_allocation record;
  existing_operation
    public.production_order_lifecycle_operations%ROWTYPE;
  requested_allocations jsonb;
  stored_allocations jsonb;
  v_quantity numeric(18,4);
  v_previous_quantity numeric(18,4);
  v_allocation_count integer;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE =
        'Production order start requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION
      'Production order and idempotency key are required.'
      USING ERRCODE = '22023';
  END IF;
  IF p_lot_allocations IS NULL
    OR jsonb_typeof(p_lot_allocations) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION
      'Debe registrar el peso retirado de al menos un lote de masa.'
      USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(p_lot_allocations) = 0 THEN
    RAISE EXCEPTION
      'Debe registrar el peso retirado de al menos un lote de masa.'
      USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_lot_allocations) AS entry(value)
    WHERE jsonb_typeof(entry.value) IS DISTINCT FROM 'object'
      OR NOT (entry.value ? 'product_lot_id')
      OR NOT (entry.value ? 'quantity')
  ) THEN
    RAISE EXCEPTION
      'The intermediate-product lot selection is invalid.'
      USING ERRCODE = '22023';
  END IF;

  SELECT jsonb_agg(
    jsonb_build_object(
      'product_lot_id', aggregated_allocation.product_lot_id,
      'quantity', aggregated_allocation.quantity
    ) ORDER BY aggregated_allocation.product_lot_id
  )
  INTO requested_allocations
  FROM (
    SELECT product_lot_id, sum(quantity) AS quantity
    FROM jsonb_to_recordset(p_lot_allocations)
      AS item(product_lot_id uuid, quantity numeric)
    GROUP BY product_lot_id
    ) AS aggregated_allocation
  WHERE aggregated_allocation.product_lot_id IS NOT NULL;

  IF requested_allocations IS NULL OR EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lot_allocations)
      AS item(product_lot_id uuid, quantity numeric)
    WHERE product_lot_id IS NULL
      OR quantity IS NULL
      OR quantity <= 0
      OR quantity::text IN ('NaN', 'Infinity', '-Infinity')
      OR quantity <> round(quantity, 4)
  ) THEN
    RAISE EXCEPTION
      'Withdrawn quantities must be positive kilograms with at most four decimal places.'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );

  SELECT * INTO existing_operation
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF existing_operation.production_order_id
        IS DISTINCT FROM p_production_order_id
      OR existing_operation.operation IS DISTINCT FROM 'start' THEN
      RAISE EXCEPTION
        'Idempotency key was reused with different data.'
        USING ERRCODE = '23505';
    END IF;

    SELECT jsonb_agg(
      jsonb_build_object(
        'product_lot_id', reservation.product_lot_id,
        'quantity', reservation.reserved_quantity
      ) ORDER BY reservation.product_lot_id
    )
    INTO stored_allocations
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = p_production_order_id;

    IF stored_allocations IS DISTINCT FROM requested_allocations THEN
      RAISE EXCEPTION
        'Idempotency key was reused with different lot weights.'
        USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;

  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION
      'Production order was not found.'
      USING ERRCODE = 'P0002';
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'released' THEN
    RAISE EXCEPTION
      'Only released production orders can reserve mass lots.'
      USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION
      'This order does not require an intermediate product lot.'
      USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT product_id FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
    GROUP BY product_id HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION
      'Use one recipe line per intermediate product.'
      USING ERRCODE = '23514';
  END IF;

  v_allocation_count := 0;
  FOR lot_allocation IN
    SELECT product_lot_id, sum(quantity) AS quantity
    FROM jsonb_to_recordset(p_lot_allocations)
      AS item(product_lot_id uuid, quantity numeric)
    GROUP BY product_lot_id
    ORDER BY product_lot_id
  LOOP
    SELECT * INTO lot_row
    FROM public.product_lots
    WHERE id = lot_allocation.product_lot_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Intermediate-product lot was not found.' USING ERRCODE = 'P0002';
    END IF;
    SELECT * INTO item_row
    FROM public.production_order_items
    WHERE production_order_id = order_row.id
      AND product_id = lot_row.product_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION
        'The selected lot is not an ingredient in this order.'
        USING ERRCODE = '23514';
    END IF;

    IF lot_row.status IS DISTINCT FROM 'available'
      OR lot_row.quantity <= 0
      OR (lot_row.expiration_date IS NOT NULL
        AND lot_row.expiration_date < CURRENT_DATE)
      OR NOT EXISTS (
        SELECT 1
        FROM public.production_outputs AS output
        WHERE output.id = lot_row.production_output_id
          AND output.product_id = item_row.product_id
          AND output.quality_status = 'released'
      ) THEN
      RAISE EXCEPTION
        'El lote seleccionado no esta liberado y disponible para este producto intermedio.'
        USING ERRCODE = '23514';
    END IF;
    IF lot_row.quantity < lot_allocation.quantity THEN
      RAISE EXCEPTION
        'El peso retirado supera la cantidad disponible del lote.'
        USING ERRCODE = '23514';
    END IF;

    v_previous_quantity := lot_row.quantity;
    v_quantity := lot_row.quantity - lot_allocation.quantity;

    UPDATE public.product_lots
    SET quantity = v_quantity,
      status = CASE WHEN v_quantity = 0 THEN 'depleted' ELSE status END,
      updated_at = now()
    WHERE id = lot_row.id;

    INSERT INTO public.production_order_product_lot_reservations (
      production_order_id,
      production_order_item_id,
      product_lot_id,
      reserved_quantity,
      created_by
    )
    VALUES (
      order_row.id,
      item_row.id,
      lot_row.id,
      lot_allocation.quantity,
      auth.uid()
    );

    v_allocation_count := v_allocation_count + 1;
  END LOOP;

  IF v_allocation_count = 0 THEN
    RAISE EXCEPTION
      'Debe registrar el peso retirado de al menos un lote de masa.'
      USING ERRCODE = '22023';
  END IF;

  PERFORM public.transition_production_order_lifecycle(
    order_row.id,
    'start',
    NULL,
    p_idempotency_key
  );

  RETURN order_row.id;
END;
$function$;
REVOKE ALL ON FUNCTION public.start_production_order_with_mass_lot_reservations(uuid, jsonb, uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.start_production_order_with_mass_lot_reservations(uuid, jsonb, uuid) TO authenticated;
