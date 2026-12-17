BEGIN;

CREATE OR REPLACE FUNCTION public.prepared_product_lot_has_quality_release(
  p_product_lot_id uuid,
  p_product_id uuid
) RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.production_outputs AS output
    WHERE output.id = (
      SELECT lot.production_output_id FROM public.product_lots AS lot
      WHERE lot.id = p_product_lot_id AND lot.product_id = p_product_id
    )
      AND output.product_id = p_product_id
      AND output.quality_status = 'released'
  ) OR EXISTS (
    SELECT 1
    FROM public.prepared_ingredient_product_lot_migrations AS transfer
    JOIN public.raw_material_lots AS raw_lot
      ON raw_lot.id = transfer.raw_material_lot_id
    JOIN public.raw_materials AS material
      ON material.id = raw_lot.raw_material_id
    JOIN public.quality_release_decisions AS decision
      ON decision.id = transfer.quality_release_decision_id
    JOIN public.quality_inspections AS inspection
      ON inspection.id = decision.inspection_id
    JOIN public.product_lots AS product_lot
      ON product_lot.id = transfer.product_lot_id
    WHERE transfer.product_lot_id = p_product_lot_id
      AND product_lot.product_id = p_product_id
      AND material.prepared_product_id = p_product_id
      AND decision.subject_type = 'raw_material_lot'
      AND decision.raw_material_lot_id = raw_lot.id
      AND decision.decision = 'release'
      AND inspection.status = 'passed'
  );
$function$;
REVOKE ALL ON FUNCTION public.prepared_product_lot_has_quality_release(uuid, uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.prepared_product_lot_has_quality_release(uuid, uuid)
  TO authenticated, service_role;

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
  AND public.prepared_product_lot_has_quality_release(product_lot.id, product_lot.product_id)
ORDER BY product_lot.expiration_date NULLS LAST, product_lot.created_at;

CREATE OR REPLACE FUNCTION public.start_production_order_with_mass_lot_reservations(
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
  existing_operation public.production_order_lifecycle_operations%ROWTYPE;
  requested_allocations jsonb;
  stored_allocations jsonb;
  v_quantity numeric(18,4);
  v_allocation_count integer;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Production order start requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Production order and idempotency key are required.' USING ERRCODE = '22023';
  END IF;
  IF p_lot_allocations IS NULL OR jsonb_typeof(p_lot_allocations) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_lot_allocations) = 0 THEN
    RAISE EXCEPTION 'Debe registrar el peso retirado de al menos un lote de producto intermedio.' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1 FROM jsonb_array_elements(p_lot_allocations) AS entry(value)
    WHERE jsonb_typeof(entry.value) IS DISTINCT FROM 'object'
      OR NOT (entry.value ? 'product_lot_id') OR NOT (entry.value ? 'quantity')
  ) THEN
    RAISE EXCEPTION 'The intermediate-product lot selection is invalid.' USING ERRCODE = '22023';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'product_lot_id', allocations.product_lot_id, 'quantity', allocations.quantity
  ) ORDER BY allocations.product_lot_id)
  INTO requested_allocations
  FROM (
    SELECT product_lot_id, sum(quantity) AS quantity
    FROM jsonb_to_recordset(p_lot_allocations) AS item(product_lot_id uuid, quantity numeric)
    GROUP BY product_lot_id
  ) AS allocations
  WHERE allocations.product_lot_id IS NOT NULL;
  IF requested_allocations IS NULL OR EXISTS (
    SELECT 1 FROM jsonb_to_recordset(p_lot_allocations) AS item(product_lot_id uuid, quantity numeric)
    WHERE product_lot_id IS NULL OR quantity IS NULL OR quantity <= 0
      OR quantity::text IN ('NaN', 'Infinity', '-Infinity') OR quantity <> round(quantity, 4)
  ) THEN
    RAISE EXCEPTION 'Withdrawn quantities must be positive kilograms with at most four decimal places.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_idempotency_key::text, 0));
  SELECT * INTO existing_operation FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.production_order_id IS DISTINCT FROM p_production_order_id
       OR existing_operation.operation IS DISTINCT FROM 'start' THEN
      RAISE EXCEPTION 'Idempotency key was reused with different data.' USING ERRCODE = '23505';
    END IF;
    SELECT jsonb_agg(jsonb_build_object(
      'product_lot_id', reservation.product_lot_id, 'quantity', reservation.reserved_quantity
    ) ORDER BY reservation.product_lot_id)
    INTO stored_allocations
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.production_order_id = p_production_order_id;
    IF stored_allocations IS DISTINCT FROM requested_allocations THEN
      RAISE EXCEPTION 'Idempotency key was reused with different lot weights.' USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;

  SELECT * INTO order_row FROM public.production_orders
  WHERE id = p_production_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002'; END IF;
  IF order_row.production_status IS DISTINCT FROM 'released' THEN
    RAISE EXCEPTION 'Only released production orders can reserve intermediate lots.' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
  ) THEN RAISE EXCEPTION 'This order does not require an intermediate product lot.' USING ERRCODE = '23514'; END IF;
  IF EXISTS (
    SELECT product_id FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
    GROUP BY product_id HAVING count(*) > 1
  ) THEN RAISE EXCEPTION 'Use one recipe line per intermediate product.' USING ERRCODE = '23514'; END IF;

  v_allocation_count := 0;
  FOR lot_allocation IN
    SELECT product_lot_id, sum(quantity) AS quantity
    FROM jsonb_to_recordset(p_lot_allocations) AS item(product_lot_id uuid, quantity numeric)
    GROUP BY product_lot_id ORDER BY product_lot_id
  LOOP
    SELECT * INTO lot_row FROM public.product_lots
    WHERE id = lot_allocation.product_lot_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Intermediate-product lot was not found.' USING ERRCODE = 'P0002'; END IF;
    SELECT * INTO item_row FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id = lot_row.product_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'The selected lot is not an ingredient in this order.' USING ERRCODE = '23514'; END IF;
    IF lot_row.status IS DISTINCT FROM 'available' OR lot_row.quantity <= 0
       OR (lot_row.expiration_date IS NOT NULL AND lot_row.expiration_date < CURRENT_DATE)
       OR NOT public.prepared_product_lot_has_quality_release(lot_row.id, item_row.product_id) THEN
      RAISE EXCEPTION 'El lote seleccionado no esta liberado y disponible para este producto intermedio.' USING ERRCODE = '23514';
    END IF;
    IF lot_row.quantity < lot_allocation.quantity THEN
      RAISE EXCEPTION 'El peso retirado supera la cantidad disponible del lote.' USING ERRCODE = '23514';
    END IF;

    v_quantity := lot_row.quantity - lot_allocation.quantity;
    UPDATE public.product_lots
    SET quantity = v_quantity,
        status = CASE WHEN v_quantity = 0 THEN 'depleted' ELSE status END,
        updated_at = now()
    WHERE id = lot_row.id;
    INSERT INTO public.production_order_product_lot_reservations (
      production_order_id, production_order_item_id, product_lot_id,
      reserved_quantity, created_by
    ) VALUES (order_row.id, item_row.id, lot_row.id, lot_allocation.quantity, auth.uid());
    v_allocation_count := v_allocation_count + 1;
  END LOOP;

  IF v_allocation_count = 0 THEN
    RAISE EXCEPTION 'Debe registrar el peso retirado de al menos un lote de producto intermedio.' USING ERRCODE = '22023';
  END IF;
  PERFORM public.transition_production_order_lifecycle(order_row.id, 'start', NULL, p_idempotency_key);
  RETURN order_row.id;
END;
$function$;
REVOKE ALL ON FUNCTION public.start_production_order_with_mass_lot_reservations(uuid, jsonb, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.start_production_order_with_mass_lot_reservations(uuid, jsonb, uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.release_prepared_ingredient_quality_lot(
  p_inspection_id uuid,
  p_storage_condition text,
  p_inventory_location_id uuid,
  p_expiration_date date,
  p_reason text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  inspection public.quality_inspections%ROWTYPE;
  lot public.raw_material_lots%ROWTYPE;
  material public.raw_materials%ROWTYPE;
  source_expiration_date date;
  existing_decision public.quality_release_decisions%ROWTYPE;
  decision_id uuid;
  product_lot_id uuid;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Prepared ingredient release requires an administrator.';
  END IF;
  IF p_inspection_id IS NULL OR p_storage_condition NOT IN ('dry', 'refrigerated')
     OR p_inventory_location_id IS NULL OR p_expiration_date IS NULL
     OR p_expiration_date < current_date THEN
    RAISE EXCEPTION 'Quality must provide a valid storage condition, location, and internal expiration date.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO inspection FROM public.quality_inspections
  WHERE id = p_inspection_id AND subject_type = 'raw_material_lot' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prepared ingredient inspection was not found.' USING ERRCODE = 'P0002'; END IF;
  SELECT * INTO lot FROM public.raw_material_lots
  WHERE id = inspection.raw_material_lot_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prepared ingredient lot was not found.' USING ERRCODE = 'P0002'; END IF;

  SELECT * INTO existing_decision FROM public.quality_release_decisions
  WHERE inspection_id = inspection.id AND subject_type = 'raw_material_lot'
    AND raw_material_lot_id = lot.id AND decision = 'release'
  ORDER BY approved_at DESC, id DESC LIMIT 1;
  IF lot.status = 'available' THEN
    IF existing_decision.id IS NOT NULL
       AND lot.storage_condition = p_storage_condition
       AND lot.inventory_location_id = p_inventory_location_id
       AND lot.expiration_date = p_expiration_date
       AND existing_decision.reason IS NOT DISTINCT FROM NULLIF(btrim(p_reason), '') THEN
      RETURN existing_decision.id;
    END IF;
    RAISE EXCEPTION 'Prepared ingredient lot already has a different final disposition.' USING ERRCODE = '23514';
  END IF;
  IF lot.status NOT IN ('quarantine', 'hold') OR inspection.status IS DISTINCT FROM 'passed' THEN
    RAISE EXCEPTION 'Prepared ingredient inspection cannot be released.' USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.quality_inspections AS newer
    WHERE newer.raw_material_lot_id = inspection.raw_material_lot_id
      AND (newer.inspected_at, newer.id) > (inspection.inspected_at, inspection.id)
  ) THEN RAISE EXCEPTION 'A newer prepared ingredient inspection exists.' USING ERRCODE = '23514'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.cheese_preparation_operations AS operation
    WHERE operation.output_lot_id = lot.id OR operation.secondary_lot_id = lot.id
  ) THEN RAISE EXCEPTION 'Prepared ingredient lot has no valid preparation origin.' USING ERRCODE = '23514'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.inventory_locations AS location
    WHERE location.id = p_inventory_location_id AND location.is_active AND location.deleted_at IS NULL
  ) THEN RAISE EXCEPTION 'Quality storage location is unavailable.' USING ERRCODE = '23514'; END IF;

  SELECT source_lot.expiration_date INTO source_expiration_date
  FROM public.cheese_preparation_operations AS operation
  JOIN public.raw_material_lots AS source_lot ON source_lot.id = operation.source_lot_id
  WHERE operation.output_lot_id = lot.id OR operation.secondary_lot_id = lot.id
  ORDER BY operation.created_at, operation.id LIMIT 1;
  IF source_expiration_date IS NOT NULL AND p_expiration_date >= source_expiration_date THEN
    RAISE EXCEPTION 'Internal expiration must be earlier than the source lot expiration.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO material FROM public.raw_materials
  WHERE id = lot.raw_material_id AND is_active AND deleted_at IS NULL
  FOR UPDATE;
  IF NOT FOUND OR material.prepared_product_id IS NULL
     OR p_storage_condition IS DISTINCT FROM material.required_storage_condition
     OR material.default_storage_use IS DISTINCT FROM 'prepared_ingredient'
     OR NOT EXISTS (
       SELECT 1 FROM public.inventory_locations AS location
       WHERE location.id = p_inventory_location_id
         AND location.location_use = material.default_storage_use
         AND location.storage_condition = p_storage_condition
         AND location.is_active AND location.deleted_at IS NULL
     ) THEN
    RAISE EXCEPTION 'Prepared product policy or compatible storage destination is not configured.' USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.prepared_ingredient_product_lot_migrations AS transfer
    WHERE transfer.raw_material_lot_id = lot.id
  ) THEN RAISE EXCEPTION 'Prepared ingredient lot was already moved to product inventory.' USING ERRCODE = '23514'; END IF;
  IF EXISTS (
    SELECT 1 FROM public.product_lots AS existing
    WHERE existing.product_id = material.prepared_product_id
      AND existing.lot_number = lot.lot_number
  ) THEN
    RAISE EXCEPTION 'A product lot with this prepared ingredient lot number already exists.' USING ERRCODE = '23505';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.production_order_items AS order_item
    JOIN public.production_orders AS production_order
      ON production_order.id = order_item.production_order_id
    WHERE order_item.raw_material_id = material.id
      AND production_order.production_status IN ('draft', 'released', 'in_progress')
      AND order_item.status <> 'completed'
  ) THEN
    RAISE EXCEPTION 'An open production order still references this ingredient as a raw material; complete or cancel it before moving the lot to product inventory.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.quality_release_decisions (
    inspection_id, production_order_id, production_output_id, decision,
    approved_by, reason, subject_type, raw_material_lot_id, purchase_receipt_item_id
  ) VALUES (
    inspection.id, NULL, NULL, 'release', auth.uid(), NULLIF(btrim(p_reason), ''),
    'raw_material_lot', lot.id, NULL
  ) RETURNING id INTO decision_id;

  INSERT INTO public.product_lots (
    product_id, lot_number, expiration_date, quantity, initial_quantity,
    remaining_value, status, released_at, released_by
  ) VALUES (
    material.prepared_product_id, lot.lot_number, p_expiration_date, lot.quantity,
    lot.quantity, lot.remaining_value, 'available', now(), auth.uid()
  ) RETURNING id INTO product_lot_id;

  UPDATE public.product_lots
  SET inventory_location_id = p_inventory_location_id,
      location_name = (SELECT location.name FROM public.inventory_locations AS location WHERE location.id = p_inventory_location_id),
      updated_at = now()
  WHERE id = product_lot_id;

  INSERT INTO public.prepared_ingredient_product_lot_migrations (
    raw_material_lot_id, product_lot_id, quality_release_decision_id,
    transfer_type, transferred_quantity, transferred_value, transferred_by
  ) VALUES (
    lot.id, product_lot_id, decision_id, 'quality_release', lot.quantity,
    lot.remaining_value, auth.uid()
  );

  INSERT INTO public.inventory_movements (
    item_type, item_id, product_id, movement_type, quantity,
    reference_type, reference_id, notes, created_by
  ) VALUES (
    'product', material.prepared_product_id, material.prepared_product_id,
    'entry', lot.quantity, 'prepared_ingredient_quality_release', decision_id,
    'Ingrediente preparado liberado por Calidad; lote ' || lot.lot_number,
    auth.uid()
  );

  UPDATE public.raw_material_lots
  SET status = 'available', storage_condition = p_storage_condition,
      inventory_location_id = p_inventory_location_id,
      expiration_date = p_expiration_date, quantity = 0, updated_at = now()
  WHERE id = lot.id;
  RETURN decision_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.release_prepared_ingredient_quality_lot(uuid, text, uuid, date, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.release_prepared_ingredient_quality_lot(uuid, text, uuid, date, text)
  TO authenticated;

COMMIT;
