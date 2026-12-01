BEGIN;

SELECT set_config('test.ham_admin_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_source_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_grated_material_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_prepared_product_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_source_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_source_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_invalid_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_grating_key', gen_random_uuid()::text, true);
SELECT set_config('test.ham_frozen_location_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_frozen_lot_id', gen_random_uuid()::text, true);
SELECT set_config('test.ham_frozen_grating_key', gen_random_uuid()::text, true);

INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES (current_setting('test.ham_admin_id')::uuid, 'authenticated', 'authenticated',
  'ham-grating-' || current_setting('test.ham_admin_id') || '@example.test', now(), now());
INSERT INTO public.profiles (id, full_name, email, role)
VALUES (current_setting('test.ham_admin_id')::uuid, 'Ham grating test admin',
  'ham-grating-' || current_setting('test.ham_admin_id') || '@example.test', 'admin');
INSERT INTO public.user_roles (user_id, role)
VALUES (current_setting('test.ham_admin_id')::uuid, 'admin');

INSERT INTO public.units_of_measure (id, name, code)
VALUES (gen_random_uuid(), 'Kilogram test', 'kg')
ON CONFLICT (code) DO UPDATE SET name = excluded.name, is_active = true, deleted_at = null;

INSERT INTO public.raw_materials (id, slug, name, internal_code, unit_of_measure_id, current_stock, average_cost, last_cost)
VALUES
  (current_setting('test.ham_source_material_id')::uuid, 'ham-source-' || left(current_setting('test.ham_admin_id'), 8),
   'Jamón de prueba', 'MP-JAMON', (SELECT id FROM public.units_of_measure WHERE code = 'kg'), 0.5000, 80, 80),
  (current_setting('test.ham_grated_material_id')::uuid, 'ham-grated-' || left(current_setting('test.ham_admin_id'), 8),
   'Jamón rallado de prueba', 'MP-JAM-RALLADO', (SELECT id FROM public.units_of_measure WHERE code = 'kg'), 0, 0, 0);

INSERT INTO public.products (
  id, category_id, family_id, unit_of_measure_id, slug, internal_code,
  name, status, is_active, min_stock
)
SELECT current_setting('test.ham_prepared_product_id')::uuid, family.category_id, family.id,
  material.unit_of_measure_id,
  'ham-grated-prepared-' || left(current_setting('test.ham_admin_id'), 8),
  'HAM-GRATED-PREP-' || left(current_setting('test.ham_admin_id'), 8),
  material.name, 'active', true, 0
FROM public.raw_materials AS material
JOIN public.product_families AS family ON family.slug = 'ingredientes-preparados'
WHERE material.id = current_setting('test.ham_grated_material_id')::uuid;
UPDATE public.raw_materials
SET prepared_product_id = current_setting('test.ham_prepared_product_id')::uuid
WHERE id = current_setting('test.ham_grated_material_id')::uuid;

INSERT INTO public.inventory_locations (id, slug, name, location_use, storage_condition)
VALUES
  (current_setting('test.ham_location_id')::uuid,
   'ham-grating-' || left(current_setting('test.ham_admin_id'), 8), 'Ham prepared-ingredient refrigerator', 'prepared_ingredient', 'refrigerated'),
  (current_setting('test.ham_source_location_id')::uuid,
   'ham-source-' || left(current_setting('test.ham_admin_id'), 8), 'Ham raw-material refrigerator', 'raw_material', 'refrigerated'),
  (current_setting('test.ham_frozen_location_id')::uuid,
   'ham-frozen-' || left(current_setting('test.ham_admin_id'), 8), 'Ham frozen incoming storage', 'raw_material', 'frozen');
UPDATE public.raw_materials
SET required_storage_condition = 'refrigerated',
    default_storage_use = 'raw_material',
    default_inventory_location_id = current_setting('test.ham_source_location_id')::uuid
WHERE id = current_setting('test.ham_source_material_id')::uuid;
UPDATE public.raw_materials
SET required_storage_condition = 'refrigerated',
    default_storage_use = 'prepared_ingredient',
    default_inventory_location_id = current_setting('test.ham_location_id')::uuid
WHERE id = current_setting('test.ham_grated_material_id')::uuid;

INSERT INTO public.raw_material_lots (id, raw_material_id, lot_number, quantity, unit_cost, status, inventory_location_id)
VALUES (current_setting('test.ham_source_lot_id')::uuid, current_setting('test.ham_source_material_id')::uuid,
  'HAM-SOURCE-' || left(current_setting('test.ham_admin_id'), 8), 0.5000, 80, 'available',
  current_setting('test.ham_source_location_id')::uuid);
INSERT INTO public.raw_material_lots (id, raw_material_id, lot_number, quantity, unit_cost, remaining_value, status)
VALUES (current_setting('test.ham_invalid_lot_id')::uuid, current_setting('test.ham_source_material_id')::uuid,
  'HAM-NO-PREPARATION-ORIGIN-' || left(current_setting('test.ham_admin_id'), 8), 0.1000, 80, 8, 'quarantine');
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock,
  reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.ham_source_material_id')::uuid, 'entry', 0.5000, 0, 0.5000,
  'ham_grating_test_seed', current_setting('test.ham_source_lot_id')::uuid, 'Isolated test opening balance');

SELECT set_config('request.jwt.claim.sub', current_setting('test.ham_admin_id'), true);
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  v_inspection_count bigint;
BEGIN
  SELECT count(*) INTO v_inspection_count FROM public.quality_inspections;
  BEGIN
    PERFORM public.record_prepared_ingredient_quality_inspection(
      current_setting('test.ham_invalid_lot_id')::uuid,
      0.0100,
      'Invalid origin must not inspect',
      '[{"criterion":"Aptitud","passed":true}]'::jsonb,
      '[]'::jsonb
    );
    RAISE EXCEPTION 'Quality accepted a prepared lot without a preparation origin.';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  IF (SELECT count(*) FROM public.quality_inspections) <> v_inspection_count
     OR (SELECT status FROM public.raw_material_lots WHERE id = current_setting('test.ham_invalid_lot_id')::uuid) <> 'quarantine'
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.ham_invalid_lot_id')::uuid) <> 8 THEN
    RAISE EXCEPTION 'Invalid prepared origin changed inspection or inventory state.';
  END IF;
END;
$test$;
SELECT set_config('test.ham_grating_id', public.record_ham_grating(
  current_setting('test.ham_source_lot_id')::uuid,
  current_setting('test.ham_grated_material_id')::uuid,
  0.5000, 0.4800, 0.0200,
  (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.ham_grating_key')::uuid,
  'Prueba aislada de rallado: 0.4800 kg aprovechables y 0.0200 kg de merma'
)::text, true);
SELECT set_config('test.ham_grating_retry_id', public.record_ham_grating(
  current_setting('test.ham_source_lot_id')::uuid,
  current_setting('test.ham_grated_material_id')::uuid,
  0.5000, 0.4800, 0.0200,
  (timezone('America/Mexico_City', statement_timestamp())::date + 7),
  current_setting('test.ham_grating_key')::uuid,
  'Prueba aislada de rallado: 0.4800 kg aprovechables y 0.0200 kg de merma'
)::text, true);
SELECT set_config('test.ham_pending_lot_status', (
  SELECT output_lot.status FROM public.cheese_preparation_operations AS operation
  JOIN public.raw_material_lots AS output_lot ON output_lot.id = operation.output_lot_id
  WHERE operation.id = current_setting('test.ham_grating_id')::uuid
), true);
SELECT set_config('test.ham_pending_stock', (
  SELECT current_stock::text FROM public.raw_materials
  WHERE id = current_setting('test.ham_grated_material_id')::uuid
), true);
SELECT set_config('test.ham_pending_movement_count', (
  SELECT count(*)::text FROM public.inventory_movements
  WHERE reference_type = 'ingredient_preparation'
    AND reference_id = current_setting('test.ham_grating_id')::uuid
), true);
SELECT set_config('test.ham_inspection_id', public.record_prepared_ingredient_quality_inspection(
  (SELECT output_lot_id FROM public.cheese_preparation_operations WHERE id = current_setting('test.ham_grating_id')::uuid),
  0.0500,
  'Prepared ham grating Quality check',
  '[{"criterion":"Appearance","expected_value":"Suitable","actual_value":"Suitable","passed":true}]'::jsonb,
  '[]'::jsonb
)::text, true);

RESET ROLE;

DO $test$
DECLARE
  v_operation public.cheese_preparation_operations%ROWTYPE;
  v_initial_movement_count bigint;
BEGIN
  SELECT * INTO v_operation FROM public.cheese_preparation_operations
  WHERE id = current_setting('test.ham_grating_id')::uuid;
  v_initial_movement_count := current_setting('test.ham_pending_movement_count')::bigint;

  IF current_setting('test.ham_grating_retry_id')::uuid <> v_operation.id
     OR v_operation.operation_type <> 'grate'
     OR v_operation.source_lot_id <> current_setting('test.ham_source_lot_id')::uuid
     OR v_operation.source_material_id <> current_setting('test.ham_source_material_id')::uuid
     OR v_operation.output_material_id <> current_setting('test.ham_grated_material_id')::uuid
     OR v_operation.source_quantity <> 0.5000
     OR v_operation.source_cost <> 40.0000
     OR v_operation.output_weight_kg <> 0.4800
     OR v_operation.output_cost <> 38.4000
     OR v_operation.waste_quantity <> 0.0200
     OR v_operation.waste_cost <> 1.6000
     OR v_operation.unexplained_quantity <> 0
     OR v_operation.unexplained_cost <> 0
     OR current_setting('test.ham_pending_lot_status') <> 'quarantine'
     OR current_setting('test.ham_pending_stock')::numeric <> 0 THEN
    RAISE EXCEPTION 'Ham grating weights and costs did not reconcile or the retry returned a different operation.';
  END IF;

  IF (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.ham_source_lot_id')::uuid) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.ham_source_lot_id')::uuid) <> 0
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.ham_source_material_id')::uuid) <> 0
     OR v_initial_movement_count <> 1
     OR (SELECT count(*) FROM public.cheese_preparation_operations
         WHERE idempotency_key = current_setting('test.ham_grating_key')::uuid) <> 1
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'ingredient_preparation' AND reference_id = v_operation.id) <> 1 THEN
    RAISE EXCEPTION 'Ham grating retry duplicated a movement or failed to consume the source lot exactly once.';
  END IF;

  IF v_operation.source_cost <> v_operation.output_cost + v_operation.waste_cost + v_operation.unexplained_cost
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = v_operation.output_lot_id) <> 0
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = v_operation.output_lot_id) <> 0
     OR (SELECT status FROM public.raw_material_lots WHERE id = v_operation.output_lot_id) <> 'quarantine'
     OR (SELECT expiration_date FROM public.raw_material_lots WHERE id = v_operation.output_lot_id) <> current_date + 7
     OR (SELECT inventory_location_id FROM public.raw_material_lots WHERE id = v_operation.output_lot_id) <> current_setting('test.ham_location_id')::uuid
     OR NOT EXISTS (
       SELECT 1 FROM public.prepared_ingredient_product_lot_migrations AS transfer
       JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
       WHERE transfer.raw_material_lot_id = v_operation.output_lot_id
         AND transfer.transfer_type = 'direct_preparation'
         AND transfer.transferred_quantity = 0.4800 AND transfer.transferred_value = 38.4000
         AND transfer.quality_release_decision_id IS NULL
         AND product_lot.product_id = current_setting('test.ham_prepared_product_id')::uuid
         AND product_lot.status = 'available' AND product_lot.quantity = 0.4800
         AND product_lot.remaining_value = 38.4000
         AND product_lot.expiration_date = current_date + 7
         AND product_lot.inventory_location_id = current_setting('test.ham_location_id')::uuid
     )
     OR (SELECT count(*) FROM public.inventory_movements
         WHERE reference_type = 'prepared_ingredient_direct_preparation'
           AND reference_id = (SELECT transfer.id FROM public.prepared_ingredient_product_lot_migrations AS transfer
             WHERE transfer.raw_material_lot_id = v_operation.output_lot_id)) <> 1
     OR EXISTS (SELECT 1 FROM public.quality_inspections
       WHERE subject_type = 'raw_material_lot' AND raw_material_lot_id = v_operation.output_lot_id)
     OR EXISTS (SELECT 1 FROM public.quality_release_decisions
       WHERE raw_material_lot_id = v_operation.output_lot_id) THEN
    RAISE EXCEPTION 'Ham grating must preserve cost and immediately create one refrigerated intermediate lot without a Quality inspection.';
  END IF;
END;
$test$;

-- Frozen incoming ham must not be grated until an approved safe-use or
-- controlled-thawing procedure exists; rejection must leave physical stock,
-- valuation, operations, output lots and movements unchanged.
UPDATE public.raw_materials
SET current_stock = current_stock + 0.1000
WHERE id = current_setting('test.ham_source_material_id')::uuid;
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, quantity, unit_cost, remaining_value,
  status, inventory_location_id, storage_condition
) VALUES (
  current_setting('test.ham_frozen_lot_id')::uuid,
  current_setting('test.ham_source_material_id')::uuid,
  'HAM-FROZEN-' || left(current_setting('test.ham_admin_id'), 8),
  0.1000, 80, 8, 'available',
  current_setting('test.ham_frozen_location_id')::uuid, 'frozen'
);
INSERT INTO public.inventory_movements (item_type, item_id, movement_type, quantity, previous_stock, new_stock,
  reference_type, reference_id, notes)
VALUES ('raw_material', current_setting('test.ham_source_material_id')::uuid, 'entry', 0.1000,
  (SELECT current_stock - 0.1000 FROM public.raw_materials WHERE id = current_setting('test.ham_source_material_id')::uuid),
  (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.ham_source_material_id')::uuid),
  'frozen_preparation_test_seed', current_setting('test.ham_frozen_lot_id')::uuid, 'Frozen incoming ham for grating guard regression');
SET LOCAL ROLE authenticated;
DO $frozen_ham_grating_rejected$
DECLARE
  v_rejected boolean := false;
  v_stock numeric;
  v_operations bigint;
  v_lots bigint;
  v_movements bigint;
BEGIN
  SELECT current_stock INTO v_stock FROM public.raw_materials
  WHERE id = current_setting('test.ham_source_material_id')::uuid;
  SELECT count(*) INTO v_operations FROM public.cheese_preparation_operations;
  SELECT count(*) INTO v_lots FROM public.raw_material_lots;
  SELECT count(*) INTO v_movements FROM public.inventory_movements;
  BEGIN
    PERFORM public.record_ham_grating(
      current_setting('test.ham_frozen_lot_id')::uuid,
      current_setting('test.ham_grated_material_id')::uuid,
      0.1000, 0.0900, 0.0100,
      (timezone('America/Mexico_City', statement_timestamp())::date + 7),
      current_setting('test.ham_frozen_grating_key')::uuid,
      'Reject frozen ham without approved thawing procedure'
    );
  EXCEPTION WHEN check_violation THEN
    v_rejected := true;
  END;
  IF NOT v_rejected
     OR (SELECT quantity FROM public.raw_material_lots WHERE id = current_setting('test.ham_frozen_lot_id')::uuid) <> 0.1000
     OR (SELECT remaining_value FROM public.raw_material_lots WHERE id = current_setting('test.ham_frozen_lot_id')::uuid) <> 8
     OR (SELECT current_stock FROM public.raw_materials WHERE id = current_setting('test.ham_source_material_id')::uuid) <> v_stock
     OR (SELECT count(*) FROM public.cheese_preparation_operations) <> v_operations
     OR (SELECT count(*) FROM public.raw_material_lots) <> v_lots
     OR (SELECT count(*) FROM public.inventory_movements) <> v_movements THEN
    RAISE EXCEPTION 'Frozen ham grating must reject without changing the lot, stock, operations, outputs or movements.';
  END IF;
END;
$frozen_ham_grating_rejected$;
RESET ROLE;

ROLLBACK;
