BEGIN;

CREATE OR REPLACE FUNCTION public.make_cheese_grated_product_lot_available_directly(
  p_raw_material_lot_id uuid
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  output_lot public.raw_material_lots%ROWTYPE;
  output_material public.raw_materials%ROWTYPE;
  prepared_product public.products%ROWTYPE;
  storage_location public.inventory_locations%ROWTYPE;
  operation public.cheese_preparation_operations%ROWTYPE;
  source_lot public.raw_material_lots%ROWTYPE;
  source_material public.raw_materials%ROWTYPE;
  product_lot_id uuid;
  transfer_id uuid;
  previous_stock numeric(18,4);
  expected_expiration date;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Prepared ingredient production requires an administrator.';
  END IF;

  SELECT * INTO output_lot FROM public.raw_material_lots
  WHERE id = p_raw_material_lot_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prepared cheese output was not found.' USING ERRCODE = 'P0002'; END IF;
  SELECT * INTO output_material FROM public.raw_materials
  WHERE id = output_lot.raw_material_id FOR UPDATE;
  IF NOT FOUND OR output_material.internal_code IS DISTINCT FROM 'MP-QSO-RALLADO'
     OR output_material.prepared_product_id IS NULL
     OR output_lot.status <> 'quarantine' OR output_lot.quantity <= 0
     OR output_lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'Grated cheese output is not eligible for direct inventory.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO operation FROM public.cheese_preparation_operations
  WHERE output_lot_id = output_lot.id AND operation_type = 'grate' FOR SHARE;
  IF NOT FOUND OR operation.output_material_id IS DISTINCT FROM output_material.id THEN
    RAISE EXCEPTION 'Grated cheese output has no matching preparation record.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO source_lot FROM public.raw_material_lots
  WHERE id = operation.source_lot_id FOR SHARE;
  SELECT * INTO source_material FROM public.raw_materials
  WHERE id = source_lot.raw_material_id FOR SHARE;
  IF source_material.internal_code IS DISTINCT FROM 'MP-QSO-CHED-FUER'
     OR source_lot.expiration_date IS NULL OR source_lot.expiration_date < current_date THEN
    RAISE EXCEPTION 'Directly grated cheddar requires a valid source expiration date.' USING ERRCODE = '23514';
  END IF;
  expected_expiration := least(
    timezone('America/Mexico_City', statement_timestamp())::date + 7,
    source_lot.expiration_date
  );

  SELECT * INTO prepared_product FROM public.products
  WHERE id = output_material.prepared_product_id AND is_active AND deleted_at IS NULL
  FOR SHARE;
  IF NOT FOUND OR prepared_product.default_storage_use IS DISTINCT FROM 'prepared_ingredient'
     OR prepared_product.required_storage_condition IS DISTINCT FROM 'refrigerated'
     OR prepared_product.default_inventory_location_id IS NULL THEN
    RAISE EXCEPTION 'Configure refrigerated semielaborado storage for grated cheese.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO storage_location FROM public.inventory_locations
  WHERE id = prepared_product.default_inventory_location_id FOR SHARE;
  IF NOT FOUND OR NOT storage_location.is_active OR storage_location.deleted_at IS NOT NULL
     OR storage_location.location_use IS DISTINCT FROM 'prepared_ingredient'
     OR storage_location.storage_condition IS DISTINCT FROM 'refrigerated' THEN
    RAISE EXCEPTION 'The configured grated-cheese location is not active refrigerated semielaborado storage.' USING ERRCODE = '23514';
  END IF;

  IF EXISTS (SELECT 1 FROM public.product_lots
    WHERE product_id = prepared_product.id AND lot_number = output_lot.lot_number) THEN
    RAISE EXCEPTION 'A product lot with this preparation lot number already exists.' USING ERRCODE = '23505';
  END IF;
  INSERT INTO public.product_lots (
    product_id, lot_number, expiration_date, quantity, initial_quantity,
    remaining_value, status, released_at, released_by,
    inventory_location_id, location_name
  ) VALUES (
    prepared_product.id, output_lot.lot_number, expected_expiration,
    output_lot.quantity, output_lot.quantity, output_lot.remaining_value,
    'available', now(), auth.uid(), storage_location.id, storage_location.name
  ) RETURNING id INTO product_lot_id;

  INSERT INTO public.prepared_ingredient_product_lot_migrations (
    raw_material_lot_id, product_lot_id, quality_release_decision_id,
    transfer_type, transferred_quantity, transferred_value, transferred_by
  ) VALUES (
    output_lot.id, product_lot_id, NULL, 'direct_preparation',
    output_lot.quantity, output_lot.remaining_value, auth.uid()
  ) RETURNING id INTO transfer_id;

  SELECT coalesce(sum(CASE WHEN movement_type = 'entry' THEN quantity
                           WHEN movement_type = 'exit' THEN -quantity ELSE 0 END), 0)
  INTO previous_stock FROM public.inventory_movements
  WHERE product_id = prepared_product.id;
  INSERT INTO public.inventory_movements (
    item_type, item_id, movement_type, quantity, previous_stock, new_stock,
    reference_type, reference_id, product_id, notes, created_by
  ) VALUES (
    'product', prepared_product.id, 'entry', output_lot.quantity,
    previous_stock, previous_stock + output_lot.quantity,
    'prepared_ingredient_direct_preparation', transfer_id, prepared_product.id,
    'Queso cheddar rallado disponible al registrar preparación directa; lote ' || output_lot.lot_number,
    auth.uid()
  );

  UPDATE public.raw_material_lots
  SET quantity = 0, remaining_value = 0, expiration_date = expected_expiration,
      storage_condition = 'refrigerated', inventory_location_id = storage_location.id,
      updated_at = now()
  WHERE id = output_lot.id;
  RETURN product_lot_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.make_cheese_grated_product_lot_available_directly(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.record_cheese_grating_from_raw_material(
  p_source_lot_id uuid,
  p_grated_material_id uuid,
  p_source_quantity_kg numeric,
  p_grated_weight_kg numeric,
  p_waste_weight_kg numeric,
  p_idempotency_key uuid,
  p_reason text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  source_lot public.raw_material_lots%ROWTYPE;
  source_material public.raw_materials%ROWTYPE;
  target_material public.raw_materials%ROWTYPE;
  source_location public.inventory_locations%ROWTYPE;
  target_unit_code text;
  operation_id uuid;
  v_output_lot_id uuid;
  available_before numeric(18,4);
  source_unit_cost numeric(18,4);
  input_cost numeric(18,4);
  output_cost numeric(18,4);
  waste_cost numeric(18,4);
  unexplained_quantity numeric(18,4);
  unexplained_cost numeric(18,4);
  rounding_residual numeric(18,4);
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Cheese grating requires an administrator.';
  END IF;
  IF p_source_lot_id IS NULL OR p_grated_material_id IS NULL OR p_idempotency_key IS NULL
     OR p_source_quantity_kg IS NULL OR p_source_quantity_kg <= 0 OR p_source_quantity_kg <> round(p_source_quantity_kg, 4)
     OR p_grated_weight_kg IS NULL OR p_grated_weight_kg <= 0 OR p_grated_weight_kg <> round(p_grated_weight_kg, 4)
     OR p_waste_weight_kg IS NULL OR p_waste_weight_kg < 0 OR p_waste_weight_kg <> round(p_waste_weight_kg, 4)
     OR p_source_quantity_kg::text IN ('NaN', 'Infinity', '-Infinity')
     OR p_grated_weight_kg::text IN ('NaN', 'Infinity', '-Infinity')
     OR p_waste_weight_kg::text IN ('NaN', 'Infinity', '-Infinity')
     OR NULLIF(btrim(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Cheese grating data is invalid.' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_idempotency_key::text, 0));
  SELECT id INTO operation_id FROM public.cheese_preparation_operations
  WHERE idempotency_key = p_idempotency_key;
  IF operation_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.cheese_preparation_operations AS existing
      WHERE existing.id = operation_id AND existing.operation_type = 'grate'
        AND existing.source_lot_id = p_source_lot_id
        AND existing.output_material_id = p_grated_material_id
        AND existing.output_weight_kg = p_grated_weight_kg
        AND existing.source_quantity = p_source_quantity_kg
        AND existing.waste_quantity = p_waste_weight_kg
        AND existing.reason = btrim(p_reason)) THEN
      RAISE EXCEPTION 'Idempotency key was reused with different cheese grating data.' USING ERRCODE = '23505';
    END IF;
    RETURN operation_id;
  END IF;

  SELECT * INTO source_lot FROM public.raw_material_lots
  WHERE id = p_source_lot_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cheddar source lot was not found.' USING ERRCODE = 'P0002'; END IF;
  SELECT * INTO source_material FROM public.raw_materials
  WHERE id = source_lot.raw_material_id FOR UPDATE;
  IF NOT FOUND OR source_material.internal_code IS DISTINCT FROM 'MP-QSO-CHED-FUER'
     OR source_lot.status <> 'available' OR source_lot.quantity <= 0
     OR source_lot.expiration_date IS NULL OR source_lot.expiration_date < current_date
     OR source_lot.storage_condition IS DISTINCT FROM 'refrigerated'
     OR source_lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'Cheddar source lot must be costed, refrigerated, available, and unexpired.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO source_location FROM public.inventory_locations
  WHERE id = source_lot.inventory_location_id FOR SHARE;
  IF NOT FOUND OR NOT source_location.is_active OR source_location.deleted_at IS NOT NULL
     OR source_location.location_use IS DISTINCT FROM 'raw_material'
     OR source_location.storage_condition IS DISTINCT FROM 'refrigerated' THEN
    RAISE EXCEPTION 'Cheddar source lot is not in an active refrigerated raw-material location.' USING ERRCODE = '23514';
  END IF;
  PERFORM 1 FROM public.raw_materials
  WHERE id = p_grated_material_id FOR UPDATE;
  SELECT * INTO target_material FROM public.raw_materials
  WHERE id = p_grated_material_id;
  IF target_material.internal_code IS DISTINCT FROM 'MP-QSO-RALLADO'
     OR target_material.prepared_product_id IS NULL OR NOT target_material.is_active
     OR target_material.deleted_at IS NOT NULL THEN
    RAISE EXCEPTION 'Cheese grated intermediate product is unavailable.' USING ERRCODE = '23514';
  END IF;
  SELECT code INTO target_unit_code FROM public.units_of_measure
  WHERE id = target_material.unit_of_measure_id AND is_active AND deleted_at IS NULL;
  IF target_unit_code IS DISTINCT FROM 'kg' THEN RAISE EXCEPTION 'Grated cheese must use kg.' USING ERRCODE = '23514'; END IF;
  IF p_source_quantity_kg > source_lot.quantity OR p_source_quantity_kg > source_material.current_stock
     OR p_grated_weight_kg + p_waste_weight_kg > p_source_quantity_kg THEN
    RAISE EXCEPTION 'Grated cheese, waste, or requested source quantity exceeds the available cheddar.' USING ERRCODE = '23514';
  END IF;

  source_unit_cost := source_lot.remaining_value / source_lot.quantity;
  input_cost := CASE WHEN p_source_quantity_kg = source_lot.quantity THEN source_lot.remaining_value
    ELSE round(source_lot.remaining_value * p_source_quantity_kg / source_lot.quantity, 4) END;
  output_cost := round(p_grated_weight_kg * source_unit_cost, 4);
  waste_cost := round(p_waste_weight_kg * source_unit_cost, 4);
  unexplained_quantity := p_source_quantity_kg - p_grated_weight_kg - p_waste_weight_kg;
  unexplained_cost := round(unexplained_quantity * source_unit_cost, 4);
  rounding_residual := input_cost - output_cost - waste_cost - unexplained_cost;
  IF p_grated_weight_kg >= unexplained_quantity THEN output_cost := output_cost + rounding_residual;
  ELSE unexplained_cost := unexplained_cost + rounding_residual; END IF;
  IF output_cost < 0 OR unexplained_cost < 0 THEN RAISE EXCEPTION 'Cheese grating cost allocation is invalid.' USING ERRCODE = '23514'; END IF;

  available_before := source_material.current_stock;
  INSERT INTO public.cheese_preparation_operations (
    idempotency_key, operation_type, source_lot_id, source_material_id, source_quantity,
    source_unit_cost, source_cost, output_material_id, output_quantity, output_weight_kg,
    output_cost, waste_quantity, waste_cost, unexplained_quantity, unexplained_cost, reason, created_by
  ) VALUES (
    p_idempotency_key, 'grate', source_lot.id, source_material.id, p_source_quantity_kg,
    source_unit_cost, input_cost, target_material.id, p_grated_weight_kg, p_grated_weight_kg,
    output_cost, p_waste_weight_kg, waste_cost, unexplained_quantity, unexplained_cost,
    btrim(p_reason), auth.uid()
  ) RETURNING id INTO operation_id;

  UPDATE public.raw_material_lots SET quantity = quantity - p_source_quantity_kg,
    remaining_value = remaining_value - input_cost,
    status = CASE WHEN quantity - p_source_quantity_kg = 0 THEN 'depleted' ELSE status END,
    updated_at = now()
  WHERE id = source_lot.id;
  UPDATE public.raw_materials SET current_stock = available_before - p_source_quantity_kg, updated_at = now()
  WHERE id = source_material.id;
  INSERT INTO public.inventory_movements (
    item_type, item_id, movement_type, quantity, previous_stock, new_stock,
    reference_type, reference_id, notes, created_by
  ) VALUES (
    'raw_material', source_material.id, 'exit', p_source_quantity_kg,
    available_before, available_before - p_source_quantity_kg,
    'cheese_preparation', operation_id,
    'Rallado directo de cheddar; lote ' || source_lot.lot_number || '; costo insumo ' || input_cost::text,
    auth.uid()
  );

  UPDATE public.raw_materials SET current_stock = current_stock + p_grated_weight_kg, updated_at = now()
  WHERE id = target_material.id;
  INSERT INTO public.raw_material_lots (
    raw_material_id, lot_number, expiration_date, quantity, unit_cost, remaining_value, status
  ) VALUES (
    target_material.id, 'CHEESE-GRATED-' || replace(operation_id::text, '-', ''), NULL,
    p_grated_weight_kg, round(output_cost / p_grated_weight_kg, 4), output_cost, 'quarantine'
  ) RETURNING id INTO v_output_lot_id;
  UPDATE public.cheese_preparation_operations SET output_lot_id = v_output_lot_id WHERE id = operation_id;
  PERFORM public.make_cheese_grated_product_lot_available_directly(v_output_lot_id);
  RETURN operation_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_cheese_grating_from_raw_material(uuid, uuid, numeric, numeric, numeric, uuid, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_cheese_grating_from_raw_material(uuid, uuid, numeric, numeric, numeric, uuid, text)
  TO authenticated;

COMMIT;
