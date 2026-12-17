BEGIN;

-- Fresh databases do not have the administrator-created semielaborado
-- location. Seed its logical classification while leaving physical coordinates
-- untouched; reject a slug already assigned to an incompatible location.
INSERT INTO public.inventory_locations (
  slug, name, description, zone, aisle, rack, level, position,
  is_active, location_use, storage_condition
)
VALUES (
  'REF-SEMI-01',
  'Refrigeración de semielaborados',
  'Ubicación refrigerada para ingredientes preparados.',
  'REFRIGERADOR', NULL, NULL, NULL, NULL,
  true, 'prepared_ingredient', 'refrigerated'
)
ON CONFLICT (slug) DO UPDATE
SET name = EXCLUDED.name,
    description = EXCLUDED.description,
    location_use = EXCLUDED.location_use,
    storage_condition = EXCLUDED.storage_condition,
    is_active = true,
    updated_at = now()
WHERE (public.inventory_locations.location_use IS NULL
       AND public.inventory_locations.storage_condition IS NULL)
   OR (public.inventory_locations.location_use = 'prepared_ingredient'
       AND public.inventory_locations.storage_condition = 'refrigerated');

DO $configure_cold_preparations$
DECLARE
  semi_location_id uuid;
  cheese_material_count integer;
  ham_material_count integer;
BEGIN
  SELECT id INTO semi_location_id FROM public.inventory_locations
  WHERE slug = 'REF-SEMI-01' AND is_active AND deleted_at IS NULL
    AND location_use = 'prepared_ingredient' AND storage_condition = 'refrigerated';
  IF semi_location_id IS NULL THEN
    RAISE EXCEPTION 'REF-SEMI-01 must be active refrigerated semielaborado storage.';
  END IF;

  SELECT count(*) INTO cheese_material_count FROM public.raw_materials
  WHERE internal_code IN ('MP-QSO-RECORTE', 'MP-QSO-RALLADO');
  IF cheese_material_count NOT IN (0, 2) OR EXISTS (
    SELECT 1 FROM public.raw_materials AS material
    WHERE material.internal_code IN ('MP-QSO-RECORTE', 'MP-QSO-RALLADO')
      AND (material.prepared_product_id IS NULL OR material.unit_of_measure_id IS NULL)
  ) THEN
    RAISE EXCEPTION 'Cheese trim and grated cheese must both map to prepared intermediate products.';
  END IF;
  IF cheese_material_count = 2 THEN
    UPDATE public.raw_materials
    SET required_storage_condition = 'refrigerated', default_storage_use = 'prepared_ingredient',
        default_inventory_location_id = semi_location_id, updated_at = now()
    WHERE internal_code IN ('MP-QSO-RECORTE', 'MP-QSO-RALLADO');
  END IF;

  SELECT count(*) INTO ham_material_count FROM public.raw_materials
  WHERE internal_code = 'MP-JAM-RALLADO';
  IF ham_material_count NOT IN (0, 1) OR EXISTS (
    SELECT 1 FROM public.raw_materials AS material
    WHERE material.internal_code = 'MP-JAM-RALLADO'
      AND (material.prepared_product_id IS NULL OR material.unit_of_measure_id IS NULL)
  ) THEN
    RAISE EXCEPTION 'Grated ham must map to a prepared intermediate product.';
  END IF;
  IF ham_material_count = 1 THEN
    UPDATE public.raw_materials
    SET required_storage_condition = 'refrigerated', default_storage_use = 'prepared_ingredient',
        default_inventory_location_id = semi_location_id, updated_at = now()
    WHERE internal_code = 'MP-JAM-RALLADO';
  END IF;
END;
$configure_cold_preparations$;

-- Directly prepared intermediate lots are inventory, not pending Quality lots.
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
    ) AND output.product_id = p_product_id AND output.quality_status = 'released'
  ) OR EXISTS (
    SELECT 1
    FROM public.prepared_ingredient_product_lot_migrations AS transfer
    JOIN public.raw_material_lots AS raw_lot ON raw_lot.id = transfer.raw_material_lot_id
    JOIN public.raw_materials AS material ON material.id = raw_lot.raw_material_id
    JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
    LEFT JOIN public.quality_release_decisions AS decision
      ON decision.id = transfer.quality_release_decision_id
    LEFT JOIN public.quality_inspections AS inspection ON inspection.id = decision.inspection_id
    WHERE transfer.product_lot_id = p_product_lot_id
      AND product_lot.product_id = p_product_id
      AND material.prepared_product_id = p_product_id
      AND (
        (transfer.transfer_type = 'direct_preparation'
          AND material.internal_code IN (
            'MP-PAL-QUESO-PARTY', 'MP-PAL-QUESO-TRAD', 'MP-QSO-RECORTE',
            'MP-JAM-RALLADO', 'MP-QSO-RALLADO'
          ))
        OR (transfer.transfer_type IN ('backfill', 'quality_release')
          AND decision.subject_type = 'raw_material_lot'
          AND decision.raw_material_lot_id = raw_lot.id
          AND decision.decision = 'release' AND inspection.status = 'passed')
      )
  );
$function$;
REVOKE ALL ON FUNCTION public.prepared_product_lot_has_quality_release(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.prepared_product_lot_has_quality_release(uuid, uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.make_prepared_product_lot_available_directly(
  p_raw_material_lot_id uuid,
  p_expiration_date date,
  p_source_storage_condition text,
  p_source_expiration_date date
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  raw_lot public.raw_material_lots%ROWTYPE;
  material public.raw_materials%ROWTYPE;
  storage_location public.inventory_locations%ROWTYPE;
  operation public.cheese_preparation_operations%ROWTYPE;
  prepared_product public.products%ROWTYPE;
  existing_transfer public.prepared_ingredient_product_lot_migrations%ROWTYPE;
  source_expiration_date date;
  source_condition text;
  v_product_lot_id uuid;
  transfer_id uuid;
  previous_stock numeric(18,4);
  new_stock numeric(18,4);
  expected_expiration date;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Prepared ingredient production requires an administrator.';
  END IF;
  IF p_raw_material_lot_id IS NULL THEN
    RAISE EXCEPTION 'Prepared output lot is required.' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO raw_lot FROM public.raw_material_lots WHERE id = p_raw_material_lot_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prepared output lot was not found.' USING ERRCODE = 'P0002'; END IF;

  SELECT * INTO existing_transfer FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = raw_lot.id FOR UPDATE;
  IF FOUND THEN
    SELECT lot.id INTO v_product_lot_id FROM public.product_lots AS lot
    WHERE lot.id = existing_transfer.product_lot_id AND lot.expiration_date = p_expiration_date;
    IF existing_transfer.transfer_type = 'direct_preparation' AND v_product_lot_id IS NOT NULL THEN
      RETURN v_product_lot_id;
    END IF;
    RAISE EXCEPTION 'Prepared output lot already has a different inventory disposition.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO material FROM public.raw_materials WHERE id = raw_lot.raw_material_id FOR UPDATE;
  SELECT op.* INTO operation
  FROM public.cheese_preparation_operations AS op
  WHERE op.output_lot_id = raw_lot.id OR op.secondary_lot_id = raw_lot.id
  ORDER BY op.created_at, op.id LIMIT 1;
  IF NOT FOUND OR material.prepared_product_id IS NULL
     OR material.internal_code NOT IN (
       'MP-PAL-QUESO-PARTY', 'MP-PAL-QUESO-TRAD', 'MP-QSO-RECORTE',
       'MP-JAM-RALLADO', 'MP-QSO-RALLADO'
     ) OR raw_lot.status <> 'quarantine' OR raw_lot.quantity <= 0
     OR raw_lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'This preparation output is not eligible for direct product inventory.' USING ERRCODE = '23514';
  END IF;
  IF NOT (
    (operation.operation_type = 'cut' AND (
      (operation.output_lot_id = raw_lot.id AND (
        (material.internal_code = 'MP-PAL-QUESO-PARTY' AND operation.stick_presentation = 'party') OR
        (material.internal_code = 'MP-PAL-QUESO-TRAD' AND operation.stick_presentation = 'traditional')
      )) OR (operation.secondary_lot_id = raw_lot.id AND material.internal_code = 'MP-QSO-RECORTE')
    )) OR (operation.operation_type = 'grate' AND operation.output_lot_id = raw_lot.id AND (
      (material.internal_code = 'MP-JAM-RALLADO' AND operation.source_material_id = (
        SELECT id FROM public.raw_materials WHERE internal_code = 'MP-JAMON')) OR
      (material.internal_code = 'MP-QSO-RALLADO' AND operation.source_material_id = (
        SELECT id FROM public.raw_materials WHERE internal_code = 'MP-QSO-RECORTE'))
    ))
  ) THEN RAISE EXCEPTION 'Prepared output does not match a recorded preparation operation.' USING ERRCODE = '23514'; END IF;

  expected_expiration := CASE
    WHEN operation.operation_type = 'grate' AND material.internal_code = 'MP-QSO-RALLADO'
      THEN p_source_expiration_date
    ELSE timezone('America/Mexico_City', statement_timestamp())::date + 7
  END;
  IF p_expiration_date IS NULL OR p_expiration_date IS DISTINCT FROM expected_expiration
     OR expected_expiration < current_date THEN
    RAISE EXCEPTION 'La caducidad debe ser de siete días desde la preparación y no puede extender la del recorte.' USING ERRCODE = '22023';
  END IF;
  source_condition := p_source_storage_condition;
  IF source_condition NOT IN ('dry', 'refrigerated')
     OR material.required_storage_condition IS DISTINCT FROM source_condition
     OR material.default_storage_use IS DISTINCT FROM 'prepared_ingredient'
     OR material.default_inventory_location_id IS NULL THEN
    RAISE EXCEPTION 'Configure a prepared-ingredient destination matching the source storage condition (source %, material condition %, use %, location %).',
      source_condition, material.required_storage_condition, material.default_storage_use, material.default_inventory_location_id
      USING ERRCODE = '23514';
  END IF;
  SELECT * INTO storage_location FROM public.inventory_locations
  WHERE id = material.default_inventory_location_id FOR SHARE;
  IF NOT FOUND OR NOT storage_location.is_active OR storage_location.deleted_at IS NOT NULL
     OR storage_location.location_use IS DISTINCT FROM 'prepared_ingredient'
     OR storage_location.storage_condition IS DISTINCT FROM source_condition THEN
    RAISE EXCEPTION 'The configured prepared-ingredient location does not match the source storage condition.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO prepared_product FROM public.products
  WHERE id = material.prepared_product_id AND is_active AND deleted_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prepared ingredient product is unavailable.' USING ERRCODE = '23514'; END IF;
  source_expiration_date := p_source_expiration_date;
  IF source_expiration_date IS NOT NULL AND p_expiration_date > source_expiration_date THEN
    RAISE EXCEPTION 'La caducidad de la preparación no puede ser igual o posterior a la del lote de origen.' USING ERRCODE = '23514';
  END IF;
  IF EXISTS (SELECT 1 FROM public.product_lots WHERE product_id = material.prepared_product_id AND lot_number = raw_lot.lot_number) THEN
    RAISE EXCEPTION 'A product lot with this preparation lot number already exists.' USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.product_lots (
    product_id, lot_number, expiration_date, quantity, initial_quantity, remaining_value,
    status, released_at, released_by, inventory_location_id, location_name
  ) VALUES (
    material.prepared_product_id, raw_lot.lot_number, p_expiration_date,
    raw_lot.quantity, raw_lot.quantity, raw_lot.remaining_value, 'available',
    now(), auth.uid(), storage_location.id, storage_location.name
  ) RETURNING id INTO v_product_lot_id;
  INSERT INTO public.prepared_ingredient_product_lot_migrations (
    raw_material_lot_id, product_lot_id, quality_release_decision_id,
    transfer_type, transferred_quantity, transferred_value, transferred_by
  ) VALUES (raw_lot.id, v_product_lot_id, NULL, 'direct_preparation', raw_lot.quantity, raw_lot.remaining_value, auth.uid())
  RETURNING id INTO transfer_id;

  SELECT coalesce(sum(CASE WHEN movement_type = 'entry' THEN quantity WHEN movement_type = 'exit' THEN -quantity ELSE 0 END), 0)
  INTO previous_stock FROM public.inventory_movements WHERE product_id = material.prepared_product_id;
  new_stock := previous_stock + raw_lot.quantity;
  INSERT INTO public.inventory_movements (
    item_type, item_id, movement_type, quantity, previous_stock, new_stock,
    reference_type, reference_id, product_id, notes, created_by
  ) VALUES (
    'product', material.prepared_product_id, 'entry', raw_lot.quantity, previous_stock, new_stock,
    'prepared_ingredient_direct_preparation', transfer_id, material.prepared_product_id,
    'Ingrediente preparado disponible al registrar la preparación; lote ' || raw_lot.lot_number, auth.uid()
  );
  UPDATE public.raw_material_lots
  SET quantity = 0, remaining_value = 0, expiration_date = p_expiration_date,
      storage_condition = source_condition, inventory_location_id = storage_location.id, updated_at = now()
  WHERE id = raw_lot.id;
  RETURN v_product_lot_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.make_prepared_product_lot_available_directly(uuid, date, text, date) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.record_cheese_cut(
  p_source_lot_id uuid, p_stick_presentation text, p_stick_material_id uuid,
  p_trim_material_id uuid, p_source_quantity_kg numeric, p_piece_count integer,
  p_stick_weight_kg numeric, p_trim_weight_kg numeric, p_waste_weight_kg numeric,
  p_expiration_date date, p_idempotency_key uuid, p_reason text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  source_lot public.raw_material_lots%ROWTYPE;
  operation_id uuid;
  stick_lot_id uuid;
  trim_lot_id uuid;
  source_condition text;
  source_expiration_date date;
BEGIN
  SELECT material.required_storage_condition, lot.expiration_date
  INTO source_condition, source_expiration_date
  FROM public.raw_material_lots AS lot
  JOIN public.raw_materials AS material ON material.id = lot.raw_material_id
  WHERE lot.id = p_source_lot_id FOR UPDATE OF lot, material;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cheese source lot is unavailable.' USING ERRCODE = '23514'; END IF;
  operation_id := public.record_cheese_cut(
    p_source_lot_id, p_stick_presentation, p_stick_material_id, p_trim_material_id,
    p_source_quantity_kg, p_piece_count, p_stick_weight_kg, p_trim_weight_kg,
    p_waste_weight_kg, p_idempotency_key, p_reason
  );
  SELECT operation.output_lot_id, operation.secondary_lot_id
  INTO stick_lot_id, trim_lot_id
  FROM public.cheese_preparation_operations AS operation WHERE operation.id = operation_id;
  PERFORM public.make_prepared_product_lot_available_directly(
    stick_lot_id, p_expiration_date, source_condition, source_expiration_date
  );
  IF trim_lot_id IS NOT NULL THEN
    PERFORM public.make_prepared_product_lot_available_directly(
      trim_lot_id, p_expiration_date, source_condition, source_expiration_date
    );
  END IF;
  RETURN operation_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_cheese_cut(uuid, text, uuid, uuid, numeric, integer, numeric, numeric, numeric, date, uuid, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_cheese_cut(uuid, text, uuid, uuid, numeric, integer, numeric, numeric, numeric, date, uuid, text) TO authenticated;

-- Replace the direct cheese-grating wrapper so it consumes recorte from its
-- product lot. Raw lot IDs remain trace anchors only; legacy raw trim lots are
-- still consumable through the compatibility branch until exhausted.
CREATE OR REPLACE FUNCTION public.record_cheese_grating(
  p_trim_lot_id uuid, p_grated_material_id uuid, p_source_quantity_kg numeric,
  p_grated_weight_kg numeric, p_waste_weight_kg numeric, p_expiration_date date,
  p_idempotency_key uuid, p_reason text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  source_lot public.raw_material_lots%ROWTYPE;
  source_product_lot public.product_lots%ROWTYPE;
  source_transfer public.prepared_ingredient_product_lot_migrations%ROWTYPE;
  source_material public.raw_materials%ROWTYPE;
  target_material public.raw_materials%ROWTYPE;
  target_unit_code text;
  op_id uuid;
  v_output_lot_id uuid;
  source_product_id uuid;
  source_previous numeric(18,4);
  input_cost numeric(18,4);
  source_unit_cost numeric(18,4);
  output_cost numeric(18,4);
  waste_cost numeric(18,4);
  unexplained_quantity numeric(18,4);
  unexplained_cost numeric(18,4);
  output_unit_cost numeric(18,4);
  output_expiration_date date;
  rounding_residual numeric(18,4);
  direct_product_source boolean := false;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN RAISE insufficient_privilege USING MESSAGE = 'Cheese grating requires an administrator.'; END IF;
  IF p_trim_lot_id IS NULL OR p_grated_material_id IS NULL OR p_idempotency_key IS NULL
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
  SELECT id INTO op_id FROM public.cheese_preparation_operations WHERE idempotency_key = p_idempotency_key;
  IF op_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.cheese_preparation_operations WHERE id = op_id
      AND operation_type = 'grate' AND source_lot_id = p_trim_lot_id
      AND output_material_id = p_grated_material_id AND output_weight_kg = p_grated_weight_kg
      AND source_quantity = p_source_quantity_kg AND waste_quantity = p_waste_weight_kg AND reason = btrim(p_reason)) THEN
      RAISE EXCEPTION 'Idempotency key was reused with different cheese grating data.' USING ERRCODE = '23505';
    END IF;
    RETURN op_id;
  END IF;
  SELECT * INTO source_lot FROM public.raw_material_lots WHERE id = p_trim_lot_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Cheese trim lot was not found.' USING ERRCODE = 'P0002'; END IF;
  SELECT * INTO source_transfer FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = source_lot.id AND transfer_type = 'direct_preparation' FOR UPDATE;
  IF FOUND THEN
    direct_product_source := true;
    SELECT * INTO source_product_lot FROM public.product_lots WHERE id = source_transfer.product_lot_id FOR UPDATE;
    source_product_id := source_product_lot.product_id;
    output_expiration_date := source_product_lot.expiration_date;
    IF source_lot.raw_material_id IS NULL OR source_lot.status <> 'quarantine' OR source_lot.quantity <> 0
       OR source_product_lot.status <> 'available'
       OR (source_product_lot.expiration_date IS NOT NULL AND source_product_lot.expiration_date < current_date) THEN
      RAISE EXCEPTION 'Cheese trim intermediate lot is unavailable or expired.' USING ERRCODE = '23514';
    END IF;
  ELSIF source_lot.status <> 'available'
     OR (source_lot.expiration_date IS NOT NULL AND source_lot.expiration_date < current_date) THEN
    RAISE EXCEPTION 'Cheese trim lot is unavailable or expired.' USING ERRCODE = '23514';
  ELSE
    output_expiration_date := source_lot.expiration_date;
  END IF;
  IF source_lot.storage_condition = 'frozen' THEN
    RAISE EXCEPTION 'Frozen cheese trim cannot be grated without an approved thawing procedure.' USING ERRCODE = '23514';
  END IF;
  IF output_expiration_date IS NULL OR output_expiration_date < current_date THEN
    RAISE EXCEPTION 'The grated output must retain a valid trim expiration date.' USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.cheese_preparation_operations AS cut_operation
    WHERE cut_operation.operation_type = 'cut' AND cut_operation.secondary_lot_id = source_lot.id) THEN
    RAISE EXCEPTION 'Only trim lots produced by a recorded cheese cut can be grated.' USING ERRCODE = '23514';
  END IF;
  PERFORM 1 FROM public.raw_materials
  WHERE id = ANY (ARRAY[source_lot.raw_material_id, p_grated_material_id]) ORDER BY id FOR UPDATE;
  SELECT * INTO source_material FROM public.raw_materials WHERE id = source_lot.raw_material_id;
  SELECT * INTO target_material FROM public.raw_materials WHERE id = p_grated_material_id;
  IF source_material.internal_code IS DISTINCT FROM 'MP-QSO-RECORTE'
     OR target_material.internal_code IS DISTINCT FROM 'MP-QSO-RALLADO'
     OR target_material.prepared_product_id IS NULL OR NOT target_material.is_active
     OR target_material.deleted_at IS NOT NULL THEN
    RAISE EXCEPTION 'Cheese trim or grated intermediate product is unavailable.' USING ERRCODE = '23514';
  END IF;
  SELECT code INTO target_unit_code FROM public.units_of_measure
  WHERE id = target_material.unit_of_measure_id AND is_active AND deleted_at IS NULL;
  IF target_unit_code IS DISTINCT FROM 'kg' THEN RAISE EXCEPTION 'Grated cheese must use kg.' USING ERRCODE = '23514'; END IF;
  IF p_grated_weight_kg + p_waste_weight_kg > p_source_quantity_kg THEN
    RAISE EXCEPTION 'Grated output and waste exceed the weighed trim input.' USING ERRCODE = '23514';
  END IF;
  IF direct_product_source THEN
    IF source_product_lot.product_id IS DISTINCT FROM source_material.prepared_product_id
       OR source_product_lot.remaining_value IS NULL OR source_product_lot.quantity < p_source_quantity_kg
       OR source_transfer.quality_release_decision_id IS NOT NULL THEN
      RAISE EXCEPTION 'Costed available intermediate trim quantity is insufficient.' USING ERRCODE = '23514';
    END IF;
    SELECT id INTO source_product_id FROM public.products WHERE id = source_product_lot.product_id FOR UPDATE;
    source_unit_cost := source_product_lot.remaining_value / source_product_lot.quantity;
    input_cost := CASE WHEN p_source_quantity_kg = source_product_lot.quantity THEN source_product_lot.remaining_value
      ELSE round(source_product_lot.remaining_value * p_source_quantity_kg / source_product_lot.quantity, 4) END;
  ELSE
    IF p_source_quantity_kg > source_lot.quantity OR p_source_quantity_kg > source_material.current_stock
       OR source_lot.remaining_value IS NULL THEN
      RAISE EXCEPTION 'Available legacy trim quantity is insufficient or has unknown cost.' USING ERRCODE = '23514';
    END IF;
    source_unit_cost := source_lot.unit_cost;
    input_cost := CASE WHEN p_source_quantity_kg = source_lot.quantity THEN source_lot.remaining_value
      ELSE round(source_lot.remaining_value * p_source_quantity_kg / source_lot.quantity, 4) END;
  END IF;
  output_cost := round(p_grated_weight_kg * source_unit_cost, 4);
  waste_cost := round(p_waste_weight_kg * source_unit_cost, 4);
  unexplained_quantity := p_source_quantity_kg - p_grated_weight_kg - p_waste_weight_kg;
  unexplained_cost := round(unexplained_quantity * source_unit_cost, 4);
  rounding_residual := input_cost - output_cost - waste_cost - unexplained_cost;
  IF p_grated_weight_kg >= unexplained_quantity THEN output_cost := output_cost + rounding_residual;
  ELSE unexplained_cost := unexplained_cost + rounding_residual; END IF;
  IF output_cost < 0 OR unexplained_cost < 0 THEN RAISE EXCEPTION 'Cheese grating cost allocation is invalid.' USING ERRCODE = '23514'; END IF;
  output_unit_cost := round(output_cost / p_grated_weight_kg, 4);
  source_previous := source_material.current_stock;
  INSERT INTO public.cheese_preparation_operations (
    idempotency_key, operation_type, source_lot_id, source_material_id, source_quantity,
    source_unit_cost, source_cost, output_material_id, output_quantity, output_weight_kg,
    output_cost, waste_quantity, waste_cost, unexplained_quantity, unexplained_cost, reason, created_by
  ) VALUES (
    p_idempotency_key, 'grate', source_lot.id, source_material.id, p_source_quantity_kg,
    source_unit_cost, input_cost, target_material.id, p_grated_weight_kg, p_grated_weight_kg,
    output_cost, p_waste_weight_kg, waste_cost, unexplained_quantity, unexplained_cost, btrim(p_reason), auth.uid()
  ) RETURNING id INTO op_id;
  IF direct_product_source THEN
    UPDATE public.product_lots SET quantity = quantity - p_source_quantity_kg,
      remaining_value = remaining_value - input_cost,
      status = CASE WHEN quantity - p_source_quantity_kg = 0 THEN 'depleted' ELSE status END, updated_at = now()
    WHERE id = source_product_lot.id;
    SELECT coalesce(sum(CASE WHEN movement_type = 'entry' THEN quantity WHEN movement_type = 'exit' THEN -quantity ELSE 0 END), 0)
    INTO source_previous FROM public.inventory_movements WHERE product_id = source_product_id;
    INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock,
      reference_type, reference_id, product_id, notes, created_by)
    VALUES ('product', source_product_id, 'exit', p_source_quantity_kg, source_previous,
      source_previous - p_source_quantity_kg, 'cheese_preparation', op_id, source_product_id,
      'Rallado de recorte intermedio; lote ' || source_lot.lot_number || '; costo insumo ' || input_cost::text, auth.uid());
  ELSE
    UPDATE public.raw_material_lots SET quantity = quantity - p_source_quantity_kg,
      remaining_value = remaining_value - input_cost,
      status = CASE WHEN quantity - p_source_quantity_kg = 0 THEN 'depleted' ELSE status END, updated_at = now()
    WHERE id = source_lot.id;
    UPDATE public.raw_materials SET current_stock = source_previous - p_source_quantity_kg, updated_at = now()
    WHERE id = source_material.id;
    INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock,
      reference_type, reference_id, notes, created_by)
    VALUES ('raw_material', source_material.id, 'exit', p_source_quantity_kg, source_previous,
      source_previous - p_source_quantity_kg, 'cheese_preparation', op_id,
      'Rallado de recorte heredado; lote ' || source_lot.lot_number || '; costo insumo ' || input_cost::text, auth.uid());
  END IF;
  INSERT INTO public.raw_material_lots (raw_material_id, lot_number, expiration_date, quantity, unit_cost, remaining_value, status)
  VALUES (target_material.id, 'CHEESE-GRATED-' || replace(op_id::text, '-', ''), NULL,
    p_grated_weight_kg, output_unit_cost, output_cost, 'quarantine') RETURNING id INTO v_output_lot_id;
  UPDATE public.cheese_preparation_operations SET output_lot_id = v_output_lot_id WHERE id = op_id;
  PERFORM public.make_prepared_product_lot_available_directly(
    v_output_lot_id, output_expiration_date, source_material.required_storage_condition, output_expiration_date
  );
  RETURN op_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_cheese_grating(uuid, uuid, numeric, numeric, numeric, date, uuid, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_cheese_grating(uuid, uuid, numeric, numeric, numeric, date, uuid, text) TO authenticated;

-- Preserve the source material's configured condition and expiration before
-- the legacy ham RPC consumes the raw lot and clears its physical bridge.
CREATE OR REPLACE FUNCTION public.record_ham_grating(
  p_source_lot_id uuid,
  p_grated_material_id uuid,
  p_source_quantity_kg numeric,
  p_grated_weight_kg numeric,
  p_waste_weight_kg numeric,
  p_expiration_date date,
  p_idempotency_key uuid,
  p_reason text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  source_condition text;
  source_expiration_date date;
  operation_id uuid;
  output_lot_id uuid;
BEGIN
  SELECT material.required_storage_condition, lot.expiration_date
  INTO source_condition, source_expiration_date
  FROM public.raw_material_lots AS lot
  JOIN public.raw_materials AS material ON material.id = lot.raw_material_id
  WHERE lot.id = p_source_lot_id FOR UPDATE OF lot, material;
  IF NOT FOUND THEN RAISE EXCEPTION 'Ham source lot was not found.' USING ERRCODE = 'P0002'; END IF;
  operation_id := public.record_ham_grating(
    p_source_lot_id, p_grated_material_id, p_source_quantity_kg,
    p_grated_weight_kg, p_waste_weight_kg, p_idempotency_key, p_reason
  );
  SELECT operation.output_lot_id INTO output_lot_id
  FROM public.cheese_preparation_operations AS operation WHERE operation.id = operation_id;
  IF output_lot_id IS NULL THEN RAISE EXCEPTION 'Ham grating did not create an output lot.' USING ERRCODE = '23514'; END IF;
  PERFORM public.make_prepared_product_lot_available_directly(
    output_lot_id, p_expiration_date, source_condition, source_expiration_date
  );
  RETURN operation_id;
END;
$function$;

-- Remove the obsolete internal overload so generated PostgREST types stay canonical.
DROP FUNCTION public.make_prepared_product_lot_available_directly(uuid, date);

-- A prepared intermediate may be dry or refrigerated, matching its source;
-- frozen storage remains reserved for finished products.
CREATE OR REPLACE FUNCTION public.guard_raw_material_lot_quantity()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $function$
BEGIN
  IF OLD.status <> 'available' AND NEW.quantity IS DISTINCT FROM OLD.quantity AND NOT (
    OLD.status = 'quarantine' AND NEW.quantity = 0 AND NEW.remaining_value = 0
    AND NEW.storage_condition IN ('dry', 'refrigerated')
    AND EXISTS (
      SELECT 1 FROM public.prepared_ingredient_product_lot_migrations AS transfer
      JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
      JOIN public.raw_materials AS material ON material.id = OLD.raw_material_id
      JOIN public.inventory_locations AS location ON location.id = NEW.inventory_location_id
      WHERE transfer.raw_material_lot_id = OLD.id AND transfer.transfer_type = 'direct_preparation'
        AND transfer.quality_release_decision_id IS NULL
        AND transfer.transferred_quantity = OLD.quantity
        AND transfer.transferred_value IS NOT DISTINCT FROM OLD.remaining_value
        AND product_lot.product_id = material.prepared_product_id
        AND product_lot.quantity = OLD.quantity
        AND product_lot.remaining_value IS NOT DISTINCT FROM OLD.remaining_value
        AND product_lot.status = 'available' AND product_lot.expiration_date = NEW.expiration_date
        AND product_lot.inventory_location_id = NEW.inventory_location_id
        AND location.location_use = 'prepared_ingredient'
        AND location.storage_condition = NEW.storage_condition
        AND material.required_storage_condition = NEW.storage_condition
    )
  ) THEN
    RAISE EXCEPTION 'Quarantined raw material lot quantity cannot be changed.' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.guard_raw_material_lot_quantity() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.transfer_intermediate_product_lot_location(
  p_lot_id uuid, p_destination_location_id uuid, p_reason text, p_idempotency_key uuid
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  source_location public.inventory_locations%ROWTYPE;
  destination_location public.inventory_locations%ROWTYPE;
  existing_operation public.product_lot_location_transfer_operations%ROWTYPE;
  transfer_operation_id uuid;
  expected_use text;
BEGIN
  IF NOT coalesce(public.is_admin(auth.uid()), false) THEN RAISE EXCEPTION 'Only an administrator may transfer product lots.' USING ERRCODE = '42501'; END IF;
  IF p_lot_id IS NULL OR p_destination_location_id IS NULL OR p_idempotency_key IS NULL
     OR nullif(btrim(p_reason), '') IS NULL OR length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'Lot, destination, reason and idempotency key are required.' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_idempotency_key::text, 0));
  SELECT * INTO existing_operation FROM public.product_lot_location_transfer_operations WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.product_lot_id = p_lot_id AND existing_operation.destination_location_id = p_destination_location_id
       AND existing_operation.reason = btrim(p_reason) THEN RETURN existing_operation.id; END IF;
    RAISE EXCEPTION 'The idempotency key was already used for a different transfer.' USING ERRCODE = '23505';
  END IF;
  SELECT * INTO lot FROM public.product_lots WHERE id = p_lot_id FOR UPDATE;
  IF NOT FOUND OR lot.quantity <= 0 OR lot.status <> 'available'
     OR (lot.expiration_date IS NOT NULL AND lot.expiration_date < current_date) THEN
    RAISE EXCEPTION 'Only a non-expired available product lot with balance can be transferred.' USING ERRCODE = '23514';
  END IF;
  SELECT CASE WHEN EXISTS (
    SELECT 1 FROM public.products AS product JOIN public.product_families AS family ON family.id = product.family_id
    WHERE product.id = lot.product_id AND family.slug = 'ingredientes-preparados' AND family.is_active AND family.deleted_at IS NULL
  ) OR EXISTS (SELECT 1 FROM public.recipe_items AS item WHERE item.product_id = lot.product_id)
    THEN 'prepared_ingredient' ELSE 'finished_product' END INTO expected_use;
  PERFORM 1 FROM public.inventory_locations AS location
  WHERE location.id IN (lot.inventory_location_id, p_destination_location_id) ORDER BY location.id FOR SHARE;
  SELECT * INTO source_location FROM public.inventory_locations WHERE id = lot.inventory_location_id AND is_active AND deleted_at IS NULL;
  SELECT * INTO destination_location FROM public.inventory_locations WHERE id = p_destination_location_id AND is_active AND deleted_at IS NULL;
  IF NOT FOUND OR source_location.id IS NULL OR destination_location.id = source_location.id
     OR source_location.location_use IS DISTINCT FROM expected_use
     OR (expected_use = 'prepared_ingredient' AND source_location.storage_condition NOT IN ('dry', 'refrigerated'))
     OR destination_location.location_use IS DISTINCT FROM expected_use
     OR destination_location.storage_condition IS DISTINCT FROM source_location.storage_condition THEN
    RAISE EXCEPTION 'Source and destination must be distinct active locations compatible with the product and its current condition.' USING ERRCODE = '23514';
  END IF;
  UPDATE public.product_lots SET inventory_location_id = destination_location.id,
    location_name = destination_location.name, updated_at = now() WHERE id = lot.id;
  INSERT INTO public.product_lot_location_transfer_operations (
    idempotency_key, product_lot_id, source_location_id, destination_location_id,
    quantity, remaining_value, storage_condition, reason, transferred_by
  ) VALUES (p_idempotency_key, lot.id, source_location.id, destination_location.id,
    lot.quantity, lot.remaining_value, source_location.storage_condition, btrim(p_reason), auth.uid())
  RETURNING id INTO transfer_operation_id;
  RETURN transfer_operation_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.transfer_intermediate_product_lot_location(uuid, uuid, text, uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.transfer_intermediate_product_lot_location(uuid, uuid, text, uuid) TO authenticated;

-- Keep the legacy cost-missing guard. Remove the recovery branch from the
-- public settlement RPC and make the old recovery routine unreachable.
CREATE OR REPLACE FUNCTION public.settle_production_cost(
  p_production_order_id uuid, p_labor_cost numeric, p_overhead_cost numeric, p_idempotency_key uuid
) RETURNS uuid
LANGUAGE sql SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT public.settle_production_cost_standard(
    p_production_order_id, p_labor_cost, p_overhead_cost, p_idempotency_key
  );
$function$;
REVOKE ALL ON FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.settle_production_cost(uuid, numeric, numeric, uuid) TO authenticated;
DROP FUNCTION public.recover_legacy_intermediate_output_cost(uuid, numeric, numeric, uuid);

COMMIT;
