DELETE FROM public.inventory_movements
WHERE reference_type = 'production_intermediate_surplus_return'
  AND reference_id IN (
    SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (
      SELECT production_order_id FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
    )
  );
DELETE FROM public.production_order_product_lot_reservations
WHERE production_order_id IN (
  SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key IN (
    'e1860000-0000-4000-8000-000000000002',
    'e1860000-0000-4000-8000-000000000003',
    'e1860000-0000-4000-8000-000000000008'
  )
);
DELETE FROM public.production_order_product_lot_withdrawal_operations
WHERE idempotency_key IN (
  'e1860000-0000-4000-8000-00000000000d',
  'e1860000-0000-4000-8000-00000000000e'
);
DELETE FROM public.product_lots
WHERE id IN (
  'e1880000-0000-4000-8000-000000000001',
  'e1880000-0000-4000-8000-000000000002',
  'e1880000-0000-4000-8000-000000000003'
);
DELETE FROM public.production_cost_settlement_operations
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
);
DELETE FROM public.production_cost_history
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
);
DELETE FROM public.production_costs
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
);
DELETE FROM public.production_mass_output_completion_operations
WHERE idempotency_key = 'e1860000-0000-4000-8000-00000000000c';
DELETE FROM public.production_outputs
WHERE id = 'e1870000-0000-4000-8000-000000000001'
  OR production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
  );
DELETE FROM public.production_order_lifecycle_operations
WHERE idempotency_key IN (
  'e1860000-0000-4000-8000-000000000001',
  'e1860000-0000-4000-8000-000000000002',
  'e1860000-0000-4000-8000-000000000003',
  'e1860000-0000-4000-8000-000000000004',
  'e1860000-0000-4000-8000-000000000005',
  'e1860000-0000-4000-8000-000000000006',
  'e1860000-0000-4000-8000-000000000007',
  'e1860000-0000-4000-8000-000000000008',
  'e1860000-0000-4000-8000-000000000009',
  'e1860000-0000-4000-8000-00000000000a',
  'e1860000-0000-4000-8000-00000000000b'
);
DELETE FROM public.production_order_items
WHERE production_order_id IN (
  SELECT id FROM public.production_orders
  WHERE recipe_id IN (
    'e1840000-0000-4000-8000-000000000001',
    'e1840000-0000-4000-8000-000000000002',
    'e1840000-0000-4000-8000-000000000003'
  )
);
DELETE FROM public.production_orders
WHERE recipe_id IN (
  'e1840000-0000-4000-8000-000000000001',
  'e1840000-0000-4000-8000-000000000002',
  'e1840000-0000-4000-8000-000000000003'
);
DELETE FROM public.recipe_items
WHERE recipe_id IN (
  'e1840000-0000-4000-8000-000000000001',
  'e1840000-0000-4000-8000-000000000002',
  'e1840000-0000-4000-8000-000000000003'
);
DELETE FROM public.recipes
WHERE id IN (
  'e1840000-0000-4000-8000-000000000001',
  'e1840000-0000-4000-8000-000000000002'
);
DELETE FROM public.raw_materials
WHERE id = 'e1830000-0000-4000-8000-000000000001';
DELETE FROM public.inventory_locations
WHERE id = 'e18a0000-0000-4000-8000-000000000001';
DELETE FROM public.products
WHERE id IN (
  'e1820000-0000-4000-8000-000000000001',
  'e1820000-0000-4000-8000-000000000002',
  'e1820000-0000-4000-8000-000000000003'
);
DELETE FROM public.product_families
WHERE id = 'e1890000-0000-4000-8000-000000000002';
DELETE FROM public.categories
WHERE id = 'e1890000-0000-4000-8000-000000000001';
DELETE FROM public.units_of_measure
WHERE id IN (
  'e1810000-0000-4000-8000-000000000001',
  'e1810000-0000-4000-8000-000000000002'
);
DELETE FROM public.user_roles
WHERE user_id = 'e1800000-0000-4000-8000-000000000001';
DELETE FROM public.profiles
WHERE id = 'e1800000-0000-4000-8000-000000000001';
DELETE FROM auth.users
WHERE id = 'e1800000-0000-4000-8000-000000000001';
