BEGIN;

ALTER TABLE public.prepared_ingredient_product_lot_migrations
  ALTER COLUMN quality_release_decision_id DROP NOT NULL;
ALTER TABLE public.prepared_ingredient_product_lot_migrations
  DROP CONSTRAINT IF EXISTS prepared_ingredient_product_lot_migrations_transfer_type_check;
ALTER TABLE public.prepared_ingredient_product_lot_migrations
  ADD CONSTRAINT prepared_ingredient_product_lot_migrations_transfer_type_check
  CHECK (
    (transfer_type = 'direct_preparation' AND quality_release_decision_id IS NULL)
    OR (transfer_type IN ('backfill', 'quality_release') AND quality_release_decision_id IS NOT NULL)
  );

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
            'MP-PAL-QUESO-PARTY', 'MP-PAL-QUESO-TRAD',
            'MP-JAM-RALLADO', 'MP-QSO-RALLADO'
          ))
        OR
        (transfer.transfer_type IN ('backfill', 'quality_release')
          AND decision.subject_type = 'raw_material_lot'
          AND decision.raw_material_lot_id = raw_lot.id
          AND decision.decision = 'release'
          AND inspection.status = 'passed')
      )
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
  AND (product_lot.expiration_date IS NULL OR product_lot.expiration_date >= CURRENT_DATE)
  AND public.prepared_product_lot_has_quality_release(product_lot.id, product_lot.product_id)
ORDER BY product_lot.expiration_date NULLS LAST, product_lot.created_at;

CREATE OR REPLACE FUNCTION public.make_prepared_product_lot_available_directly(
  p_raw_material_lot_id uuid,
  p_expiration_date date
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
  source_expiration_date date;
  existing_transfer public.prepared_ingredient_product_lot_migrations%ROWTYPE;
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

  SELECT * INTO raw_lot FROM public.raw_material_lots
  WHERE id = p_raw_material_lot_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Prepared output lot was not found.' USING ERRCODE = 'P0002'; END IF;

  SELECT * INTO existing_transfer FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = raw_lot.id FOR UPDATE;
  IF FOUND THEN
    SELECT lot.id INTO v_product_lot_id FROM public.product_lots AS lot
    WHERE lot.id = existing_transfer.product_lot_id
      AND lot.expiration_date = p_expiration_date;
    IF existing_transfer.transfer_type = 'direct_preparation'
       AND v_product_lot_id IS NOT NULL THEN
      RETURN v_product_lot_id;
    END IF;
    RAISE EXCEPTION 'Prepared output lot already has a different inventory disposition.' USING ERRCODE = '23514';
  END IF;

  expected_expiration := timezone('America/Mexico_City', statement_timestamp())::date + 7;
  IF p_expiration_date IS NULL OR p_expiration_date IS DISTINCT FROM expected_expiration THEN
    RAISE EXCEPTION 'The internal expiration must be exactly seven calendar days after preparation.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO material FROM public.raw_materials
  WHERE id = raw_lot.raw_material_id FOR UPDATE;
  IF NOT FOUND OR material.prepared_product_id IS NULL
     OR material.internal_code NOT IN (
       'MP-PAL-QUESO-PARTY', 'MP-PAL-QUESO-TRAD',
       'MP-JAM-RALLADO', 'MP-QSO-RALLADO'
     )
     OR raw_lot.status <> 'quarantine' OR raw_lot.quantity <= 0
     OR raw_lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'This preparation output is not eligible for direct product inventory.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO operation FROM public.cheese_preparation_operations
  WHERE output_lot_id = raw_lot.id
  ORDER BY created_at, id LIMIT 1;
  IF NOT FOUND OR NOT (
    (operation.operation_type = 'cut'
      AND ((material.internal_code = 'MP-PAL-QUESO-PARTY' AND operation.stick_presentation = 'party')
        OR (material.internal_code = 'MP-PAL-QUESO-TRAD' AND operation.stick_presentation = 'traditional')))
    OR (operation.operation_type = 'grate'
      AND ((material.internal_code = 'MP-JAM-RALLADO' AND operation.source_material_id = (
          SELECT id FROM public.raw_materials WHERE internal_code = 'MP-JAMON'))
        OR (material.internal_code = 'MP-QSO-RALLADO' AND operation.source_material_id = (
          SELECT id FROM public.raw_materials WHERE internal_code = 'MP-QSO-RECORTE'))))
  ) THEN
    RAISE EXCEPTION 'Prepared output does not match an approved direct-inventory preparation.' USING ERRCODE = '23514';
  END IF;

  IF material.required_storage_condition IS DISTINCT FROM 'refrigerated'
     OR material.default_storage_use IS DISTINCT FROM 'prepared_ingredient'
     OR material.default_inventory_location_id IS NULL THEN
    RAISE EXCEPTION 'Configure refrigerated semielaborado storage for this prepared ingredient.' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO storage_location FROM public.inventory_locations
  WHERE id = material.default_inventory_location_id FOR SHARE;
  IF NOT FOUND OR NOT storage_location.is_active OR storage_location.deleted_at IS NOT NULL
     OR storage_location.location_use IS DISTINCT FROM 'prepared_ingredient'
     OR storage_location.storage_condition IS DISTINCT FROM 'refrigerated' THEN
    RAISE EXCEPTION 'The configured prepared-ingredient location is not active refrigerated semielaborado storage.' USING ERRCODE = '23514';
  END IF;

  SELECT * INTO prepared_product FROM public.products
  WHERE id = material.prepared_product_id AND is_active AND deleted_at IS NULL
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Prepared ingredient product is unavailable.' USING ERRCODE = '23514';
  END IF;

  SELECT source_lot.expiration_date INTO source_expiration_date
  FROM public.cheese_preparation_operations AS prep
  JOIN public.raw_material_lots AS source_lot ON source_lot.id = prep.source_lot_id
  WHERE prep.output_lot_id = raw_lot.id OR prep.secondary_lot_id = raw_lot.id
  ORDER BY prep.created_at, prep.id LIMIT 1;
  IF source_expiration_date IS NOT NULL AND p_expiration_date >= source_expiration_date THEN
    RAISE EXCEPTION 'La caducidad de la preparación no puede ser igual o posterior a la del lote de origen.'
      USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE product_id = material.prepared_product_id AND lot_number = raw_lot.lot_number
  ) THEN RAISE EXCEPTION 'A product lot with this preparation lot number already exists.' USING ERRCODE = '23505'; END IF;

  INSERT INTO public.product_lots (
    product_id, lot_number, expiration_date, quantity, initial_quantity,
    remaining_value, status, released_at, released_by,
    inventory_location_id, location_name
  ) VALUES (
    material.prepared_product_id, raw_lot.lot_number, p_expiration_date,
    raw_lot.quantity, raw_lot.quantity, raw_lot.remaining_value, 'available',
    now(), auth.uid(), storage_location.id, storage_location.name
  ) RETURNING id INTO v_product_lot_id;

  INSERT INTO public.prepared_ingredient_product_lot_migrations (
    raw_material_lot_id, product_lot_id, quality_release_decision_id,
    transfer_type, transferred_quantity, transferred_value, transferred_by
  ) VALUES (
    raw_lot.id, v_product_lot_id, NULL, 'direct_preparation',
    raw_lot.quantity, raw_lot.remaining_value, auth.uid()
  ) RETURNING id INTO transfer_id;

  SELECT coalesce(sum(CASE WHEN movement_type = 'entry' THEN quantity
                           WHEN movement_type = 'exit' THEN -quantity ELSE 0 END), 0)
  INTO previous_stock
  FROM public.inventory_movements
  WHERE product_id = material.prepared_product_id;
  new_stock := previous_stock + raw_lot.quantity;
  INSERT INTO public.inventory_movements (
    item_type, item_id, movement_type, quantity, previous_stock, new_stock,
    reference_type, reference_id, product_id, notes, created_by
  ) VALUES (
    'product', material.prepared_product_id, 'entry', raw_lot.quantity,
    previous_stock, new_stock, 'prepared_ingredient_direct_preparation',
    transfer_id, material.prepared_product_id,
    'Ingrediente preparado disponible al registrar la preparación; lote ' || raw_lot.lot_number,
    auth.uid()
  );

  -- Keep the source lot row as an idempotent trace anchor, outside both inventories.
  -- The prepared product lot above is the sole physical and valued inventory balance.
  UPDATE public.raw_material_lots
  SET quantity = 0, remaining_value = 0, expiration_date = p_expiration_date,
      storage_condition = 'refrigerated', inventory_location_id = storage_location.id,
      updated_at = now()
  WHERE id = raw_lot.id;
  RETURN v_product_lot_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.make_prepared_product_lot_available_directly(uuid, date)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.record_cheese_cut(
  p_source_lot_id uuid,
  p_stick_presentation text,
  p_stick_material_id uuid,
  p_trim_material_id uuid,
  p_source_quantity_kg numeric,
  p_piece_count integer,
  p_stick_weight_kg numeric,
  p_trim_weight_kg numeric,
  p_waste_weight_kg numeric,
  p_expiration_date date,
  p_idempotency_key uuid,
  p_reason text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  operation_id uuid;
  v_output_lot_id uuid;
BEGIN
  operation_id := public.record_cheese_cut(
    p_source_lot_id, p_stick_presentation, p_stick_material_id, p_trim_material_id,
    p_source_quantity_kg, p_piece_count, p_stick_weight_kg, p_trim_weight_kg,
    p_waste_weight_kg, p_idempotency_key, p_reason
  );
  SELECT operation.output_lot_id INTO v_output_lot_id
  FROM public.cheese_preparation_operations AS operation WHERE operation.id = operation_id;
  PERFORM public.make_prepared_product_lot_available_directly(v_output_lot_id, p_expiration_date);
  RETURN operation_id;
END;
$function$;

CREATE FUNCTION public.record_cheese_grating(
  p_trim_lot_id uuid,
  p_grated_material_id uuid,
  p_source_quantity_kg numeric,
  p_grated_weight_kg numeric,
  p_waste_weight_kg numeric,
  p_expiration_date date,
  p_idempotency_key uuid,
  p_reason text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  operation_id uuid;
  v_output_lot_id uuid;
BEGIN
  operation_id := public.record_cheese_grating(
    p_trim_lot_id, p_grated_material_id, p_source_quantity_kg,
    p_grated_weight_kg, p_waste_weight_kg, p_idempotency_key, p_reason
  );
  SELECT operation.output_lot_id INTO v_output_lot_id
  FROM public.cheese_preparation_operations AS operation WHERE operation.id = operation_id;
  PERFORM public.make_prepared_product_lot_available_directly(v_output_lot_id, p_expiration_date);
  RETURN operation_id;
END;
$function$;

CREATE FUNCTION public.record_ham_grating(
  p_source_lot_id uuid,
  p_grated_material_id uuid,
  p_source_quantity_kg numeric,
  p_grated_weight_kg numeric,
  p_waste_weight_kg numeric,
  p_expiration_date date,
  p_idempotency_key uuid,
  p_reason text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  operation_id uuid;
  v_output_lot_id uuid;
BEGIN
  operation_id := public.record_ham_grating(
    p_source_lot_id, p_grated_material_id, p_source_quantity_kg,
    p_grated_weight_kg, p_waste_weight_kg, p_idempotency_key, p_reason
  );
  SELECT operation.output_lot_id INTO v_output_lot_id
  FROM public.cheese_preparation_operations AS operation WHERE operation.id = operation_id;
  PERFORM public.make_prepared_product_lot_available_directly(v_output_lot_id, p_expiration_date);
  RETURN operation_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_cheese_cut(uuid, text, uuid, uuid, numeric, integer, numeric, numeric, numeric, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_cheese_grating(uuid, uuid, numeric, numeric, numeric, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_ham_grating(uuid, uuid, numeric, numeric, numeric, uuid, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.record_cheese_cut(uuid, text, uuid, uuid, numeric, integer, numeric, numeric, numeric, date, uuid, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_cheese_grating(uuid, uuid, numeric, numeric, numeric, date, uuid, text)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_ham_grating(uuid, uuid, numeric, numeric, numeric, date, uuid, text)
  TO authenticated;

COMMIT;