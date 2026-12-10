BEGIN;

INSERT INTO auth.users (id, aud, role, email, created_at, updated_at)
VALUES (
  'e1800000-0000-4000-8000-000000000001',
  'authenticated',
  'authenticated',
  'mass-reservation-admin@example.test',
  now(),
  now()
);

INSERT INTO public.profiles (id, full_name, email, role)
VALUES (
  'e1800000-0000-4000-8000-000000000001',
  'Mass Reservation Admin',
  'mass-reservation-admin@example.test',
  'admin'
);

INSERT INTO public.user_roles (user_id, role)
VALUES ('e1800000-0000-4000-8000-000000000001', 'admin');

INSERT INTO public.units_of_measure (id, name, code)
VALUES
  ('e1810000-0000-4000-8000-000000000001', 'Kilogram', 'kg'),
  ('e1810000-0000-4000-8000-000000000002', 'Piece', 'mass-reservation-piece');

INSERT INTO public.inventory_locations (
  id, slug, name, is_active, location_use, storage_condition
) VALUES (
  'e18a0000-0000-4000-8000-000000000001',
  'mass-reservation-prepared-storage', 'Mass Reservation Prepared Storage',
  true, 'prepared_ingredient', 'refrigerated'
);
INSERT INTO public.products (
  id, slug, internal_code, name, status, unit_of_measure_id, category_id, family_id
)
VALUES
  (
    'e1820000-0000-4000-8000-000000000001',
    'mass-reservation-dough',
    'MRC-DOUGH',
    'Mass Reservation Dough',
    'active',
    'e1810000-0000-4000-8000-000000000001',
    (SELECT category_id FROM public.product_families WHERE slug = 'ingredientes-preparados'),
    (SELECT id FROM public.product_families WHERE slug = 'ingredientes-preparados')
  ),
  (
    'e1820000-0000-4000-8000-000000000002',
    'mass-reservation-final',
    'MRC-FINAL',
    'Mass Reservation Final Product',
    'active',
    'e1810000-0000-4000-8000-000000000002',
    NULL,
    NULL
  ),
  (
    'e1820000-0000-4000-8000-000000000003',
    'mass-reservation-prepared-mix',
    'MRC-PREPARED-MIX',
    'Mass Reservation Prepared Mix',
    'active',
    'e1810000-0000-4000-8000-000000000001',
    (SELECT category_id FROM public.product_families WHERE slug = 'ingredientes-preparados'),
    (SELECT id FROM public.product_families WHERE slug = 'ingredientes-preparados')
  );

INSERT INTO public.raw_materials (
  id, slug, internal_code, name, unit_of_measure_id,
  current_stock, average_cost, last_cost, is_active
)
VALUES (
  'e1830000-0000-4000-8000-000000000001',
  'mass-reservation-flour',
  'MRC-FLOUR',
  'Mass Reservation Flour',
  'e1810000-0000-4000-8000-000000000001',
  0,
  0,
  0,
  true
);

INSERT INTO public.recipes (
  id, product_id, name, yield_quantity, unit_of_measure_id, is_active
)
VALUES
  (
    'e1840000-0000-4000-8000-000000000001',
    'e1820000-0000-4000-8000-000000000001',
    'Mass Reservation Dough Recipe',
    2,
    'e1810000-0000-4000-8000-000000000001',
    true
  ),
  (
    'e1840000-0000-4000-8000-000000000002',
    'e1820000-0000-4000-8000-000000000002',
    'Mass Reservation Final Recipe',
    100,
    'e1810000-0000-4000-8000-000000000002',
    true
  ),
  (
    'e1840000-0000-4000-8000-000000000003',
    'e1820000-0000-4000-8000-000000000003',
    'Mass Reservation Prepared Mix Recipe',
    1,
    'e1810000-0000-4000-8000-000000000001',
    true
  );

INSERT INTO public.recipe_items (id, recipe_id, raw_material_id, quantity)
VALUES (
  'e1850000-0000-4000-8000-000000000001',
  'e1840000-0000-4000-8000-000000000001',
  'e1830000-0000-4000-8000-000000000001',
  1
);

INSERT INTO public.recipe_items (id, recipe_id, product_id, quantity)
VALUES (
  'e1850000-0000-4000-8000-000000000002',
  'e1840000-0000-4000-8000-000000000002',
  'e1820000-0000-4000-8000-000000000001',
  2
), (
  'e1850000-0000-4000-8000-000000000003',
  'e1840000-0000-4000-8000-000000000003',
  'e1820000-0000-4000-8000-000000000001',
  1
);

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claim.sub',
  'e1800000-0000-4000-8000-000000000001',
  true
);

SELECT public.create_production_order_draft(
  'e1840000-0000-4000-8000-000000000001',
  2,
  'Fixture mass lot order',
  'e1860000-0000-4000-8000-000000000001'
);

RESET ROLE;

UPDATE public.production_orders
SET production_status = 'completed',
  produced_quantity = 2,
  completed_at = now()
WHERE id = (
  SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000001'
);

INSERT INTO public.production_outputs (
  id, production_order_id, product_id, quantity_produced, unit_cost, total_cost, quality_status
)
VALUES (
  'e1870000-0000-4000-8000-000000000001',
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000001'
  ),
  'e1820000-0000-4000-8000-000000000001',
  2,
  10,
  20,
  'released'
);

INSERT INTO public.product_lots (
  id, product_id, lot_number, production_order_id,
  production_output_id, initial_quantity, quantity, status, remaining_value
)
VALUES (
  'e1880000-0000-4000-8000-000000000001',
  'e1820000-0000-4000-8000-000000000001',
  'MRC-RACE-LOT',
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000001'
  ),
  'e1870000-0000-4000-8000-000000000001',
  1.5,
  1.5,
  'available',
  15
);

SET LOCAL ROLE authenticated;

SELECT public.create_production_order_draft(
  'e1840000-0000-4000-8000-000000000002',
  50,
  'Concurrent mass reservation A',
  'e1860000-0000-4000-8000-000000000002'
);
SELECT public.create_production_order_draft(
  'e1840000-0000-4000-8000-000000000002',
  50,
  'Concurrent mass reservation B',
  'e1860000-0000-4000-8000-000000000003'
);

SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000002'
  ),
  'release', NULL,
  'e1860000-0000-4000-8000-000000000004'
);
SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000003'
  ),
  'release', NULL,
  'e1860000-0000-4000-8000-000000000005'
);

SELECT public.create_production_order_draft(
  'e1840000-0000-4000-8000-000000000003',
  0.5,
  'Prepared ingredient recipe ratio must be exact',
  'e1860000-0000-4000-8000-000000000008'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  'release', NULL, 'e1860000-0000-4000-8000-000000000009'
);
DO $test$
DECLARE
  prepared_order_id uuid;
  rejected boolean := false;
  rejection_message text;
BEGIN
  SELECT production_order_id INTO prepared_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008';
  BEGIN
    PERFORM public.start_production_order_with_measured_product_withdrawals(
      prepared_order_id,
      '[{"productId":"e1820000-0000-4000-8000-000000000001","quantity":0.6}]'::jsonb,
      'e1860000-0000-4000-8000-00000000000a'
    );
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
    rejected := rejection_message LIKE '%debe coincidir con la cantidad pendiente%';
  END;
  IF NOT rejected
    OR EXISTS (SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE production_order_id = prepared_order_id)
    OR (SELECT production_status FROM public.production_orders
      WHERE id = prepared_order_id) <> 'released'
    OR NOT EXISTS (SELECT 1 FROM public.product_lots
      WHERE id = 'e1880000-0000-4000-8000-000000000001'
        AND quantity = 1.5 AND remaining_value = 15) THEN
    RAISE EXCEPTION 'Prepared-ingredient ratio mismatch was not rejected atomically.';
  END IF;
END;
$test$;

SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  '[{"productId":"e1820000-0000-4000-8000-000000000001","quantity":0.5}]'::jsonb,
  'e1860000-0000-4000-8000-00000000000b'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  ARRAY(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008')),
  'e1860000-0000-4000-8000-00000000000d'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  ARRAY(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008')),
  'e1860000-0000-4000-8000-00000000000d'
);
SELECT public.complete_production_order_with_measured_intermediate_output(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  0.5,
  '[{"product_lot_id":"e1880000-0000-4000-8000-000000000001","surplus_quantity":0}]'::jsonb,
  'e1860000-0000-4000-8000-00000000000c'
);
SELECT public.complete_production_order_with_measured_intermediate_output(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  0.5,
  '[{"product_lot_id":"e1880000-0000-4000-8000-000000000001","surplus_quantity":0}]'::jsonb,
  'e1860000-0000-4000-8000-00000000000c'
);
DO $test$
DECLARE
  prepared_order_id uuid;
BEGIN
  SELECT production_order_id INTO prepared_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008';
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = prepared_order_id
      AND product_lot_id = 'e1880000-0000-4000-8000-000000000001'
      AND reserved_quantity = 0.5 AND consumed_quantity = 0.5
      AND surplus_quantity = 0 AND reserved_value = 5
      AND consumed_value = 5 AND surplus_value = 0
  ) OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1880000-0000-4000-8000-000000000001'
      AND quantity = 1 AND remaining_value = 10 AND status = 'available'
  ) OR (SELECT count(*) FROM public.production_outputs
    WHERE production_order_id = prepared_order_id) <> 1
    OR NOT EXISTS (SELECT 1 FROM public.production_outputs
      WHERE production_order_id = prepared_order_id
        AND mass_quantity_produced = 0.5 AND quality_status = 'pending')
    OR (SELECT production_status FROM public.production_orders
      WHERE id = prepared_order_id) <> 'completed' THEN
    RAISE EXCEPTION 'Prepared mix completion did not consume its component once, preserve source cost, or remain idempotent.';
  END IF;
END;
$test$;

RESET ROLE;

-- Cost settlement requires a positive recorded yield. The intermediate output
-- completion records its mass on production_outputs; set the order-level yield
-- here to establish a valid pending settlement for the concurrency race.
UPDATE public.production_orders
SET produced_quantity = 0.5
WHERE id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
);

-- La prueba de mezcla previa consume 0.5 kg del lote inicial de 1.5 kg.
-- La carrera empieza con 1 kg; la orden ganadora retira ese saldo completo.
-- Un lote independiente permite que dos sesiones compitan por devolver el
-- mismo sobrante medido sin interferir con la carrera de inicio FEFO.
INSERT INTO public.product_lots (
  id, product_id, lot_number, initial_quantity, quantity, remaining_value,
  expiration_date, status, inventory_location_id
) VALUES (
  'e1880000-0000-4000-8000-000000000002',
  'e1820000-0000-4000-8000-000000000001',
  'MRC-RETURN-RACE-LOT', 0.52, 0, 0, CURRENT_DATE + 14, 'depleted',
  'e18a0000-0000-4000-8000-000000000001'
);
UPDATE public.production_order_product_lot_reservations
SET product_lot_id = 'e1880000-0000-4000-8000-000000000002',
  reserved_quantity = 0.52, consumed_quantity = 0.5, surplus_quantity = 0.02,
  reserved_value = 5.2, consumed_value = 5, surplus_value = 0.2
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
);
INSERT INTO public.product_lots (
  id, product_id, lot_number, initial_quantity, quantity, remaining_value,
  expiration_date, status, inventory_location_id
) VALUES (
  'e1880000-0000-4000-8000-000000000003',
  'e1820000-0000-4000-8000-000000000001',
  'MRC-SETTLEMENT-RACE-LOT', 0.02, 0.02, 0.2,
  CURRENT_DATE + 14, 'available',
  'e18a0000-0000-4000-8000-000000000001'
);
INSERT INTO public.production_order_product_lot_reservations (
  id, production_order_id, production_order_item_id, product_lot_id,
  reserved_quantity, created_by, withdrawal_status,
  reserved_value, consumed_quantity, surplus_quantity,
  consumed_value, surplus_value
) VALUES (
  'e1900000-0000-4000-8000-000000000001',
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  (SELECT id FROM public.production_order_items
   WHERE production_order_id = (SELECT production_order_id
     FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008')
     AND product_id = 'e1820000-0000-4000-8000-000000000001'),
  'e1880000-0000-4000-8000-000000000003',
  0.02, 'e1800000-0000-4000-8000-000000000001', 'reserved',
  0.2, 0, 0.02, 0, 0.2
);
UPDATE public.product_lots
SET quantity = 0, status = 'depleted'
WHERE id = 'e1880000-0000-4000-8000-000000000003';
UPDATE public.production_order_product_lot_reservations
SET withdrawal_status = 'withdrawn',
    physical_withdrawal_idempotency_key = 'e1860000-0000-4000-8000-00000000000f',
    physically_withdrawn_at = now(),
    physically_withdrawn_by = 'e1800000-0000-4000-8000-000000000001'
WHERE id = 'e1900000-0000-4000-8000-000000000001';
COMMIT;

