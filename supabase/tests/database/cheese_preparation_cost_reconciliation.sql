BEGIN;

SELECT set_config('test.initial_cheese_movement_count', (
  SELECT count(*)::text FROM public.inventory_movements WHERE reference_type = 'cheese_preparation'
), true);
SELECT set_config('test.admin_id', gen_random_uuid()::text, true);
SELECT set_config('test.source_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.party_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.traditional_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.trim_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.grated_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.location_id', gen_random_uuid()::text, true);
SELECT set_config('test.alt_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.expired_source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.cut_key', gen_random_uuid()::text, true);
SELECT set_config('test.grate_key', gen_random_uuid()::text, true);
SELECT set_config('test.rounding_source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.rounding_cut_key', gen_random_uuid()::text, true);
SELECT set_config('test.authorized_tiny_source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.authorized_tiny_cut_key', gen_random_uuid()::text, true);
SELECT set_config('test.tiny_source_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.tiny_source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.tiny_cut_key', gen_random_uuid()::text, true);
SELECT set_config('test.source_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.dry_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.raw_fridge_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.unclassified_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.fefo_product_id', gen_random_uuid()::text, true);
SELECT set_config('test.fefo_recipe_id', gen_random_uuid()::text, true);
SELECT set_config('test.fefo_order_id', gen_random_uuid()::text, true);
SELECT set_config('test.fefo_item_id', gen_random_uuid()::text, true);
SELECT set_config('test.non_admin_id', gen_random_uuid()::text, true);
SELECT set_config('test.held_transfer_key', gen_random_uuid()::text, true);
SELECT set_config('test.held_transfer_back_key', gen_random_uuid()::text, true);
SELECT set_config('test.available_transfer_key', gen_random_uuid()::text, true);
SELECT set_config('test.frozen_storage_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.raw_alt_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.frozen_cheese_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.frozen_trim_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.frozen_cut_key', gen_random_uuid()::text, true);
SELECT set_config('test.frozen_grate_key', gen_random_uuid()::text, true);
SELECT set_config('test.purchased_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.quarantined_purchased_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.purchased_transfer_key', gen_random_uuid()::text, true);
SELECT set_config('test.quarantined_transfer_key', gen_random_uuid()::text, true);

INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES (current_setting('test.admin_id')::uuid, 'authenticated', 'authenticated',
  'cheese-preparation-' || current_setting('test.admin_id') || '@example.test', now(), now());
INSERT INTO public.profiles (id, full_name, email, role)
VALUES (current_setting('test.admin_id')::uuid, 'Cheese preparation test admin',
  'cheese-preparation-' || current_setting('test.admin_id') || '@example.test', 'admin');
INSERT INTO public.user_roles (user_id, role)
VALUES (current_setting('test.admin_id')::uuid, 'admin');

INSERT INTO public.units_of_measure (id, name, code)
VALUES
  (gen_random_uuid(), 'Kilogram test', 'kg'),
  (gen_random_uuid(), 'Piece test', 'pza')
ON CONFLICT (code) DO UPDATE SET name = excluded.name, is_active = true, deleted_at = null;

-- Keep this fixture isolated when run against a catalog that already has the
-- canonical prepared-material codes.
UPDATE public.raw_materials
SET internal_code = 'CHEESE-TEST-EXISTING-' || id::text
WHERE internal_code IN (
  'MP-QSO-CHED-FUER',
  'MP-PAL-QUESO-PARTY', 'MP-PAL-QUESO-TRAD',
  'MP-QSO-RECORTE', 'MP-QSO-RALLADO'
);

INSERT INTO public.raw_materials (id, slug, name, internal_code, unit_of_measure_id, current_stock, average_cost, last_cost)
VALUES
  (current_setting('test.source_material_id')::uuid, 'cheese-source-' || left(current_setting('test.admin_id'), 8), 'Queso de prueba con nombre distinto', 'MP-QSO-CHED-FUER', (SELECT id FROM public.units_of_measure WHERE code = 'kg'), 0.907, 20, 20),
  (current_setting('test.party_material_id')::uuid, 'cheese-party-' || left(current_setting('test.admin_id'), 8), 'Palitos Party de prueba', 'MP-PAL-QUESO-PARTY', (SELECT id FROM public.units_of_measure WHERE code = 'pza'), 0, 0, 0),
  (current_setting('test.traditional_material_id')::uuid, 'cheese-trad-' || left(current_setting('test.admin_id'), 8), 'Palitos tradicionales de prueba', 'MP-PAL-QUESO-TRAD', (SELECT id FROM public.units_of_measure WHERE code = 'pza'), 0, 0, 0),
  (current_setting('test.trim_material_id')::uuid, 'cheese-trim-' || left(current_setting('test.admin_id'), 8), 'Recorte de queso de prueba', 'MP-QSO-RECORTE', (SELECT id FROM public.units_of_measure WHERE code = 'kg'), 0, 0, 0),
  (current_setting('test.grated_material_id')::uuid, 'cheese-grated-' || left(current_setting('test.admin_id'), 8), 'Queso rallado de prueba', 'MP-QSO-RALLADO', (SELECT id FROM public.units_of_measure WHERE code = 'kg'), 0, 0, 0),
  (current_setting('test.tiny_source_material_id')::uuid, 'cheese-tiny-source-' || left(current_setting('test.admin_id'), 8), 'Queso mínimo de prueba', 'CHEESE-TINY-TEST', (SELECT id FROM public.units_of_measure WHERE code = 'kg'), 0.0003, 20, 20);
-- Direct preparation must resolve to real intermediate products in the prepared-ingredient family.
INSERT INTO public.products (
  id, category_id, family_id, unit_of_measure_id, slug, internal_code,
  name, status, is_active, min_stock
)
SELECT gen_random_uuid(), family.category_id, family.id, material.unit_of_measure_id,
  'cheese-test-prepared-' || left(current_setting('test.admin_id'), 8) || '-' || right(material.id::text, 8),
  'CHEESE-TEST-PREP-' || left(current_setting('test.admin_id'), 8) || '-' || right(material.id::text, 8),
  material.name, 'active', true, 0
FROM public.raw_materials AS material
JOIN public.product_families AS family
  ON family.slug = 'ingredientes-preparados'
WHERE material.id IN (
  current_setting('test.party_material_id')::uuid,
  current_setting('test.traditional_material_id')::uuid,
  current_setting('test.trim_material_id')::uuid,
  current_setting('test.grated_material_id')::uuid
);
UPDATE public.raw_materials AS material
SET prepared_product_id = product.id
FROM public.products AS product
WHERE material.id IN (
    current_setting('test.party_material_id')::uuid,
    current_setting('test.traditional_material_id')::uuid,
    current_setting('test.trim_material_id')::uuid,
    current_setting('test.grated_material_id')::uuid
  )
  AND product.internal_code =
    'CHEESE-TEST-PREP-' || left(current_setting('test.admin_id'), 8) || '-' || right(material.id::text, 8);

INSERT INTO public.inventory_locations (id, slug, name, location_use, storage_condition)
VALUES
  (current_setting('test.source_location_id')::uuid, 'cheese-source-' || left(current_setting('test.admin_id'), 8), 'Test raw-material refrigerator', 'raw_material', 'refrigerated'),
  (current_setting('test.location_id')::uuid, 'cheese-prep-' || left(current_setting('test.admin_id'), 8), 'Test prepared-ingredient refrigerator', 'prepared_ingredient', 'refrigerated'),
  (current_setting('test.alt_location_id')::uuid, 'cheese-prep-alt-' || left(current_setting('test.admin_id'), 8), 'Test second prepared-ingredient refrigerator', 'prepared_ingredient', 'refrigerated'),
  (current_setting('test.dry_location_id')::uuid, 'cheese-dry-' || left(current_setting('test.admin_id'), 8), 'Test dry storage', 'prepared_ingredient', 'dry'),
  (current_setting('test.raw_fridge_location_id')::uuid, 'cheese-raw-fridge-' || left(current_setting('test.admin_id'), 8), 'Test raw-material refrigerator location', 'raw_material', 'refrigerated');
INSERT INTO public.inventory_locations (id, slug, name, location_use, storage_condition)
VALUES
  (current_setting('test.frozen_storage_location_id')::uuid, 'cheese-frozen-raw-' || left(current_setting('test.admin_id'), 8), 'Test frozen raw-material storage', 'raw_material', 'frozen'),
  (current_setting('test.raw_alt_location_id')::uuid, 'cheese-raw-alt-' || left(current_setting('test.admin_id'), 8), 'Test second raw-material refrigerator', 'raw_material', 'refrigerated');
INSERT INTO public.inventory_locations (id, slug, name)
VALUES (current_setting('test.unclassified_location_id')::uuid,
  'legacy-location-' || left(current_setting('test.admin_id'), 8), 'Legacy refrigerator that requires explicit classification');
UPDATE public.raw_materials
SET required_storage_condition = 'refrigerated',
    default_storage_use = 'prepared_ingredient',
    default_inventory_location_id = current_setting('test.location_id')::uuid
WHERE id IN (
  current_setting('test.party_material_id')::uuid,
  current_setting('test.traditional_material_id')::uuid,
  current_setting('test.trim_material_id')::uuid,
  current_setting('test.grated_material_id')::uuid
);
UPDATE public.raw_materials
SET required_storage_condition = 'refrigerated',
    default_storage_use = 'raw_material',
    default_inventory_location_id = current_setting('test.source_location_id')::uuid
WHERE id = current_setting('test.source_material_id')::uuid;

DO $prepared_ingredients_cannot_be_frozen$
BEGIN
  BEGIN
    UPDATE public.raw_materials
    SET required_storage_condition = 'frozen'
    WHERE id = current_setting('test.grated_material_id')::uuid;
    RAISE EXCEPTION 'prepared ingredient policy accepted frozen storage';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.raw_materials
    WHERE id = current_setting('test.grated_material_id')::uuid
      AND required_storage_condition = 'refrigerated'
      AND default_storage_use = 'prepared_ingredient'
  ) THEN
    RAISE EXCEPTION 'rejected frozen prepared-ingredient policy changed its configuration';
  END IF;
END;
$prepared_ingredients_cannot_be_frozen$;

INSERT INTO public.products (id, slug, internal_code, name, status, unit_of_measure_id)
VALUES (
  current_setting('test.fefo_product_id')::uuid,
  'cheese-retention-' || left(current_setting('test.admin_id'), 8),
  'CHEESE-RETENTION-' || left(current_setting('test.admin_id'), 8),
  'Prepared cheese retention FEFO test', 'active',
  (SELECT id FROM public.units_of_measure WHERE code = 'kg')
);
INSERT INTO public.recipes (id, product_id, name, yield_quantity, unit_of_measure_id, is_active)
VALUES (
  current_setting('test.fefo_recipe_id')::uuid,
  current_setting('test.fefo_product_id')::uuid,
  'Prepared cheese retention FEFO test', 1,
  (SELECT id FROM public.units_of_measure WHERE code = 'kg'), true
);
UPDATE public.raw_materials
SET required_storage_condition = 'refrigerated',
    default_storage_use = 'prepared_ingredient',
    default_inventory_location_id = current_setting('test.location_id')::uuid
WHERE id IN (
  current_setting('test.party_material_id')::uuid,
  current_setting('test.traditional_material_id')::uuid,
  current_setting('test.trim_material_id')::uuid,
  current_setting('test.grated_material_id')::uuid
);

INSERT INTO public.raw_material_lots (id, raw_material_id, lot_number, quantity, unit_cost, status, inventory_location_id, storage_condition)
VALUES (current_setting('test.source_lot_id')::uuid, current_setting('test.source_material_id')::uuid,
  'CHEESE-SOURCE-' || left(current_setting('test.admin_id'), 8), 0.907, 20, 'available', current_setting('test.source_location_id')::uuid, 'refrigerated');
INSERT INTO public.raw_material_lots (id, raw_material_id, lot_number, expiration_date, quantity, unit_cost, status, inventory_location_id, storage_condition)
VALUES (current_setting('test.expired_source_lot_id')::uuid, current_setting('test.source_material_id')::uuid,
  'CHEESE-EXPIRED-SOURCE-' || left(current_setting('test.admin_id'), 8), current_date - 1,
  0.1000, 20, 'available', current_setting('test.source_location_id')::uuid, 'refrigerated');
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.source_material_id')::uuid, 'entry', 0.907, 0, 0.907,
  'cheese_preparation_test_seed', current_setting('test.source_lot_id')::uuid, 'Test-only opening balance');
INSERT INTO public.raw_material_lots (id, raw_material_id, lot_number, quantity, unit_cost, status, inventory_location_id, storage_condition)
VALUES (current_setting('test.tiny_source_lot_id')::uuid, current_setting('test.tiny_source_material_id')::uuid,
  'CHEESE-TINY-' || left(current_setting('test.admin_id'), 8), 0.0003, 20, 'available', current_setting('test.source_location_id')::uuid, 'refrigerated');
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.tiny_source_material_id')::uuid, 'entry', 0.0003, 0, 0.0003,
  'cheese_preparation_test_seed', current_setting('test.tiny_source_lot_id')::uuid, 'Smallest supported weight balance');

DO $test$
BEGIN
  IF has_table_privilege('anon', 'public.cheese_preparation_operations', 'SELECT')
     OR has_table_privilege('anon', 'public.cheese_preparation_operations', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'public.cheese_preparation_operations', 'SELECT')
     OR has_table_privilege('authenticated', 'public.cheese_preparation_operations', 'INSERT') THEN
    RAISE EXCEPTION 'Cheese preparation operation table privileges are invalid (anon SELECT %, anon INSERT %, authenticated SELECT %, authenticated INSERT %).',
      has_table_privilege('anon', 'public.cheese_preparation_operations', 'SELECT'),
      has_table_privilege('anon', 'public.cheese_preparation_operations', 'INSERT'),
      has_table_privilege('authenticated', 'public.cheese_preparation_operations', 'SELECT'),
      has_table_privilege('authenticated', 'public.cheese_preparation_operations', 'INSERT');
  END IF;
END;
$test$;

SELECT set_config('request.jwt.claim.sub', current_setting('test.admin_id'), true);
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  v_source_stock numeric(14,4);
  v_party_stock numeric(14,4);
  v_traditional_stock numeric(14,4);
  v_trim_stock numeric(14,4);
  v_cheese_movement_count bigint;
  v_operation_count bigint;
  v_lot_count bigint;
  v_movement_count bigint;
BEGIN
  SELECT current_stock INTO v_source_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid;
  SELECT current_stock INTO v_party_stock FROM public.raw_materials WHERE id = current_setting('test.party_material_id')::uuid;
  SELECT current_stock INTO v_traditional_stock FROM public.raw_materials WHERE id = current_setting('test.traditional_material_id')::uuid;
  SELECT current_stock INTO v_trim_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid;
  SELECT count(*) INTO v_cheese_movement_count FROM public.inventory_movements WHERE reference_type = 'cheese_preparation';
  SELECT count(*) INTO v_operation_count FROM public.cheese_preparation_operations;
  SELECT count(*) INTO v_lot_count FROM public.raw_material_lots;
  SELECT count(*) INTO v_movement_count FROM public.inventory_movements;
  BEGIN
    PERFORM public.record_cheese_cut(
      current_setting('test.source_lot_id')::uuid, 'party',
      current_setting('test.traditional_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
      0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(), 'Debe rechazar Party acreditado como tradicional'
    );
    RAISE EXCEPTION 'Party presentation accepted the traditional stick material.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM public.record_cheese_cut(
      current_setting('test.tiny_source_lot_id')::uuid, 'party',
      current_setting('test.party_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
      0.0003, 1, 0.0002, 0.0001, 0, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(), 'Debe rechazar materia prima kg que no es queso'
    );
    RAISE EXCEPTION 'Cheese cut accepted a kg raw material that is not the authorized cheese.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM public.record_cheese_cut(
      current_setting('test.source_lot_id')::uuid, 'traditional',
      current_setting('test.party_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
      0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(), 'Debe rechazar tradicional acreditado como Party'
    );
    RAISE EXCEPTION 'Traditional presentation accepted the Party stick material.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM public.record_cheese_cut(
      current_setting('test.source_lot_id')::uuid, 'party',
      current_setting('test.party_material_id')::uuid, current_setting('test.grated_material_id')::uuid,
      0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(), 'Debe rechazar queso rallado como recorte'
    );
    RAISE EXCEPTION 'Cheese cut accepted a non-trim material as the trim output.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM public.record_cheese_cut(
      current_setting('test.expired_source_lot_id')::uuid, 'party',
      current_setting('test.party_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
      0.1000, 10, 0.0700, 0.0200, 0.0100, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(), 'Debe rechazar lote de queso vencido'
    );
    RAISE EXCEPTION 'Cheese cut accepted an expired source lot.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  IF EXISTS (SELECT 1 FROM public.cheese_preparation_operations WHERE source_lot_id = current_setting('test.source_lot_id')::uuid)
     OR EXISTS (SELECT 1 FROM public.cheese_preparation_operations WHERE source_lot_id = current_setting('test.expired_source_lot_id')::uuid)
     OR EXISTS (SELECT 1 FROM public.cheese_preparation_operations WHERE source_lot_id = current_setting('test.tiny_source_lot_id')::uuid)
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation') IS DISTINCT FROM v_cheese_movement_count
     OR (SELECT count(*) FROM public.cheese_preparation_operations) IS DISTINCT FROM v_operation_count
     OR (SELECT count(*) FROM public.raw_material_lots) IS DISTINCT FROM v_lot_count
     OR (SELECT count(*) FROM public.inventory_movements) IS DISTINCT FROM v_movement_count
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) IS DISTINCT FROM v_source_stock
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.tiny_source_material_id')::uuid) IS DISTINCT FROM 0.0003
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.tiny_source_lot_id')::uuid) IS DISTINCT FROM 0.0003
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.party_material_id')::uuid) IS DISTINCT FROM v_party_stock
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.traditional_material_id')::uuid) IS DISTINCT FROM v_traditional_stock
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) IS DISTINCT FROM v_trim_stock
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.expired_source_lot_id')::uuid) <> 0.1000
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.expired_source_lot_id')::uuid) <> 'available' THEN
    RAISE EXCEPTION 'Rejected presentation crossings wrote partial operations or movements.';
  END IF;
END;
$test$;
DO $rounding_fixture_policy$
DECLARE
  v_output_material_id uuid;
  v_source_condition text;
  v_required_condition text;
  v_storage_use text;
  v_destination_id uuid;
  v_location_use text;
  v_location_condition text;
BEGIN
  FOR v_output_material_id IN
    SELECT unnest(ARRAY[
      current_setting('test.party_material_id')::uuid,
      current_setting('test.trim_material_id')::uuid
    ])
  LOOP
    SELECT source.storage_condition, material.required_storage_condition,
           material.default_storage_use, material.default_inventory_location_id,
           location.location_use, location.storage_condition
    INTO v_source_condition, v_required_condition, v_storage_use,
         v_destination_id, v_location_use, v_location_condition
    FROM public.raw_material_lots AS source
    JOIN public.raw_materials AS material ON material.id = v_output_material_id
    LEFT JOIN public.inventory_locations AS location
      ON location.id = material.default_inventory_location_id
    WHERE source.id = current_setting('test.source_lot_id')::uuid;
    IF v_source_condition IS DISTINCT FROM 'refrigerated'
       OR v_required_condition IS DISTINCT FROM 'refrigerated'
       OR v_storage_use IS DISTINCT FROM 'prepared_ingredient'
       OR v_location_use IS DISTINCT FROM 'prepared_ingredient'
       OR v_location_condition IS DISTINCT FROM 'refrigerated' THEN
      RAISE EXCEPTION 'Rounding fixture storage policy mismatch for output material %: source %, required %, use %, destination %, destination use %, destination condition %.',
        v_output_material_id, v_source_condition, v_required_condition, v_storage_use,
        v_destination_id, v_location_use, v_location_condition;
    END IF;
  END LOOP;
END;
$rounding_fixture_policy$;

SELECT set_config('test.cut_id', public.record_cheese_cut(
  current_setting('test.source_lot_id')::uuid,
  'party',
  current_setting('test.party_material_id')::uuid,
  current_setting('test.trim_material_id')::uuid,
  0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.cut_key')::uuid,
  '907 g: 65 palitos Party, recorte y merma medidos'
)::text, true);
SELECT set_config('test.cut_retry_id', public.record_cheese_cut(
  current_setting('test.source_lot_id')::uuid,
  'party',
  current_setting('test.party_material_id')::uuid,
  current_setting('test.trim_material_id')::uuid,
  0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.cut_key')::uuid,
  '907 g: 65 palitos Party, recorte y merma medidos'
)::text, true);
RESET ROLE;

DO $test$
DECLARE
  v_cut public.cheese_preparation_operations%ROWTYPE;
  v_stick_transfer public.prepared_ingredient_product_lot_migrations%ROWTYPE;
  v_trim_transfer public.prepared_ingredient_product_lot_migrations%ROWTYPE;
BEGIN
  SELECT * INTO v_cut FROM public.cheese_preparation_operations WHERE id = current_setting('test.cut_id')::uuid;
  IF current_setting('test.cut_retry_id')::uuid <> v_cut.id
     OR v_cut.operation_type <> 'cut' OR v_cut.source_quantity <> 0.907
     OR v_cut.stick_presentation <> 'party'
     OR v_cut.output_weight_kg <> 0.650 OR v_cut.piece_count <> 65
     OR v_cut.output_cost <> 13.0000 OR v_cut.secondary_quantity <> 0.245
     OR v_cut.secondary_cost <> 4.9000 OR v_cut.waste_quantity <> 0.012
     OR v_cut.waste_cost <> 0.2400 OR v_cut.unexplained_quantity <> 0
     OR v_cut.unexplained_cost <> 0 THEN
    RAISE EXCEPTION 'Cheese cut quantities or costs did not reconcile.';
  END IF;
  SELECT * INTO v_stick_transfer FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = v_cut.output_lot_id AND transfer_type = 'direct_preparation';
  SELECT * INTO v_trim_transfer FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = v_cut.secondary_lot_id AND transfer_type = 'direct_preparation';
  IF (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation' AND reference_id = v_cut.id) <> 1
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.source_lot_id')::uuid) <> 0
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.source_lot_id')::uuid) <> 'depleted'
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.source_lot_id')::uuid) <> 0
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) <> 0
     OR v_stick_transfer.id IS NULL OR v_trim_transfer.id IS NULL
     OR (SELECT transfer_type FROM public.prepared_ingredient_product_lot_migrations WHERE id = v_stick_transfer.id) <> 'direct_preparation'
     OR (SELECT transfer_type FROM public.prepared_ingredient_product_lot_migrations WHERE id = v_trim_transfer.id) <> 'direct_preparation'
     OR NOT EXISTS (SELECT 1 FROM public.product_lots
       WHERE id = v_stick_transfer.product_lot_id AND quantity = 65 AND remaining_value = 13
         AND status = 'available' AND inventory_location_id = current_setting('test.location_id')::uuid)
     OR NOT EXISTS (SELECT 1 FROM public.product_lots
       WHERE id = v_trim_transfer.product_lot_id AND quantity = 0.245 AND remaining_value = 4.9
         AND status = 'available' AND inventory_location_id = current_setting('test.location_id')::uuid)
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_cut.output_lot_id) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_cut.output_lot_id) <> 0
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_cut.secondary_lot_id) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_cut.secondary_lot_id) <> 0
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.party_material_id')::uuid) <> 0
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'Cheese cut must create costed, available intermediate product lots exactly once.';
  END IF;
  IF v_cut.source_cost <> v_cut.output_cost + v_cut.secondary_cost + v_cut.waste_cost + v_cut.unexplained_cost THEN
    RAISE EXCEPTION 'Cut cost does not reconcile to its source cost.';
  END IF;
END;
$test$;

-- Selected prepared ingredients are available directly; they do not wait for a Quality inspection.
DO $test$
DECLARE
  v_cut public.cheese_preparation_operations%ROWTYPE;
BEGIN
  SELECT * INTO v_cut FROM public.cheese_preparation_operations WHERE id = current_setting('test.cut_id')::uuid;
  IF EXISTS (SELECT 1 FROM public.quality_inspections
      WHERE raw_material_lot_id IN (v_cut.output_lot_id, v_cut.secondary_lot_id))
     OR EXISTS (SELECT 1 FROM public.quality_release_decisions
      WHERE raw_material_lot_id IN (v_cut.output_lot_id, v_cut.secondary_lot_id))
     OR (SELECT count(*) FROM public.prepared_ingredient_product_lot_migrations
         WHERE raw_material_lot_id IN (v_cut.output_lot_id, v_cut.secondary_lot_id)
           AND transfer_type = 'direct_preparation') <> 2 THEN
    RAISE EXCEPTION 'Direct cheese preparation must not require a Quality inspection or release.';
  END IF;
END;
$test$;
SELECT set_config('test.trim_lot_id', (
  SELECT secondary_lot_id::text FROM public.cheese_preparation_operations WHERE id = current_setting('test.cut_id')::uuid
), true);
DO $test$
DECLARE
  v_operation_count bigint;
  v_movement_count bigint;
  v_trim_stock numeric(14,4);
  v_target_stock numeric(14,4);
BEGIN
  SELECT count(*) INTO v_operation_count FROM public.cheese_preparation_operations;
  SELECT count(*) INTO v_movement_count FROM public.inventory_movements WHERE reference_type = 'cheese_preparation';
  SELECT current_stock INTO v_trim_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid;
  SELECT current_stock INTO v_target_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid;
  BEGIN
    PERFORM public.record_cheese_grating(
      current_setting('test.trim_lot_id')::uuid,
      current_setting('test.source_material_id')::uuid,
      0.245, 0.237, 0.008, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(),
      'Debe rechazar queso de entrada como salida de rallado'
    );
    RAISE EXCEPTION 'Cheese grating accepted a non-grated material.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  IF (SELECT count(*) FROM public.cheese_preparation_operations) <> v_operation_count
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation') <> v_movement_count
     OR NOT EXISTS (
       SELECT 1 FROM public.product_lots AS lot
       JOIN public.prepared_ingredient_product_lot_migrations AS transfer ON transfer.product_lot_id = lot.id
       WHERE transfer.raw_material_lot_id = current_setting('test.trim_lot_id')::uuid
         AND transfer.transfer_type = 'direct_preparation'
         AND lot.quantity = 0.245 AND lot.remaining_value = 4.9000 AND lot.status = 'available'
     )
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 0
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 'quarantine'
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) <> v_trim_stock
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> v_target_stock THEN
    RAISE EXCEPTION 'Rejected grated-material identity wrote partial operations or changed balances.';
  END IF;

  UPDATE public.product_lots
  SET expiration_date = current_date - 1
  WHERE id = (SELECT product_lot_id FROM public.prepared_ingredient_product_lot_migrations
    WHERE raw_material_lot_id = current_setting('test.trim_lot_id')::uuid
      AND transfer_type = 'direct_preparation');
  BEGIN
    PERFORM public.record_cheese_grating(
      current_setting('test.trim_lot_id')::uuid,
      current_setting('test.grated_material_id')::uuid,
      0.245, 0.237, 0.008, (timezone('America/Mexico_City', statement_timestamp())::date + 7), gen_random_uuid(),
      'Debe rechazar recorte vencido'
    );
    RAISE EXCEPTION 'Cheese grating accepted an expired trim lot.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  IF (SELECT count(*) FROM public.cheese_preparation_operations) <> v_operation_count
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation') <> v_movement_count
     OR NOT EXISTS (
       SELECT 1 FROM public.product_lots AS lot
       JOIN public.prepared_ingredient_product_lot_migrations AS transfer ON transfer.product_lot_id = lot.id
       WHERE transfer.raw_material_lot_id = current_setting('test.trim_lot_id')::uuid
         AND transfer.transfer_type = 'direct_preparation'
         AND lot.quantity = 0.245 AND lot.remaining_value = 4.9000 AND lot.status = 'available'
         AND lot.expiration_date = current_date - 1
     )
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 0
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 'quarantine'
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) <> v_trim_stock
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> v_target_stock THEN
    RAISE EXCEPTION 'Rejected expired grating wrote partial operations or changed balances.';
  END IF;
  UPDATE public.product_lots
  SET expiration_date = (timezone('America/Mexico_City', statement_timestamp())::date + 7)
  WHERE id = (SELECT product_lot_id FROM public.prepared_ingredient_product_lot_migrations
    WHERE raw_material_lot_id = current_setting('test.trim_lot_id')::uuid
      AND transfer_type = 'direct_preparation');
END;
$test$;
SELECT set_config('test.grate_id', public.record_cheese_grating(
  current_setting('test.trim_lot_id')::uuid,
  current_setting('test.grated_material_id')::uuid,
  0.245,
  0.237, 0.008, (timezone('America/Mexico_City', statement_timestamp())::date + 7), current_setting('test.grate_key')::uuid,
  '245 g de recorte: 237 g rallados y 8 g de merma'
)::text, true);
SELECT set_config('test.legacy_grated_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.grated_output_cost', (
  SELECT output_cost::text FROM public.cheese_preparation_operations
  WHERE id = current_setting('test.grate_id')::uuid
), true);
SELECT set_config('test.grate_retry_id', public.record_cheese_grating(
  current_setting('test.trim_lot_id')::uuid,
  current_setting('test.grated_material_id')::uuid,
  0.245,
  0.237, 0.008, (timezone('America/Mexico_City', statement_timestamp())::date + 7), current_setting('test.grate_key')::uuid,
  '245 g de recorte: 237 g rallados y 8 g de merma'
)::text, true);
RESET ROLE;

DO $test$
DECLARE
  v_cut public.cheese_preparation_operations%ROWTYPE;
  v_grate public.cheese_preparation_operations%ROWTYPE;
  v_total_final_cost numeric(18,4);
BEGIN
  SELECT * INTO v_cut FROM public.cheese_preparation_operations WHERE id = current_setting('test.cut_id')::uuid;
  SELECT * INTO v_grate FROM public.cheese_preparation_operations WHERE id = current_setting('test.grate_id')::uuid;
  IF current_setting('test.grate_retry_id')::uuid <> v_grate.id
     OR v_grate.operation_type <> 'grate' OR v_grate.source_quantity <> 0.245
     OR v_grate.output_weight_kg <> 0.237 OR v_grate.output_cost <> 4.7400
     OR v_grate.waste_quantity <> 0.008 OR v_grate.waste_cost <> 0.1600
     OR v_grate.unexplained_quantity <> 0 OR v_grate.unexplained_cost <> 0 THEN
    RAISE EXCEPTION 'Grating quantities or costs did not reconcile.';
  END IF;
  IF (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 0
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 'quarantine'
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.trim_lot_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'Direct-preparation trim bridge should remain quarantined with zero quantity and value.';
  END IF;
  IF NOT EXISTS (
       SELECT 1 FROM public.prepared_ingredient_product_lot_migrations AS transfer
       JOIN public.product_lots AS lot ON lot.id = transfer.product_lot_id
       WHERE transfer.raw_material_lot_id = current_setting('test.trim_lot_id')::uuid
         AND transfer.transfer_type = 'direct_preparation'
         AND lot.quantity = 0 AND lot.status = 'depleted' AND lot.remaining_value = 0
     ) THEN
    RAISE EXCEPTION 'Consumed trim product lot should be depleted with zero quantity and value.';
  END IF;
  IF (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) <> 0
     OR (SELECT current_stock * average_cost FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'Trim bridge raw-material stock/value should remain zero.';
  END IF;
  IF (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation' AND reference_id = v_grate.id) <> 1 THEN
    RAISE EXCEPTION 'Grating retry duplicated or omitted the inventory movement.';
  END IF;
  IF (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
     OR (SELECT average_cost FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'Direct grated output should not leave a raw-material stock balance.';
  END IF;
  IF (SELECT quantity FROM public.raw_material_lots WHERE id = v_grate.output_lot_id) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_grate.output_lot_id) <> 0
     OR NOT EXISTS (
       SELECT 1 FROM public.prepared_ingredient_product_lot_migrations AS transfer
       JOIN public.product_lots AS lot ON lot.id = transfer.product_lot_id
       WHERE transfer.raw_material_lot_id = v_grate.output_lot_id
         AND transfer.transfer_type = 'direct_preparation'
         AND lot.quantity = 0.237 AND lot.remaining_value = v_grate.output_cost AND lot.status = 'available'
     ) THEN
    RAISE EXCEPTION 'Grated output cost was not transferred to its available intermediate product lot.';
  END IF;
  v_total_final_cost := v_cut.output_cost + v_grate.output_cost + v_cut.waste_cost + v_grate.waste_cost;
  IF v_total_final_cost <> v_cut.source_cost OR v_cut.source_cost <> 18.1400 THEN
    RAISE EXCEPTION 'Final cost of sticks, grated cheese, and separate waste does not equal the original cheese lot cost.';
  END IF;
  IF (SELECT count(*) FROM public.cheese_preparation_operations WHERE idempotency_key IN
      (current_setting('test.cut_key')::uuid, current_setting('test.grate_key')::uuid)) <> 2
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation')
       <> current_setting('test.initial_cheese_movement_count')::bigint + 2 THEN
    RAISE EXCEPTION 'Retry duplicated cheese preparation costs or inventory movements.';
  END IF;
END;
$test$;

-- Keep the legacy quarantine/release and storage-correction regression on its own
-- historical lot; direct preparation output above is already product inventory.
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, expiration_date, quantity, unit_cost,
  remaining_value, status, inventory_location_id, storage_condition
)
VALUES (
  current_setting('test.legacy_grated_lot_id')::uuid,
  current_setting('test.grated_material_id')::uuid,
  'CHEESE-LEGACY-GRATED-' || left(current_setting('test.admin_id'), 8),
  current_date + 6, 0.237, 20, 4.7400, 'quarantine',
  current_setting('test.location_id')::uuid, 'refrigerated'
);
INSERT INTO public.cheese_preparation_operations (
  idempotency_key, operation_type, source_lot_id, source_material_id,
  source_quantity, source_unit_cost, source_cost, output_material_id, output_lot_id,
  output_quantity, output_weight_kg, output_cost, secondary_quantity, secondary_cost,
  waste_quantity, waste_cost, unexplained_quantity, unexplained_cost, reason, created_by
)
VALUES (
  gen_random_uuid(), 'grate', current_setting('test.trim_lot_id')::uuid,
  current_setting('test.trim_material_id')::uuid, 0.245, 20, 4.9000,
  current_setting('test.grated_material_id')::uuid,
  current_setting('test.legacy_grated_lot_id')::uuid, 0.237, 0.237, 4.7400,
  0, 0, 0.008, 0.1600, 0, 0, 'Legacy QA release regression fixture',
  current_setting('test.admin_id')::uuid
);
SELECT set_config('test.grated_inspection_id', public.record_prepared_ingredient_quality_inspection(
  current_setting('test.legacy_grated_lot_id')::uuid,
  0.001, 'Grated cheese quality', '[{"criterion":"Appearance","passed":true}]'::jsonb, '[]'::jsonb
)::text, true);
DO $test$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.quality_inspections AS inspection
    WHERE inspection.id = current_setting('test.grated_inspection_id')::uuid
      AND inspection.status = 'passed'
      AND inspection.sampled_quantity = 0.001
      AND inspection.accepted_quantity = 0.001
      AND inspection.rejected_quantity = 0
      AND inspection.subject_type = 'raw_material_lot'
      AND inspection.raw_material_lot_id = current_setting('test.legacy_grated_lot_id')::uuid
  ) THEN
    RAISE EXCEPTION 'Prepared ingredient inspection did not persist an unambiguous passed result.';
  END IF;
END;
$test$;
DO $test$
DECLARE
  v_location_id uuid;
  v_rejected boolean;
  v_output_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
BEGIN
  IF (SELECT location_use FROM public.inventory_locations
      WHERE id = current_setting('test.unclassified_location_id')::uuid) IS NOT NULL
     OR (SELECT storage_condition FROM public.inventory_locations
         WHERE id = current_setting('test.unclassified_location_id')::uuid) IS NOT NULL THEN
    RAISE EXCEPTION 'Legacy locations must remain unclassified until an administrator explicitly configures them.';
  END IF;
  FOREACH v_location_id IN ARRAY ARRAY[
    current_setting('test.dry_location_id')::uuid,
    current_setting('test.raw_fridge_location_id')::uuid
  ] LOOP
    v_rejected := false;
    BEGIN
      PERFORM public.release_prepared_ingredient_quality_lot(
        current_setting('test.grated_inspection_id')::uuid,
        'refrigerated', v_location_id,
        current_date + 5, 'Storage compatibility regression'
      );
    EXCEPTION WHEN check_violation THEN
      v_rejected := true;
    END;
    IF NOT v_rejected THEN
      RAISE EXCEPTION 'Quality must reject grated cheese at an incompatible location %.', v_location_id;
    END IF;
    IF (SELECT status FROM public.raw_material_lots WHERE id = v_output_lot_id) <> 'quarantine'
       OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
       OR EXISTS (SELECT 1 FROM public.quality_release_decisions WHERE raw_material_lot_id = v_output_lot_id)
       OR EXISTS (SELECT 1 FROM public.inventory_movements WHERE item_type = 'raw_material'
         AND item_id = current_setting('test.grated_material_id')::uuid
         AND reference_type = 'prepared_ingredient_quality_release') THEN
      RAISE EXCEPTION 'Rejected storage target changed lot status, stock, release decisions or movements.';
    END IF;
  END LOOP;
END;
$test$;
SELECT set_config('test.grated_release_id', public.release_prepared_ingredient_quality_lot(
  current_setting('test.grated_inspection_id')::uuid, 'refrigerated',
  current_setting('test.location_id')::uuid, current_date + 5, 'Release grated cheese'
)::text, true);
DO $test$
DECLARE
  v_raw_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
  v_material_id uuid := current_setting('test.grated_material_id')::uuid;
  v_output_cost numeric := (SELECT output_cost FROM public.cheese_preparation_operations WHERE id = current_setting('test.grate_id')::uuid);
BEGIN
  IF (SELECT status FROM public.raw_material_lots WHERE id = v_raw_lot_id) <> 'available'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_raw_lot_id) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_raw_lot_id) <> 0
     OR (SELECT current_stock FROM public.raw_materials WHERE id = v_material_id) <> 0
     OR NOT EXISTS (
       SELECT 1
       FROM public.prepared_ingredient_product_lot_migrations AS transfer
       JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
       WHERE transfer.raw_material_lot_id = v_raw_lot_id
         AND transfer.quality_release_decision_id = current_setting('test.grated_release_id')::uuid
         AND transfer.transfer_type = 'quality_release'
         AND transfer.transferred_quantity = 0.237
         AND transfer.transferred_value = v_output_cost
         AND product_lot.status = 'available'
         AND product_lot.quantity = 0.237
         AND product_lot.remaining_value = v_output_cost
         AND product_lot.expiration_date = current_date + 5
         AND product_lot.inventory_location_id = current_setting('test.location_id')::uuid
     )
     OR (SELECT count(*) FROM public.inventory_movements
       WHERE reference_type = 'prepared_ingredient_quality_release'
         AND reference_id = current_setting('test.grated_release_id')::uuid
         AND item_type = 'product') <> 1 THEN
    RAISE EXCEPTION 'Quality did not transfer the grated cheese value to exactly one prepared product lot.';
  END IF;
END;
$test$;
-- The release assertion above covers today's transfer into product_lots.
-- Rebuild the pre-migration raw-lot representation to independently exercise
-- the legacy storage-correction RPC against the state it owns.
SELECT set_config('test.legacy_released_product_lot_id', (
  SELECT product_lot_id::text FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = current_setting('test.legacy_grated_lot_id')::uuid
), true);
RESET ROLE;
DELETE FROM public.inventory_movements
WHERE reference_type = 'prepared_ingredient_quality_release'
  AND reference_id = current_setting('test.grated_release_id')::uuid;
DELETE FROM public.prepared_ingredient_product_lot_migrations
WHERE raw_material_lot_id = current_setting('test.legacy_grated_lot_id')::uuid;
ALTER TABLE public.product_lots DISABLE TRIGGER USER;
DELETE FROM public.product_lots
WHERE id = current_setting('test.legacy_released_product_lot_id')::uuid;
ALTER TABLE public.product_lots ENABLE TRIGGER USER;
ALTER TABLE public.raw_material_lots DISABLE TRIGGER USER;
UPDATE public.raw_material_lots
SET status = 'available', storage_condition = 'dry',
    inventory_location_id = current_setting('test.dry_location_id')::uuid,
    expiration_date = current_date + 6, quantity = 0.237,
    remaining_value = current_setting('test.grated_output_cost')::numeric
WHERE id = current_setting('test.legacy_grated_lot_id')::uuid;
ALTER TABLE public.raw_material_lots ENABLE TRIGGER USER;
UPDATE public.raw_materials
SET current_stock = 0.237,
    average_cost = round(current_setting('test.grated_output_cost')::numeric / 0.237, 4)
WHERE id = current_setting('test.grated_material_id')::uuid;
-- The correction RPC must reject an incompatible configured destination and
-- an unauthorized actor before changing the lot or aggregate stock.
RESET ROLE;
ALTER TABLE public.inventory_locations DISABLE TRIGGER inventory_locations_guard_storage_policy;
UPDATE public.inventory_locations
SET storage_condition = 'dry'
WHERE id = current_setting('test.location_id')::uuid;
ALTER TABLE public.inventory_locations ENABLE TRIGGER inventory_locations_guard_storage_policy;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  v_rejected boolean := false;
  v_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
BEGIN
  BEGIN
    PERFORM public.retain_prepared_ingredient_for_storage_correction(
      current_setting('test.grated_inspection_id')::uuid, 'Reject incompatible destination'
    );
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'available'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id) <> 0.237
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.grated_output_cost')::numeric
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0.237
     OR EXISTS (SELECT 1 FROM public.inventory_movements
       WHERE reference_type = 'prepared_ingredient_storage_correction' AND reference_id = v_lot_id) THEN
    RAISE EXCEPTION 'Incompatible destination atomicity failed: rejected %, status %, quantity %, value %, available stock %, correction movements %.',
      v_rejected,
      (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id),
      (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id),
      (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id),
      (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid),
      (SELECT count(*) FROM public.inventory_movements
       WHERE reference_type = 'prepared_ingredient_storage_correction' AND reference_id = v_lot_id);
  END IF;
END;
$test$;
RESET ROLE;
ALTER TABLE public.inventory_locations DISABLE TRIGGER inventory_locations_guard_storage_policy;
UPDATE public.inventory_locations
SET storage_condition = 'refrigerated'
WHERE id = current_setting('test.location_id')::uuid;
ALTER TABLE public.inventory_locations ENABLE TRIGGER inventory_locations_guard_storage_policy;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', current_setting('test.non_admin_id'), true);
DO $test$
DECLARE
  v_rejected boolean := false;
  v_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
BEGIN
  BEGIN
    PERFORM public.retain_prepared_ingredient_for_storage_correction(
      current_setting('test.grated_inspection_id')::uuid, 'Reject unauthorized correction'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'available'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id) <> 0.237
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.grated_output_cost')::numeric
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0.237
     OR EXISTS (SELECT 1 FROM public.inventory_movements
       WHERE reference_type = 'prepared_ingredient_storage_correction' AND reference_id = v_lot_id) THEN
    RAISE EXCEPTION 'An unauthorized correction must be rejected without partial inventory changes.';
  END IF;
END;
$test$;
SELECT set_config('request.jwt.claim.sub', current_setting('test.admin_id'), true);
SELECT set_config('test.storage_correction_id', public.retain_prepared_ingredient_for_storage_correction(
  current_setting('test.grated_inspection_id')::uuid,
  'Legacy test lot was released in a dry location; retain and correct to refrigerated semielaborated storage'
)::text, true);
SELECT set_config('test.storage_correction_retry_id', public.retain_prepared_ingredient_for_storage_correction(
  current_setting('test.grated_inspection_id')::uuid,
  'Different retry payload is ignored after the original correction is recorded'
)::text, true);

DO $test$
DECLARE
  v_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
  v_release_rejected boolean := false;
BEGIN
  IF current_setting('test.storage_correction_id') <> current_setting('test.storage_correction_retry_id')
     OR NOT EXISTS (
       SELECT 1 FROM public.raw_material_lots AS lot
       WHERE lot.id = v_lot_id AND lot.status = 'hold'
         AND lot.storage_condition = 'refrigerated'
         AND lot.inventory_location_id = current_setting('test.location_id')::uuid
         AND lot.quantity = 0.237 AND lot.remaining_value = current_setting('test.grated_output_cost')::numeric
     )
     OR NOT EXISTS (
       SELECT 1 FROM public.inventory_locations AS location
       WHERE location.id = current_setting('test.location_id')::uuid
         AND location.location_use = 'prepared_ingredient'
         AND location.storage_condition = 'refrigerated'
     )
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'prepared_ingredient_storage_correction' AND reference_id = v_lot_id) <> 1
     OR NOT EXISTS (
       SELECT 1 FROM public.inventory_movements AS movement
       WHERE movement.id = current_setting('test.storage_correction_id')::uuid
         AND movement.movement_type = 'exit' AND movement.quantity = 0.237
         AND movement.previous_stock = 0.237 AND movement.new_stock = 0
         AND movement.created_by = current_setting('test.admin_id')::uuid
         AND movement.notes LIKE '%condición previa dry%'
         AND movement.notes LIKE '%valor conservado ' || current_setting('test.grated_output_cost') || '%'
         AND movement.notes LIKE '%Legacy test lot was released%'
     ) THEN
    RAISE EXCEPTION 'Storage correction must retain the lot, preserve value, remove available stock and be idempotent.';
  END IF;

  BEGIN
    PERFORM public.release_prepared_ingredient_quality_lot(
      current_setting('test.grated_inspection_id')::uuid, 'refrigerated',
      current_setting('test.location_id')::uuid, current_date + 5, 'Retry the old release'
    );
  EXCEPTION WHEN unique_violation THEN
    v_release_rejected := true;
  END;
  IF NOT v_release_rejected
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'hold'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id) <> 0.237
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.grated_output_cost')::numeric
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'prepared_ingredient_quality_release'
           AND reference_id = current_setting('test.grated_release_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'The old Quality decision must not release a corrected lot again.';
  END IF;


END;
$test$;
-- The synthetic open order is needed only for the held-lot FEFO rejection.
-- Create it immediately before that check and remove it immediately after.
RESET ROLE;
INSERT INTO public.production_orders (
  id, production_number, recipe_id, production_status, planned_quantity, produced_quantity
)
VALUES (
  current_setting('test.fefo_order_id')::uuid,
  'CHEESE-RETENTION-' || left(current_setting('test.admin_id'), 8),
  current_setting('test.fefo_recipe_id')::uuid, 'released', 1, 0
);
INSERT INTO public.production_order_items (
  id, production_order_id, raw_material_id, planned_quantity, consumed_quantity, status
)
VALUES (
  current_setting('test.fefo_item_id')::uuid,
  current_setting('test.fefo_order_id')::uuid,
  current_setting('test.grated_material_id')::uuid, 0.001, 0, 'pending'
);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', current_setting('test.admin_id'), true);
DO $test$
DECLARE
  v_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
  v_fefo_rejected boolean := false;
BEGIN
  BEGIN
    PERFORM public.consume_production_material_fefo(
      current_setting('test.fefo_item_id')::uuid,
      (SELECT lot_number FROM public.raw_material_lots WHERE id = v_lot_id),
      gen_random_uuid()
    );
  EXCEPTION WHEN check_violation THEN
    v_fefo_rejected := true;
  END;
  IF NOT v_fefo_rejected
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'hold'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id) <> 0.237
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.grated_output_cost')::numeric
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
     OR EXISTS (SELECT 1 FROM public.production_order_consumptions
       WHERE production_order_item_id = current_setting('test.fefo_item_id')::uuid)
     OR EXISTS (SELECT 1 FROM public.production_material_consumption_operations
       WHERE production_order_item_id = current_setting('test.fefo_item_id')::uuid) THEN
    RAISE EXCEPTION 'FEFO must exclude retained quantity without consuming physical stock or value.';
  END IF;
END;
$test$;
-- The open order exists only to prove FEFO rejects this held raw-lot fixture.
-- Remove it before the separate reinspection and product-lot quality release.
RESET ROLE;
DELETE FROM public.production_order_items
WHERE id = current_setting('test.fefo_item_id')::uuid;
DELETE FROM public.production_orders
WHERE id = current_setting('test.fefo_order_id')::uuid;
SET LOCAL ROLE authenticated;
-- An administrator may move a held lot only between explicitly compatible
-- prepared-ingredient locations; the move preserves its hold and inventory value.
SELECT set_config('test.held_transfer_id', public.transfer_raw_material_lot_location(
  current_setting('test.legacy_grated_lot_id')::uuid,
  current_setting('test.alt_location_id')::uuid,
  'Move retained cheese to the second refrigerated semielaborated location',
  current_setting('test.held_transfer_key')::uuid
)::text, true);
SELECT set_config('test.held_transfer_retry_id', public.transfer_raw_material_lot_location(
  current_setting('test.legacy_grated_lot_id')::uuid,
  current_setting('test.alt_location_id')::uuid,
  'Move retained cheese to the second refrigerated semielaborated location',
  current_setting('test.held_transfer_key')::uuid
)::text, true);
DO $test$
DECLARE
  v_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
  v_rejected boolean := false;
  v_transfer_count integer;
BEGIN
  SELECT count(*) INTO v_transfer_count FROM public.inventory_movements
  WHERE reference_type = 'raw_material_lot_location_transfer'
    AND reference_id = current_setting('test.held_transfer_key')::uuid;
  IF current_setting('test.held_transfer_id') <> current_setting('test.held_transfer_retry_id')
     OR v_transfer_count <> 1
     OR NOT EXISTS (SELECT 1 FROM public.inventory_movements
       WHERE id = current_setting('test.held_transfer_id')::uuid
         AND movement_type = 'transfer' AND quantity = 0.237
         AND previous_stock = 0 AND new_stock = 0
         AND created_by = current_setting('test.admin_id')::uuid
         AND notes LIKE '%lote=' || v_lot_id || '; destino=' || current_setting('test.alt_location_id') || '; origen=' || current_setting('test.location_id') || '%')
     OR NOT EXISTS (SELECT 1 FROM public.raw_material_lots
       WHERE id = v_lot_id AND status = 'hold' AND storage_condition = 'refrigerated'
         AND inventory_location_id = current_setting('test.alt_location_id')::uuid
         AND quantity = 0.237 AND remaining_value = current_setting('test.grated_output_cost')::numeric)
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'A held lot transfer must preserve its state/value, exclude stock and return the same movement on retry.';
  END IF;

  BEGIN
    PERFORM public.transfer_raw_material_lot_location(
      v_lot_id, current_setting('test.dry_location_id')::uuid,
      'Reject incompatible dry destination', gen_random_uuid()
    );
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT inventory_location_id FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.alt_location_id')::uuid
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'hold'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id) <> 0.237
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.grated_output_cost')::numeric
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer') <> 1 THEN
    RAISE EXCEPTION 'An incompatible destination must reject atomically.';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', current_setting('test.non_admin_id'), true);
  v_rejected := false;
  BEGIN
    PERFORM public.transfer_raw_material_lot_location(
      v_lot_id, current_setting('test.location_id')::uuid,
      'Reject unauthorized transfer', gen_random_uuid()
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  PERFORM set_config('request.jwt.claim.sub', current_setting('test.admin_id'), true);
  IF NOT v_rejected
     OR (SELECT inventory_location_id FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.alt_location_id')::uuid
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer') <> 1 THEN
    RAISE EXCEPTION 'An unauthorized transfer must reject without changing the lot or movement history.';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.transfer_raw_material_lot_location(
      v_lot_id, current_setting('test.location_id')::uuid,
      'A reused transfer key cannot target another location',
      current_setting('test.held_transfer_key')::uuid
    );
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT inventory_location_id FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.alt_location_id')::uuid
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer') <> 1 THEN
    RAISE EXCEPTION 'Reusing an idempotency key with a different destination must reject atomically.';
  END IF;

  -- Return the held lot to its configured destination for the subsequent new QA inspection.
  PERFORM public.transfer_raw_material_lot_location(
    v_lot_id, current_setting('test.location_id')::uuid,
    'Return held lot to configured location before the new Quality inspection',
    current_setting('test.held_transfer_back_key')::uuid
  );
  IF (SELECT inventory_location_id FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.location_id')::uuid
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'hold'
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer') <> 2 THEN
    RAISE EXCEPTION 'A second authorized held-lot transfer must preserve hold and be separately traceable.';
  END IF;
END;
$test$;
SELECT set_config('test.corrected_lot_inspection_id', public.record_prepared_ingredient_quality_inspection(
  current_setting('test.legacy_grated_lot_id')::uuid,
  0.001, 'Quality reinspection after storage correction', '[{"criterion":"Appearance","passed":true}]'::jsonb, '[]'::jsonb
)::text, true);
RESET ROLE;
UPDATE public.quality_inspections
SET inspected_at = now() + interval '1 minute'
WHERE id = current_setting('test.corrected_lot_inspection_id')::uuid;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  v_rejected boolean := false;
  v_lot_id uuid := current_setting('test.legacy_grated_lot_id')::uuid;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', current_setting('test.non_admin_id'), true);
  BEGIN
    PERFORM public.release_prepared_ingredient_quality_lot(
      current_setting('test.corrected_lot_inspection_id')::uuid, 'refrigerated',
      current_setting('test.location_id')::uuid, current_date + 5, 'Unauthorized Quality release attempt'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_lot_id) <> 'hold'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_lot_id) <> 0.237
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.grated_output_cost')::numeric
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
     OR EXISTS (SELECT 1 FROM public.quality_release_decisions
       WHERE inspection_id = current_setting('test.corrected_lot_inspection_id')::uuid)
     OR EXISTS (SELECT 1 FROM public.inventory_movements
       WHERE reference_type = 'prepared_ingredient_quality_release'
         AND reference_id IN (SELECT id FROM public.quality_release_decisions
           WHERE inspection_id = current_setting('test.corrected_lot_inspection_id')::uuid)) THEN
    RAISE EXCEPTION 'An unauthorized Quality release must be rejected without partial changes.';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', current_setting('test.admin_id'), true);
END;
$test$;
SELECT set_config('test.corrected_lot_release_id', public.release_prepared_ingredient_quality_lot(
  current_setting('test.corrected_lot_inspection_id')::uuid, 'refrigerated',
  current_setting('test.location_id')::uuid, current_date + 5, 'Quality approved the corrected refrigerated lot'
)::text, true);
SELECT set_config('test.corrected_lot_release_retry_id', public.release_prepared_ingredient_quality_lot(
  current_setting('test.corrected_lot_inspection_id')::uuid, 'refrigerated',
  current_setting('test.location_id')::uuid, current_date + 5, 'Quality approved the corrected refrigerated lot'
)::text, true);
RESET ROLE;
DO $test$
BEGIN
  IF current_setting('test.corrected_lot_release_id') <> current_setting('test.corrected_lot_release_retry_id')
     OR NOT EXISTS (
      SELECT 1 FROM public.raw_material_lots AS lot
      WHERE lot.id = current_setting('test.legacy_grated_lot_id')::uuid
        AND lot.status = 'available' AND lot.quantity = 0
        AND lot.remaining_value = 0
        AND lot.storage_condition = 'refrigerated'
        AND lot.inventory_location_id = current_setting('test.location_id')::uuid
    )
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.grated_material_id')::uuid) <> 0
     OR NOT EXISTS (
       SELECT 1
       FROM public.prepared_ingredient_product_lot_migrations AS transfer
       JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
       WHERE transfer.raw_material_lot_id = current_setting('test.legacy_grated_lot_id')::uuid
         AND transfer.quality_release_decision_id = current_setting('test.corrected_lot_release_id')::uuid
         AND transfer.transfer_type = 'quality_release'
         AND transfer.transferred_quantity = 0.237
         AND transfer.transferred_value = current_setting('test.grated_output_cost')::numeric
         AND product_lot.status = 'available' AND product_lot.quantity = 0.237
         AND product_lot.remaining_value = current_setting('test.grated_output_cost')::numeric
         AND product_lot.expiration_date = current_date + 5
         AND product_lot.inventory_location_id = current_setting('test.location_id')::uuid
     )
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'prepared_ingredient_quality_release'
           AND reference_id IN (current_setting('test.grated_release_id')::uuid, current_setting('test.corrected_lot_release_id')::uuid)) <> 1
     OR (SELECT count(*) FROM public.quality_release_decisions
         WHERE id = current_setting('test.corrected_lot_release_id')::uuid
           AND inspection_id = current_setting('test.corrected_lot_inspection_id')::uuid
           AND decision = 'release') <> 1
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'prepared_ingredient_quality_release'
           AND reference_id = current_setting('test.corrected_lot_release_id')::uuid) <> 1
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'prepared_ingredient_storage_correction'
           AND reference_id = current_setting('test.legacy_grated_lot_id')::uuid) <> 1 THEN
    RAISE EXCEPTION 'The corrected lot must require a separate Quality release and transfer its quantity/value into product inventory exactly once.';
  END IF;
END;
$test$;

-- PostgreSQL accepts the same smallest weight increment as the form: 0.0001 kg.
INSERT INTO public.raw_material_lots (id, raw_material_id, lot_number, quantity, unit_cost, status, inventory_location_id)
VALUES (current_setting('test.authorized_tiny_source_lot_id')::uuid, current_setting('test.source_material_id')::uuid,
  'CHEESE-AUTHORIZED-TINY-' || left(current_setting('test.admin_id'), 8), 0.0003, 20, 'available', current_setting('test.location_id')::uuid);
UPDATE public.raw_materials SET current_stock = 0.0003
WHERE id = current_setting('test.source_material_id')::uuid;
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.source_material_id')::uuid, 'entry', 0.0003, 0, 0.0003,
  'cheese_preparation_test_seed', current_setting('test.authorized_tiny_source_lot_id')::uuid, 'Authorized cheddar small-weight test balance');
SET LOCAL ROLE authenticated;
SELECT set_config('test.tiny_cut_id', public.record_cheese_cut(
  current_setting('test.authorized_tiny_source_lot_id')::uuid, 'party',
  current_setting('test.party_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
  0.0003, 1, 0.0001, 0.0001, 0.0001, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.authorized_tiny_cut_key')::uuid,
  'Peso mínimo de 0.0001 kg por partida'
)::text, true);
RESET ROLE;
DO $test$
DECLARE
  v_cut public.cheese_preparation_operations%ROWTYPE;
BEGIN
  SELECT * INTO v_cut FROM public.cheese_preparation_operations WHERE id = current_setting('test.tiny_cut_id')::uuid;
  IF v_cut.source_quantity <> 0.0003 OR v_cut.output_weight_kg <> 0.0001
     OR v_cut.secondary_quantity <> 0.0001 OR v_cut.waste_quantity <> 0.0001
     OR v_cut.unexplained_quantity <> 0
     OR v_cut.source_material_id <> current_setting('test.source_material_id')::uuid
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.authorized_tiny_source_lot_id')::uuid) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.authorized_tiny_source_lot_id')::uuid) <> 0
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) <> 0 THEN
    RAISE EXCEPTION 'The SQL RPC rejected or changed a valid 0.0001 kg increment.';
  END IF;
END;
$test$;



-- At $129.03/kg, individually rounded cut partitions exceed the rounded input by $0.0001.
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, quantity, unit_cost, remaining_value, status,
  inventory_location_id, storage_condition
)
VALUES (
  current_setting('test.rounding_source_lot_id')::uuid,
  current_setting('test.source_material_id')::uuid,
  'CHEESE-ROUNDING-' || left(current_setting('test.admin_id'), 8),
  0.907, 129.03, 117.0302, 'available',
  current_setting('test.source_location_id')::uuid, 'refrigerated'
);
UPDATE public.raw_materials SET current_stock = 0.907, average_cost = 129.03, last_cost = 129.03
WHERE id = current_setting('test.source_material_id')::uuid;
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.source_material_id')::uuid, 'entry', 0.907, 0, 0.907,
  'cheese_preparation_test_seed', current_setting('test.rounding_source_lot_id')::uuid, 'Rounding allocation test balance');
SET LOCAL ROLE authenticated;
SELECT set_config('test.rounding_cut_id', public.record_cheese_cut(
  current_setting('test.rounding_source_lot_id')::uuid, 'party',
  current_setting('test.party_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
  0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.rounding_cut_key')::uuid,
  'Rounding residual allocation at 129.03 MXN/kg'
)::text, true);
SELECT set_config('test.rounding_retry_id', public.record_cheese_cut(
  current_setting('test.rounding_source_lot_id')::uuid, 'party',
  current_setting('test.party_material_id')::uuid, current_setting('test.trim_material_id')::uuid,
  0.907, 65, 0.650, 0.245, 0.012, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.rounding_cut_key')::uuid,
  'Rounding residual allocation at 129.03 MXN/kg'
)::text, true);
RESET ROLE;

DO $test$
DECLARE
  v_cut public.cheese_preparation_operations%ROWTYPE;
BEGIN
  SELECT * INTO v_cut FROM public.cheese_preparation_operations WHERE id = current_setting('test.rounding_cut_id')::uuid;
  IF current_setting('test.rounding_retry_id')::uuid <> v_cut.id
     OR v_cut.source_cost <> 117.0302 OR v_cut.output_cost <> 83.8694
     OR v_cut.secondary_cost <> 31.6124 OR v_cut.waste_cost <> 1.5484
     OR v_cut.unexplained_cost <> 0
     OR v_cut.source_cost <> v_cut.output_cost + v_cut.secondary_cost + v_cut.waste_cost + v_cut.unexplained_cost
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'cheese_preparation' AND reference_id = v_cut.id) <> 1
     OR (SELECT lot.remaining_value
         FROM public.prepared_ingredient_product_lot_migrations AS transfer
         JOIN public.product_lots AS lot ON lot.id = transfer.product_lot_id
         WHERE transfer.raw_material_lot_id = v_cut.output_lot_id) <> v_cut.output_cost
     OR (SELECT count(*) FROM public.inventory_movements AS movement
         JOIN public.prepared_ingredient_product_lot_migrations AS transfer
           ON transfer.id = movement.reference_id
         WHERE movement.reference_type = 'prepared_ingredient_direct_preparation'
           AND transfer.raw_material_lot_id = v_cut.output_lot_id) <> 1 THEN
    RAISE EXCEPTION 'Rounded cut operation cost, inventory value, or retry movements did not reconcile.';
  END IF;
END;
$test$;

-- A frozen raw-material lot cannot be used for either cheese cut or trim grating
-- until Quality approves a safe use or controlled-thawing procedure.
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, quantity, unit_cost, remaining_value,
  status, inventory_location_id, storage_condition
) VALUES
  (current_setting('test.frozen_cheese_lot_id')::uuid, current_setting('test.source_material_id')::uuid,
   'FROZEN-CHEESE-' || left(current_setting('test.admin_id'), 8), 0.1000, 20, 2, 'available',
   current_setting('test.frozen_storage_location_id')::uuid, 'frozen'),
  (current_setting('test.frozen_trim_lot_id')::uuid, current_setting('test.trim_material_id')::uuid,
   'FROZEN-TRIM-' || left(current_setting('test.admin_id'), 8), 0.1000, 20, 2, 'available',
   current_setting('test.frozen_storage_location_id')::uuid, 'frozen');
UPDATE public.raw_materials
SET current_stock = current_stock + 0.1000
WHERE id = current_setting('test.source_material_id')::uuid;
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.source_material_id')::uuid, 'entry', 0.1000,
  (SELECT current_stock - 0.1000 FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid),
  (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid),
  'frozen_preparation_test_seed', current_setting('test.frozen_cheese_lot_id')::uuid, 'Frozen incoming cheese for preparation guard regression');
UPDATE public.raw_materials
SET current_stock = current_stock + 0.1000
WHERE id = current_setting('test.trim_material_id')::uuid;
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.trim_material_id')::uuid, 'entry', 0.1000,
  (SELECT current_stock - 0.1000 FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid),
  (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid),
  'frozen_preparation_test_seed', current_setting('test.frozen_trim_lot_id')::uuid, 'Frozen incoming trim for preparation guard regression');

SET LOCAL ROLE authenticated;
DO $frozen_cheese_preparation_rejected$
DECLARE
  v_rejected boolean;
  v_error text;
  v_operations bigint;
  v_lots bigint;
  v_movements bigint;
  v_source_stock numeric;
BEGIN
  SELECT count(*) INTO v_operations FROM public.cheese_preparation_operations;
  SELECT count(*) INTO v_lots FROM public.raw_material_lots;
  SELECT count(*) INTO v_movements FROM public.inventory_movements;
  SELECT current_stock INTO v_source_stock FROM public.raw_materials
  WHERE id = current_setting('test.source_material_id')::uuid;
  v_rejected := false;
  BEGIN
    PERFORM public.record_cheese_cut(
      current_setting('test.frozen_cheese_lot_id')::uuid, 'party',
      current_setting('test.party_material_id')::uuid,
      current_setting('test.trim_material_id')::uuid,
      0.1000, 1, 0.0500, 0.0400, 0.0100, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
      current_setting('test.frozen_cut_key')::uuid,
      'Reject frozen cheese without approved thawing procedure'
    );
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.frozen_cheese_lot_id')::uuid) <> 0.1000
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.frozen_cheese_lot_id')::uuid) <> 2
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) <> v_source_stock
     OR (SELECT count(*) FROM public.cheese_preparation_operations) <> v_operations
     OR (SELECT count(*) FROM public.raw_material_lots) <> v_lots
     OR (SELECT count(*) FROM public.inventory_movements) <> v_movements THEN
    RAISE EXCEPTION 'Frozen cheese cut must reject without changing the lot, stock, operations, outputs or movements.';
  END IF;

  SELECT current_stock INTO v_source_stock FROM public.raw_materials
  WHERE id = current_setting('test.trim_material_id')::uuid;
  v_operations := (SELECT count(*) FROM public.cheese_preparation_operations);
  v_lots := (SELECT count(*) FROM public.raw_material_lots);
  v_movements := (SELECT count(*) FROM public.inventory_movements);
  v_rejected := false;
  BEGIN
    PERFORM public.record_cheese_grating(
      current_setting('test.frozen_trim_lot_id')::uuid,
      current_setting('test.grated_material_id')::uuid,
      0.1000, 0.0900, 0.0100, (timezone('America/Mexico_City', statement_timestamp())::date + 7),
      current_setting('test.frozen_grate_key')::uuid,
      'Reject frozen cheese trim without approved thawing procedure'
    );
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR v_error <> 'Frozen cheese trim cannot be grated without an approved thawing procedure.'
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.frozen_trim_lot_id')::uuid) <> 0.1000
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.frozen_trim_lot_id')::uuid) <> 2
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.trim_material_id')::uuid) <> v_source_stock
     OR (SELECT count(*) FROM public.cheese_preparation_operations) <> v_operations
     OR (SELECT count(*) FROM public.raw_material_lots) <> v_lots
     OR (SELECT count(*) FROM public.inventory_movements) <> v_movements THEN
    RAISE EXCEPTION 'Frozen cheese trim grating must reject without changing the lot, stock, operations, outputs or movements.';
  END IF;
END;
$frozen_cheese_preparation_rejected$;
RESET ROLE;

-- A purchased lot remains physical inventory even when moved away from the
-- material's habitual destination; available and quarantined stock both block
-- incompatible reclassification and deactivation.
UPDATE public.raw_materials
SET current_stock = current_stock + 0.7500, average_cost = 20
WHERE id = current_setting('test.source_material_id')::uuid;
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, quantity, unit_cost, remaining_value,
  status, inventory_location_id, storage_condition
) VALUES
  (current_setting('test.purchased_lot_id')::uuid, current_setting('test.source_material_id')::uuid,
   'PURCHASED-CHEESE-' || left(current_setting('test.admin_id'), 8), 0.5000, 20, 10, 'available',
   current_setting('test.source_location_id')::uuid, 'refrigerated'),
  (current_setting('test.quarantined_purchased_lot_id')::uuid, current_setting('test.source_material_id')::uuid,
   'QUARANTINED-CHEESE-' || left(current_setting('test.admin_id'), 8), 0.2500, 20, 5, 'quarantine',
   current_setting('test.source_location_id')::uuid, 'refrigerated');
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock, reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.source_material_id')::uuid, 'entry', 0.7500,
  (SELECT current_stock - 0.7500 FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid),
  (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid),
  'purchased_lot_storage_test_seed', current_setting('test.purchased_lot_id')::uuid, 'Purchased refrigerated lots for location occupancy guard');
-- An available purchased lot transfer preserves quantity, value and aggregate stock;
-- the frozen test lot from the preceding guard remains in the 0.8500 kg total;
-- an idempotent retry returns the same movement.
SELECT set_config('test.available_transfer_id', public.transfer_raw_material_lot_location(
  current_setting('test.purchased_lot_id')::uuid,
  current_setting('test.raw_alt_location_id')::uuid,
  'Move the purchased cheese lot to another compatible raw-material location',
  current_setting('test.purchased_transfer_key')::uuid
)::text, true);
SELECT set_config('test.available_transfer_retry_id', public.transfer_raw_material_lot_location(
  current_setting('test.purchased_lot_id')::uuid,
  current_setting('test.raw_alt_location_id')::uuid,
  'Move the purchased cheese lot to another compatible raw-material location',
  current_setting('test.purchased_transfer_key')::uuid
)::text, true);
DO $available_purchased_lot_transfer$
DECLARE
  v_lot_id uuid := current_setting('test.purchased_lot_id')::uuid;
  v_rejected boolean := false;
BEGIN
  IF current_setting('test.available_transfer_id') <> current_setting('test.available_transfer_retry_id') THEN
    RAISE EXCEPTION 'Purchased-lot transfer retry returned a different operation.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.raw_material_lots
       WHERE id = v_lot_id AND status = 'available' AND storage_condition = 'refrigerated'
         AND inventory_location_id = current_setting('test.raw_alt_location_id')::uuid
         AND quantity = 0.5000 AND remaining_value = 10) THEN
    RAISE EXCEPTION 'Purchased-lot transfer changed its physical quantity, value, status or destination.';
  END IF;
  IF (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) <> 0.8500 THEN
    RAISE EXCEPTION 'Purchased-lot transfer changed aggregate stock: expected 0.8500, got %.',
      (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid);
  END IF;
  IF (SELECT average_cost FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) <> 20 THEN
    RAISE EXCEPTION 'Purchased-lot transfer changed aggregate average cost.';
  END IF;
  IF (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer') <> 3 THEN
    RAISE EXCEPTION 'Purchased-lot transfer duplicated or omitted transfer movements: expected 3, got %.',
      (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer');
  END IF;
  BEGIN
    PERFORM public.transfer_raw_material_lot_location(
      v_lot_id, current_setting('test.dry_location_id')::uuid,
      'Reject incompatible destination for available purchased lot', gen_random_uuid()
    );
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT inventory_location_id FROM public.raw_material_lots WHERE id = v_lot_id) <> current_setting('test.raw_alt_location_id')::uuid
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.source_material_id')::uuid) <> 0.8500
     OR (SELECT count(*) FROM public.inventory_movements WHERE reference_type = 'raw_material_lot_location_transfer') <> 3 THEN
    RAISE EXCEPTION 'An incompatible available purchased-lot transfer must reject atomically.';
  END IF;
END;
$available_purchased_lot_transfer$;
SET LOCAL ROLE authenticated;

SELECT public.transfer_raw_material_lot_location(
  current_setting('test.quarantined_purchased_lot_id')::uuid,
  current_setting('test.raw_alt_location_id')::uuid,
  'Move quarantined purchased cheese lot to second compatible raw-material location',
  current_setting('test.quarantined_transfer_key')::uuid
);
SELECT public.transfer_raw_material_lot_location(
  current_setting('test.quarantined_purchased_lot_id')::uuid,
  current_setting('test.raw_alt_location_id')::uuid,
  'Move quarantined purchased cheese lot to second compatible raw-material location',
  current_setting('test.quarantined_transfer_key')::uuid
);
DO $purchased_lots_protect_their_location$
DECLARE
  v_reclassified boolean := false;
  v_deactivated boolean := false;
BEGIN
  BEGIN
    UPDATE public.inventory_locations
    SET location_use = 'prepared_ingredient', storage_condition = 'refrigerated'
    WHERE id = current_setting('test.raw_alt_location_id')::uuid;
    RAISE EXCEPTION 'Location with transferred purchased lots was reclassified.';
  EXCEPTION WHEN check_violation THEN
    v_reclassified := true;
  END;
  BEGIN
    UPDATE public.inventory_locations SET is_active = false
    WHERE id = current_setting('test.raw_alt_location_id')::uuid;
    RAISE EXCEPTION 'Location with transferred purchased lots was deactivated.';
  EXCEPTION WHEN check_violation THEN
    v_deactivated := true;
  END;
  IF NOT v_reclassified OR NOT v_deactivated
     OR NOT EXISTS (SELECT 1 FROM public.inventory_locations
       WHERE id = current_setting('test.raw_alt_location_id')::uuid
         AND location_use = 'raw_material' AND storage_condition = 'refrigerated' AND is_active)
     OR (SELECT count(*) FROM public.raw_material_lots
       WHERE id IN (current_setting('test.purchased_lot_id')::uuid,
                    current_setting('test.quarantined_purchased_lot_id')::uuid)
         AND inventory_location_id = current_setting('test.raw_alt_location_id')::uuid) <> 2
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.purchased_lot_id')::uuid) <> 0.5000
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.purchased_lot_id')::uuid) <> 10
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.quarantined_purchased_lot_id')::uuid) <> 'quarantine'
     OR (SELECT count(*) FROM public.inventory_movements
       WHERE reference_type = 'raw_material_lot_location_transfer'
         AND reference_id IN (current_setting('test.purchased_transfer_key')::uuid,
                              current_setting('test.quarantined_transfer_key')::uuid)) <> 2 THEN
    RAISE EXCEPTION 'Transferred purchased or quarantined lots did not preserve balances and block incompatible location changes.';
  END IF;
END;
$purchased_lots_protect_their_location$;
RESET ROLE;

-- Direct cheddar grating accepts the refrigerated raw-material lot alongside
-- recorte, and atomically reconciles raw cost, measured waste, and prepared stock.
SELECT set_config('test.raw_cheddar_source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.raw_cheddar_key', gen_random_uuid()::text, true);
UPDATE public.products AS product
SET default_storage_use = 'prepared_ingredient',
    required_storage_condition = 'refrigerated',
    default_inventory_location_id = current_setting('test.location_id')::uuid
FROM public.raw_materials AS material
WHERE material.id = current_setting('test.grated_material_id')::uuid
  AND product.id = material.prepared_product_id;
UPDATE public.raw_materials
SET current_stock = current_stock + 0.2800
WHERE id = current_setting('test.source_material_id')::uuid;
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, expiration_date, quantity,
  unit_cost, remaining_value, status, inventory_location_id, storage_condition
) VALUES (
  current_setting('test.raw_cheddar_source_lot_id')::uuid,
  current_setting('test.source_material_id')::uuid,
  'CHEESE-RAW-GRATE-' || left(current_setting('test.admin_id'), 8),
  current_date + 5, 0.2800, 20, 5.6000, 'available',
  current_setting('test.source_location_id')::uuid, 'refrigerated'
);
INSERT INTO public.inventory_movements (
  item_type, item_id, movement_type, quantity, previous_stock, new_stock,
  reference_type, reference_id, notes
)
SELECT 'raw_material', material.id, 'entry', 0.2800,
  material.current_stock - 0.2800, material.current_stock,
  'direct_preparation_test_seed', current_setting('test.raw_cheddar_source_lot_id')::uuid,
  'Seed refrigerated cheddar for direct-grating regression'
FROM public.raw_materials AS material
WHERE material.id = current_setting('test.source_material_id')::uuid;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', current_setting('test.admin_id'), true);
SELECT set_config('test.raw_cheddar_operation_id', public.record_cheese_grating_from_raw_material(
  current_setting('test.raw_cheddar_source_lot_id')::uuid,
  current_setting('test.grated_material_id')::uuid,
  0.2800, 0.2750, 0.0050,
  current_setting('test.raw_cheddar_key')::uuid,
  'Rallado directo de cheddar refrigerado'
)::text, true);
RESET ROLE;
DO $direct_raw_cheddar_grating$
DECLARE
  v_operation public.cheese_preparation_operations%ROWTYPE;
  v_transfer public.prepared_ingredient_product_lot_migrations%ROWTYPE;
BEGIN
  SELECT * INTO v_operation FROM public.cheese_preparation_operations
  WHERE id = current_setting('test.raw_cheddar_operation_id')::uuid;
  SELECT * INTO v_transfer FROM public.prepared_ingredient_product_lot_migrations
  WHERE raw_material_lot_id = v_operation.output_lot_id;
  IF v_operation.operation_type <> 'grate'
     OR v_operation.source_lot_id <> current_setting('test.raw_cheddar_source_lot_id')::uuid
     OR v_operation.source_cost <> 5.6000 OR v_operation.output_cost <> 5.5000
     OR v_operation.waste_cost <> 0.1000 OR v_operation.unexplained_quantity <> 0
     OR v_transfer.transfer_type <> 'direct_preparation'
     OR v_transfer.transferred_quantity <> 0.2750 OR v_transfer.transferred_value <> 5.5000
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.raw_cheddar_source_lot_id')::uuid) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.raw_cheddar_source_lot_id')::uuid) <> 0
     OR (SELECT quantity FROM public.product_lots WHERE id = v_transfer.product_lot_id) <> 0.2750
     OR (SELECT remaining_value FROM public.product_lots WHERE id = v_transfer.product_lot_id) <> 5.5000
     OR (SELECT expiration_date FROM public.product_lots WHERE id = v_transfer.product_lot_id) <> current_date + 5
     OR (SELECT inventory_location_id FROM public.product_lots WHERE id = v_transfer.product_lot_id) <> current_setting('test.location_id')::uuid
     OR (SELECT count(*) FROM public.inventory_movements
       WHERE reference_type = 'prepared_ingredient_direct_preparation'
         AND reference_id = v_transfer.id AND movement_type = 'entry' AND quantity = 0.2750) <> 1 THEN
    RAISE EXCEPTION 'Direct cheddar grating did not reconcile source, output, waste, expiry, destination, and traceability.';
  END IF;
END;
$direct_raw_cheddar_grating$;

ROLLBACK;
