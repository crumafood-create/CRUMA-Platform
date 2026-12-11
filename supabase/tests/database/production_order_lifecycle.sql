BEGIN;

-- Actores para autorización y auditoría.
INSERT INTO auth.users (
  id,
  aud,
  role,
  email,
  created_at,
  updated_at
)
VALUES
  (
    'e1100000-0000-4000-8000-000000000001',
    'authenticated',
    'authenticated',
    'lifecycle-admin@example.test',
    now(),
    now()
  ),
  (
    'e1100000-0000-4000-8000-000000000002',
    'authenticated',
    'authenticated',
    'lifecycle-user@example.test',
    now(),
    now()
  );

INSERT INTO public.profiles (
  id,
  full_name,
  email,
  role
)
VALUES
  (
    'e1100000-0000-4000-8000-000000000001',
    'Lifecycle Admin',
    'lifecycle-admin@example.test',
    'admin'
  ),
  (
    'e1100000-0000-4000-8000-000000000002',
    'Lifecycle User',
    'lifecycle-user@example.test',
    'client'
  );

INSERT INTO public.user_roles (
  user_id,
  role
)
VALUES (
  'e1100000-0000-4000-8000-000000000001',
  'admin'
);

INSERT INTO public.units_of_measure (
  id,
  name,
  code
)
VALUES
  (
    'e1210000-0000-4000-8000-000000000001',
    'Kilogram',
    'kg'
  ),
  (
    'e1210000-0000-4000-8000-000000000002',
    'Piece',
    'lifecycle-piece'
  );

INSERT INTO public.products (
  id,
  slug,
  internal_code,
  name,
  status,
  unit_of_measure_id
)
VALUES (
  'e1200000-0000-4000-8000-000000000001',
  'lifecycle-product',
  'LFC-P1',
  'Lifecycle Product',
  'active',
  'e1210000-0000-4000-8000-000000000002'
), (
  'e1200000-0000-4000-8000-000000000002',
  'lifecycle-dough',
  'LFC-D1',
  'Lifecycle Dough',
  'active',
  'e1210000-0000-4000-8000-000000000001'
), (
  'e1200000-0000-4000-8000-000000000003',
  'lifecycle-party',
  'LFC-PARTY',
  'Lifecycle Party',
  'active',
  'e1210000-0000-4000-8000-000000000002'
), (
  'e1200000-0000-4000-8000-000000000004',
  'lifecycle-other-dough',
  'LFC-D2',
  'Lifecycle Other Dough',
  'active',
  'e1210000-0000-4000-8000-000000000001'
), (
  'e1200000-0000-4000-8000-000000000005',
  'lifecycle-other-party',
  'LFC-PARTY2',
  'Lifecycle Other Party',
  'active',
  'e1210000-0000-4000-8000-000000000002'
);

INSERT INTO public.recipes (
  id,
  product_id,
  name,
  is_active
)
VALUES (
  'e1300000-0000-4000-8000-000000000001',
  'e1200000-0000-4000-8000-000000000001',
  'Lifecycle Recipe',
  true
);

INSERT INTO public.recipes (
  id,
  product_id,
  name,
  yield_quantity,
  unit_of_measure_id,
  is_active
)
VALUES
  (
    'e1300000-0000-4000-8000-000000000002',
    'e1200000-0000-4000-8000-000000000002',
    'Lifecycle Dough Recipe',
    2,
    'e1210000-0000-4000-8000-000000000001',
    true
  ),
  (
    'e1300000-0000-4000-8000-000000000003',
    'e1200000-0000-4000-8000-000000000003',
    'Lifecycle Intermediate Product Recipe',
    100,
    'e1210000-0000-4000-8000-000000000002',
    true
  ),
  (
    'e1300000-0000-4000-8000-000000000004',
    'e1200000-0000-4000-8000-000000000001',
    'Lifecycle Scaled Recipe',
    100,
    'e1210000-0000-4000-8000-000000000002',
    true
  ),
  (
    'e1300000-0000-4000-8000-000000000005',
    'e1200000-0000-4000-8000-000000000004',
    'Lifecycle Other Dough Recipe',
    2,
    'e1210000-0000-4000-8000-000000000001',
    true
  ),
  (
    'e1300000-0000-4000-8000-000000000006',
    'e1200000-0000-4000-8000-000000000005',
    'Lifecycle Other Intermediate Recipe',
    100,
    'e1210000-0000-4000-8000-000000000002',
    true
  );

INSERT INTO public.raw_materials (
  id,
  slug,
  internal_code,
  name,
  unit_of_measure_id,
  current_stock,
  average_cost,
  last_cost,
  is_active
)
VALUES (
  'e1400000-0000-4000-8000-000000000001',
  'lifecycle-material',
  'LFC-M1',
  'Lifecycle Material',
  'e1210000-0000-4000-8000-000000000001',
  0,
  2,
  2,
  true
);

INSERT INTO public.recipe_items (
  id,
  recipe_id,
  raw_material_id,
  quantity
)
VALUES (
  'e1450000-0000-4000-8000-000000000001',
  'e1300000-0000-4000-8000-000000000001',
  'e1400000-0000-4000-8000-000000000001',
  2
);

INSERT INTO public.recipe_items (
  id,
  recipe_id,
  raw_material_id,
  quantity
)
VALUES (
  'e1450000-0000-4000-8000-000000000005',
  'e1300000-0000-4000-8000-000000000005',
  'e1400000-0000-4000-8000-000000000001',
  1.25
);

INSERT INTO public.recipe_items (
  id,
  recipe_id,
  raw_material_id,
  quantity
)
VALUES (
  'e1450000-0000-4000-8000-000000000004',
  'e1300000-0000-4000-8000-000000000004',
  'e1400000-0000-4000-8000-000000000001',
  2
);

INSERT INTO public.recipe_items (
  id,
  recipe_id,
  raw_material_id,
  quantity
)
VALUES (
  'e1450000-0000-4000-8000-000000000002',
  'e1300000-0000-4000-8000-000000000002',
  'e1400000-0000-4000-8000-000000000001',
  1.25
);

INSERT INTO public.recipe_items (
  id,
  recipe_id,
  product_id,
  quantity
)
VALUES (
  'e1450000-0000-4000-8000-000000000003',
  'e1300000-0000-4000-8000-000000000003',
  'e1200000-0000-4000-8000-000000000002',
  2
);

INSERT INTO public.recipe_items (
  id, recipe_id, product_id, quantity
)
VALUES (
  'e1450000-0000-4000-8000-000000000006',
  'e1300000-0000-4000-8000-000000000006',
  'e1200000-0000-4000-8000-000000000004',
  2
);

DO $test$
DECLARE
  constraint_name text;
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.recipe_items
    WHERE (raw_material_id IS NULL) = (product_id IS NULL)
  ) THEN
    RAISE EXCEPTION
      'an existing recipe item does not reference exactly one ingredient';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.recipes AS dough_recipe
    JOIN public.products AS dough_product
      ON dough_product.id = dough_recipe.product_id
    JOIN public.recipe_items AS ingredient
      ON ingredient.recipe_id = dough_recipe.id
    JOIN public.raw_materials AS material
      ON material.id = ingredient.raw_material_id
    WHERE dough_recipe.id = 'e1300000-0000-4000-8000-000000000002'
      AND dough_recipe.yield_quantity = 2
      AND dough_recipe.unit_of_measure_id = dough_product.unit_of_measure_id
      AND ingredient.quantity = 1.25
      AND material.current_stock = 0
  ) THEN
    RAISE EXCEPTION
      'intermediate recipe with zero-stock raw material was not persisted in kg';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.recipes AS final_recipe
    JOIN public.products AS final_product
      ON final_product.id = final_recipe.product_id
    JOIN public.recipe_items AS ingredient
      ON ingredient.recipe_id = final_recipe.id
    JOIN public.products AS intermediate_product
      ON intermediate_product.id = ingredient.product_id
    WHERE final_recipe.id = 'e1300000-0000-4000-8000-000000000003'
      AND final_recipe.yield_quantity = 100
      AND final_recipe.unit_of_measure_id = final_product.unit_of_measure_id
      AND ingredient.product_id = 'e1200000-0000-4000-8000-000000000002'
      AND intermediate_product.unit_of_measure_id =
        'e1210000-0000-4000-8000-000000000001'
      AND ingredient.quantity = 2
  ) THEN
    RAISE EXCEPTION
      'final recipe does not reference the expected intermediate product and units';
  END IF;

  BEGIN
    INSERT INTO public.recipe_items (
      recipe_id,
      quantity
    )
    VALUES (
      'e1300000-0000-4000-8000-000000000003',
      1
    );

    RAISE EXCEPTION
      'recipe item without an ingredient was accepted'
      USING ERRCODE = 'PZ004';
  EXCEPTION
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
      IF constraint_name <> 'recipe_items_exactly_one_ingredient' THEN
        RAISE;
      END IF;
    WHEN SQLSTATE 'PZ004' THEN
      RAISE;
  END;

  BEGIN
    INSERT INTO public.recipe_items (
      recipe_id,
      raw_material_id,
      product_id,
      quantity
    )
    VALUES (
      'e1300000-0000-4000-8000-000000000003',
      'e1400000-0000-4000-8000-000000000001',
      'e1200000-0000-4000-8000-000000000002',
      1
    );

    RAISE EXCEPTION
      'recipe item with both ingredient references was accepted'
      USING ERRCODE = 'PZ005';
  EXCEPTION
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS constraint_name = CONSTRAINT_NAME;
      IF constraint_name <> 'recipe_items_exactly_one_ingredient' THEN
        RAISE;
      END IF;
    WHEN SQLSTATE 'PZ005' THEN
      RAISE;
  END;

  BEGIN
    INSERT INTO public.recipe_items (
      recipe_id,
      product_id,
      quantity
    )
    VALUES (
      'e1300000-0000-4000-8000-000000000003',
      'e1200000-0000-4000-8000-000000000003',
      1
    );

    RAISE EXCEPTION
      'recipe accepted its own output product as ingredient'
      USING ERRCODE = 'PZ001';
  EXCEPTION
    WHEN check_violation THEN
      IF SQLERRM <>
        'A recipe cannot use its own output product as an ingredient.'
      THEN
        RAISE EXCEPTION 'unexpected self-ingredient rejection: %', SQLERRM;
      END IF;
    WHEN SQLSTATE 'PZ001' THEN
      RAISE;
  END;

  BEGIN
    INSERT INTO public.recipe_items (
      recipe_id,
      product_id,
      quantity
    )
    VALUES (
      'e1300000-0000-4000-8000-000000000003',
      'e1200000-0000-4000-8000-000000000001',
      1
    );

    RAISE EXCEPTION
      'recipe accepted more than one intermediate product'
      USING ERRCODE = 'PZ002';
  EXCEPTION
    WHEN check_violation THEN
      IF SQLERRM <> 'Cada receta puede usar una sola variedad de masa.' THEN
        RAISE EXCEPTION 'unexpected second-mass rejection: %', SQLERRM;
      END IF;
    WHEN SQLSTATE 'PZ002' THEN RAISE;
  END;

  BEGIN
    INSERT INTO public.recipe_items (
      recipe_id,
      product_id,
      quantity
    )
    VALUES (
      'e1300000-0000-4000-8000-000000000003',
      'e1200000-0000-4000-8000-000000000002',
      1
    );

    RAISE EXCEPTION
      'recipe accepted the same intermediate product twice'
      USING ERRCODE = 'PZ003';
  EXCEPTION
    WHEN unique_violation THEN NULL;
    WHEN SQLSTATE 'PZ003' THEN RAISE;
  END;
END;
$test$;

-- Un usuario normal no puede crear órdenes.
SET LOCAL ROLE authenticated;

SELECT set_config(
  'request.jwt.claim.sub',
  'e1100000-0000-4000-8000-000000000002',
  true
);

DO $test$
BEGIN
  BEGIN
    PERFORM public.create_production_order_draft(
      'e1300000-0000-4000-8000-000000000001',
      10,
      'Intento no autorizado',
      'e1500000-0000-4000-8000-000000000009'
    );

    RAISE EXCEPTION
      'normal user created a production order';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;
END;
$test$;

-- Tampoco puede escribir directamente.
DO $test$
BEGIN
  BEGIN
    INSERT INTO public.production_orders (
      production_number,
      recipe_id,
      production_status,
      planned_quantity,
      produced_quantity
    )
    VALUES (
      'LFC-DIRECT',
      'e1300000-0000-4000-8000-000000000001',
      'draft',
      10,
      0
    );

    RAISE EXCEPTION
      'normal user inserted a production order directly';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;
END;
$test$;

-- La RPC fragmentada anterior ya no es ejecutable.
DO $test$
BEGIN
  BEGIN
    PERFORM public.create_production_order_items(
      'e1600000-0000-4000-8000-000000000001'
    );

    RAISE EXCEPTION
      'legacy production item RPC remained executable';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;
END;
$test$;

RESET ROLE;
SET LOCAL ROLE authenticated;

SELECT set_config(
  'request.jwt.claim.sub',
  'e1100000-0000-4000-8000-000000000001',
  true
);

-- An intermediate-product order can be planned but cannot start without a lot withdrawal.
DO $test$
DECLARE
  order_count_before bigint;
  intermediate_order_id uuid;
BEGIN
  SELECT count(*)
  INTO order_count_before
  FROM public.production_orders
  WHERE recipe_id = 'e1300000-0000-4000-8000-000000000003';

  PERFORM public.create_production_order_draft(
    'e1300000-0000-4000-8000-000000000003',
    50,
    'Plan de masa sin apartado anticipado',
    'e1500000-0000-4000-8000-000000000010'
  );

  SELECT production_order_id INTO intermediate_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000010';

  PERFORM public.transition_production_order_lifecycle(
    intermediate_order_id,
    'release',
    NULL,
    'e1500000-0000-4000-8000-000000000020'
  );

  BEGIN
    PERFORM public.transition_production_order_lifecycle(
      intermediate_order_id,
      'start',
      NULL,
      'e1500000-0000-4000-8000-000000000021'
    );

    RAISE EXCEPTION 'mass order started without a lot reservation'
      USING ERRCODE = 'PZ003';
  EXCEPTION
    WHEN check_violation THEN
      IF SQLERRM <>
        'La orden debe apartar masa de un lote liberado antes de iniciar.'
      THEN
        RAISE EXCEPTION 'unexpected mass start rejection: %', SQLERRM;
      END IF;
    WHEN SQLSTATE 'PZ003' THEN
      RAISE;
  END;

  IF (
    SELECT count(*)
    FROM public.production_orders
    WHERE recipe_id = 'e1300000-0000-4000-8000-000000000003'
  ) <> order_count_before + 1 OR EXISTS (
    SELECT 1
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000021'
  ) THEN
    RAISE EXCEPTION
      'mass order planning or rejected start left inconsistent writes';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_orders
    WHERE id = intermediate_order_id
      AND production_status = 'released'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = intermediate_order_id
      AND product_id = 'e1200000-0000-4000-8000-000000000002'
      AND raw_material_id IS NULL
      AND planned_quantity = 1
  ) THEN
    RAISE EXCEPTION
      'intermediate mass order plan was not preserved while awaiting lot withdrawal';
  END IF;
END;
$test$;

-- La creación completa es idempotente.
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000001',
  10,
  'Lote inicial',
  'e1500000-0000-4000-8000-000000000001'
);

SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000001',
  10,
  'Lote inicial',
  'e1500000-0000-4000-8000-000000000001'
);

-- Editing the recipe changes future plans, not quantities already captured by an order.
UPDATE public.recipe_items
SET quantity = 3
WHERE id = 'e1450000-0000-4000-8000-000000000001';

DO $test$
DECLARE
  existing_order_id uuid;
BEGIN
  SELECT production_order_id INTO existing_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000001';

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = existing_order_id
      AND raw_material_id = 'e1400000-0000-4000-8000-000000000001'
      AND planned_quantity = 20
  ) THEN
    RAISE EXCEPTION
      'recipe edit changed or lost existing order plan: order %, snapshot %',
      existing_order_id,
      (
        SELECT coalesce(
          jsonb_agg(
            jsonb_build_object(
              'raw_material_id', raw_material_id,
              'planned_quantity', planned_quantity
            )
          ),
          '[]'::jsonb
        )
        FROM public.production_order_items
        WHERE production_order_id = existing_order_id
      );
  END IF;

  IF (
    SELECT count(*) FROM public.production_order_items
    WHERE production_order_id = existing_order_id
  ) <> 1 THEN
    RAISE EXCEPTION 'admin cannot read exactly one captured raw-material requirement';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', 'e1100000-0000-4000-8000-000000000002', true);
  IF EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = existing_order_id
  ) THEN
    RAISE EXCEPTION 'non-admin can read production order item snapshots';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', 'e1100000-0000-4000-8000-000000000001', true);
END;
$test$;

SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000001',
  4,
  'Nueva fórmula',
  'e1500000-0000-4000-8000-000000000011'
);

DO $test$
DECLARE
  new_order_id uuid;
BEGIN
  SELECT production_order_id INTO new_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000011';

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = new_order_id
      AND raw_material_id = 'e1400000-0000-4000-8000-000000000001'
      AND planned_quantity = 12
  ) THEN
    RAISE EXCEPTION 'new production order did not capture the updated recipe quantity';
  END IF;
END;
$test$;

-- Una llave no admite datos distintos.
DO $test$
BEGIN
  BEGIN
    PERFORM public.create_production_order_draft(
      'e1300000-0000-4000-8000-000000000001',
      11,
      'Lote inicial',
      'e1500000-0000-4000-8000-000000000001'
    );

    RAISE EXCEPTION
      'idempotency key accepted different creation data';
  EXCEPTION
    WHEN unique_violation THEN
      IF SQLERRM <>
        'Idempotency key was reused with different data.'
      THEN
        RAISE EXCEPTION
          'unexpected idempotency error: %',
          SQLERRM;
      END IF;
  END;
END;
$test$;

-- draft -> released.
SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000001'
  ),
  'release',
  NULL,
  'e1500000-0000-4000-8000-000000000002'
);

SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000001'
  ),
  'release',
  NULL,
  'e1500000-0000-4000-8000-000000000002'
);

-- released -> in_progress.
SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000001'
  ),
  'start',
  'Inicio confirmado',
  'e1500000-0000-4000-8000-000000000003'
);

-- No puede cancelarse una orden iniciada.
DO $test$
BEGIN
  BEGIN
    PERFORM public.transition_production_order_lifecycle(
      (
        SELECT production_order_id
        FROM public.production_order_lifecycle_operations
        WHERE idempotency_key =
          'e1500000-0000-4000-8000-000000000001'
      ),
      'cancel',
      'Cancelación tardía',
      'e1500000-0000-4000-8000-000000000008'
    );

    RAISE EXCEPTION
      'in-progress order was cancelled';
  EXCEPTION
    WHEN check_violation THEN
      IF SQLERRM <>
        'Production order transition is invalid.'
      THEN
        RAISE EXCEPTION
          'unexpected transition error: %',
          SQLERRM;
      END IF;
  END;
END;
$test$;

-- Una segunda orden se cancela desde draft.
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000001',
  5,
  'Orden cancelable',
  'e1500000-0000-4000-8000-000000000004'
);

SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000004'
  ),
  'cancel',
  'Cambio de programa',
  'e1500000-0000-4000-8000-000000000005'
);

SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000004'
  ),
  'cancel',
  'Cambio de programa',
  'e1500000-0000-4000-8000-000000000005'
);

RESET ROLE;

DO $test$
DECLARE
  active_order_id uuid;
  cancelled_order_id uuid;
BEGIN
  SELECT production_order_id
  INTO active_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000001';

  SELECT production_order_id
  INTO cancelled_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000004';

  IF active_order_id IS NULL
    OR cancelled_order_id IS NULL
  THEN
    RAISE EXCEPTION
      'production orders were not created';
  END IF;

  IF (
    SELECT count(*)
    FROM public.production_orders
    WHERE id IN (
      active_order_id,
      cancelled_order_id
    )
  ) <> 2 THEN
    RAISE EXCEPTION
      'production order creation was not idempotent';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_orders
    WHERE id = active_order_id
      AND production_status = 'in_progress'
      AND planned_quantity = 10
      AND produced_quantity = 0
      AND started_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION
      'production order did not reach in_progress';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_orders
    WHERE id = cancelled_order_id
      AND production_status = 'cancelled'
      AND planned_quantity = 5
  ) THEN
    RAISE EXCEPTION
      'production order was not cancelled';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id =
      active_order_id
      AND raw_material_id =
        'e1400000-0000-4000-8000-000000000001'
      AND planned_quantity = 20
      AND consumed_quantity = 0
      AND status = 'pending'
  ) THEN
    RAISE EXCEPTION
      'active order material plan is inconsistent';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id =
      cancelled_order_id
      AND planned_quantity = 15
      AND consumed_quantity = 0
      AND status = 'pending'
  ) THEN
    RAISE EXCEPTION
      'cancelled order material plan is inconsistent';
  END IF;

  IF (
    SELECT count(*)
    FROM public.production_order_lifecycle_operations
    WHERE production_order_id =
      active_order_id
  ) <> 3 THEN
    RAISE EXCEPTION
      'active order lifecycle audit is inconsistent';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_lifecycle_operations
    WHERE production_order_id =
      cancelled_order_id
      AND operation = 'cancel'
      AND previous_status = 'draft'
      AND new_status = 'cancelled'
      AND reason = 'Cambio de programa'
      AND performed_by =
        'e1100000-0000-4000-8000-000000000001'
  ) THEN
    RAISE EXCEPTION
      'cancellation audit is inconsistent';
  END IF;
END;
$test$;

-- Planned ingredient quantities scale by the recipe's expected yield.
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000004',
  50,
  'Escalado de rendimiento',
  'e1500000-0000-4000-8000-000000000013'
);

DO $test$
DECLARE
  scaled_order_id uuid;
BEGIN
  SELECT production_order_id
  INTO scaled_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000013';

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id = scaled_order_id
      AND raw_material_id =
        'e1400000-0000-4000-8000-000000000001'
      AND planned_quantity = 1
  ) THEN
    RAISE EXCEPTION
      '50 of 100 expected pieces must plan half of the 2 kg recipe ingredient';
  END IF;
END;
$test$;

-- Starting an intermediate-product order reserves weighed quantities from
-- one or more quality-released lots of the recipe's exact dough variety.
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000002',
  2,
  'Masa disponible para apartado',
  'e1500000-0000-4000-8000-000000000014'
);

UPDATE public.production_orders
SET production_status = 'completed',
  produced_quantity = 2,
  completed_at = now()
WHERE id = (
  SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000014'
);

-- The legacy dough-lot reservation fixture has a known zero value so this
-- lifecycle case remains independent from the costed filling lots below.
INSERT INTO public.production_outputs (
  id,
  production_order_id,
  product_id,
  quantity_produced,
  unit_cost,
  total_cost,
  quality_status
)
SELECT
  'e1600000-0000-4000-8000-000000000001',
  operation.production_order_id,
  'e1200000-0000-4000-8000-000000000002',
  2,
  0,
  0,
  'released'
FROM public.production_order_lifecycle_operations AS operation
WHERE operation.idempotency_key =
  'e1500000-0000-4000-8000-000000000014';

INSERT INTO public.production_outputs (
  id,
  production_order_id,
  product_id,
  quantity_produced,
  unit_cost,
  total_cost,
  quality_status
)
SELECT
  'e1600000-0000-4000-8000-000000000002',
  operation.production_order_id,
  'e1200000-0000-4000-8000-000000000002',
  2,
  0,
  0,
  'released'
FROM public.production_order_lifecycle_operations AS operation
WHERE operation.idempotency_key =
  'e1500000-0000-4000-8000-000000000014';

INSERT INTO public.product_lots (
  id,
  product_id,
  lot_number,
  production_output_id,
  initial_quantity,
  quantity,
  status,
  expiration_date
)
VALUES
  (
    'e1610000-0000-4000-8000-000000000001',
    'e1200000-0000-4000-8000-000000000002',
    'LFC-MASS-A',
    'e1600000-0000-4000-8000-000000000001',
    1.1,
    1.1,
    'available',
    CURRENT_DATE + 5
  ),
  (
    'e1610000-0000-4000-8000-000000000002',
    'e1200000-0000-4000-8000-000000000002',
    'LFC-MASS-B',
    'e1600000-0000-4000-8000-000000000002',
    0.5,
    0.5,
    'available',
    CURRENT_DATE + 5
  );

SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000003',
  50,
  'Retiro de masa de dos lotes',
  'e1500000-0000-4000-8000-000000000015'
);

SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000003',
  50,
  'Orden concurrente para el mismo lote',
  'e1500000-0000-4000-8000-000000000016'
);

DO $test$
DECLARE
  first_order_id uuid;
  second_order_id uuid;
BEGIN
  SELECT production_order_id INTO first_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000015';

  SELECT production_order_id INTO second_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000016';

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id = first_order_id
      AND product_id = 'e1200000-0000-4000-8000-000000000002'
      AND raw_material_id IS NULL
      AND planned_quantity = 1
  ) THEN
    RAISE EXCEPTION
      'scaled production plan did not capture the specific intermediate mass variety';
  END IF;

  IF first_order_id IS NULL OR second_order_id IS NULL THEN
    RAISE EXCEPTION 'orders using an intermediate product were not created';
  END IF;
END;
$test$;

SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000015'
  ),
  'release',
  NULL,
  'e1500000-0000-4000-8000-000000000017'
);

SELECT public.transition_production_order_lifecycle(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000016'
  ),
  'release',
  NULL,
  'e1500000-0000-4000-8000-000000000018'
);

SELECT public.start_production_order_with_mass_lot_reservations(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000015'
  ),
  '[]'::jsonb,
  'e1500000-0000-4000-8000-000000000019'
);

-- Replaying the same automatic allocation is idempotent without another deduction.
SELECT public.start_production_order_with_mass_lot_reservations(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000015'
  ),
  '[]'::jsonb,
  'e1500000-0000-4000-8000-000000000019'
);

DO $test$
DECLARE
  first_order_id uuid;
BEGIN
  SELECT production_order_id INTO first_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000015';

  BEGIN
    PERFORM public.start_production_order_with_mass_lot_reservations(
      first_order_id,
      '[{"product_lot_id":"e1610000-0000-4000-8000-000000000001","quantity":0.5}]'::jsonb,
      'e1500000-0000-4000-8000-000000000099'
    );

    RAISE EXCEPTION
      'mass start accepted caller-supplied lot allocations'
      USING ERRCODE = 'PZ006';
  EXCEPTION
    WHEN invalid_parameter_value THEN NULL;
    WHEN SQLSTATE 'PZ006' THEN RAISE;
  END;
END;
$test$;

DO $test$
DECLARE
  first_order_id uuid;
BEGIN
  SELECT production_order_id INTO first_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000015';

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
      AND product_lot_id = 'e1610000-0000-4000-8000-000000000001'
      AND reserved_quantity = 0.5
  ) OR NOT EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
      AND product_lot_id = 'e1610000-0000-4000-8000-000000000002'
      AND reserved_quantity = 0.5
  ) THEN
    RAISE EXCEPTION
      'automatic FEFO withdrawal did not split the requirement across both mass lots';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1610000-0000-4000-8000-000000000001'
      AND quantity = 0.6 AND status = 'available'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1610000-0000-4000-8000-000000000002'
      AND quantity = 0 AND status = 'depleted'
  ) THEN
    RAISE EXCEPTION
      'mass availability does not reflect the atomic withdrawal';
  END IF;

  IF (
    SELECT count(*)
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
  ) <> 2 THEN
    RAISE EXCEPTION 'Retrying automatic allocation duplicated lot reservations.';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_orders
    WHERE id = first_order_id
      AND production_status = 'in_progress'
  ) THEN
    RAISE EXCEPTION
      'the order did not start with its mass lots reserved';
  END IF;
END;
$test$;

DO $test$
DECLARE
  first_order_id uuid;
  close_rejected boolean := false;
  rejection_message text;
BEGIN
  SELECT production_order_id INTO first_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000015';

  BEGIN
    PERFORM public.complete_production_order_with_mass_lot_yield(
      first_order_id,
      48,
      0,
      'Ajuste de rendimiento de prueba',
      '[
        {"product_lot_id":"e1610000-0000-4000-8000-000000000001","surplus_quantity":0.8001},
        {"product_lot_id":"e1610000-0000-4000-8000-000000000002","surplus_quantity":0.05}
      ]'::jsonb,
      'e1500000-0000-4000-8000-000000000020'
    );

    RAISE EXCEPTION
      'mass completion accepted a surplus greater than the withdrawn weight'
      USING ERRCODE = 'PZ020';
  EXCEPTION
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
      close_rejected := rejection_message =
        'The weighed surplus cannot exceed the mass withdrawn from its lot.';
    WHEN SQLSTATE 'PZ020' THEN close_rejected := false;
  END;

  IF NOT close_rejected THEN
    RAISE EXCEPTION
      'mass completion did not reject an excessive per-lot surplus; received check violation: %',
      coalesce(rejection_message, '<none>');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_orders
    WHERE id = first_order_id
      AND production_status = 'in_progress'
      AND produced_quantity = 0
  ) THEN
    RAISE EXCEPTION 'rejected mass completion changed order status or yield';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.production_outputs
    WHERE production_order_id = first_order_id
  ) THEN
    RAISE EXCEPTION 'rejected mass completion created an output';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
      AND (consumed_quantity IS NOT NULL OR surplus_quantity IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'rejected mass completion closed a reservation';
  END IF;
END;
$test$;

SELECT public.complete_production_order_with_mass_lot_yield(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000015'
  ),
  48,
  0,
  'Ajuste de rendimiento de prueba',
  '[
    {"product_lot_id":"e1610000-0000-4000-8000-000000000001","surplus_quantity":0.05},
    {"product_lot_id":"e1610000-0000-4000-8000-000000000002","surplus_quantity":0.05}
  ]'::jsonb,
  'e1500000-0000-4000-8000-000000000020'
);

-- Repeating an identical completion must return the same output.
SELECT public.complete_production_order_with_mass_lot_yield(
  (
    SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key =
      'e1500000-0000-4000-8000-000000000015'
  ),
  48,
  0,
  'Ajuste de rendimiento de prueba',
  '[
    {"product_lot_id":"e1610000-0000-4000-8000-000000000001","surplus_quantity":0.05},
    {"product_lot_id":"e1610000-0000-4000-8000-000000000002","surplus_quantity":0.05}
  ]'::jsonb,
  'e1500000-0000-4000-8000-000000000020'
);

DO $test$
DECLARE
  first_order_id uuid;
BEGIN
  SELECT production_order_id INTO first_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key =
    'e1500000-0000-4000-8000-000000000015';

  IF NOT EXISTS (
    SELECT 1 FROM public.production_orders
    WHERE id = first_order_id
      AND production_status = 'completed'
      AND produced_quantity = 48
  ) THEN
    RAISE EXCEPTION 'mass order did not close with 48 produced pieces';
  END IF;

  IF (
    SELECT count(*) FROM public.production_outputs
    WHERE production_order_id = first_order_id
      AND quantity_produced = 48
      AND quality_status = 'pending'
  ) <> 1 OR (
    SELECT count(*) FROM public.production_output_completion_operations
    WHERE production_order_id = first_order_id
      AND produced_quantity = 48
      AND waste_quantity = 0
      AND variance_reason = 'Ajuste de rendimiento de prueba'
  ) <> 1 THEN
    RAISE EXCEPTION
      'completion must create exactly one 48-piece output awaiting quality';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
      AND product_lot_id = 'e1610000-0000-4000-8000-000000000001'
      AND reserved_quantity = 0.5
      AND consumed_quantity = 0.45
      AND surplus_quantity = 0.05
  ) OR NOT EXISTS (
    SELECT 1
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
      AND product_lot_id = 'e1610000-0000-4000-8000-000000000002'
      AND reserved_quantity = 0.5
      AND consumed_quantity = 0.45
      AND surplus_quantity = 0.05
  ) THEN
    RAISE EXCEPTION
      'mass consumed and surplus weights were not reconciled per lot';
  END IF;

  IF (
    SELECT sum(surplus_quantity)
    FROM public.production_order_product_lot_reservations
    WHERE production_order_id = first_order_id
  ) <> 0.1 OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1610000-0000-4000-8000-000000000001'
      AND quantity = 0.6 AND status = 'available'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1610000-0000-4000-8000-000000000002'
      AND quantity = 0 AND status = 'depleted'
  ) THEN
    RAISE EXCEPTION
      'pending surplus must not be returned to the available physical lot balance';
  END IF;
END;
$test$;

-- Fixture independiente para verificar el destino de merma.
RESET ROLE;
INSERT INTO public.production_orders (
  id, production_number, recipe_id, production_status,
  planned_quantity, produced_quantity, completed_at
) VALUES (
  'e1800000-0000-4000-8000-000000000003',
  'LFC-WASTE-003',
  'e1300000-0000-4000-8000-000000000003',
  'completed', 1, 1, now()
);
INSERT INTO public.production_order_items (
  id, production_order_id, product_id, planned_quantity,
  consumed_quantity, status
) VALUES (
  'e1900000-0000-4000-8000-000000000003',
  'e1800000-0000-4000-8000-000000000003',
  'e1200000-0000-4000-8000-000000000002',
  0.1, 0.1, 'completed'
);
INSERT INTO public.production_order_product_lot_reservations (
  id, production_order_id, production_order_item_id,
  product_lot_id, reserved_quantity, consumed_quantity,
  surplus_quantity, created_by
) VALUES (
  'e1910000-0000-4000-8000-000000000003',
  'e1800000-0000-4000-8000-000000000003',
  'e1900000-0000-4000-8000-000000000003',
  'e1610000-0000-4000-8000-000000000001',
  0.1, 0, 0.1, 'e1100000-0000-4000-8000-000000000001'
);
SET LOCAL ROLE authenticated;

-- Cada sobrante recibe un único destino: merma o la siguiente orden de la misma variedad.
DO $test$
DECLARE
  party_order_id uuid;
  dough_order_id uuid;
  first_reservation_id uuid;
  second_reservation_id uuid;
  output_id uuid;
BEGIN
  SELECT production_order_id INTO party_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000015';

  SELECT id INTO first_reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = party_order_id
    AND product_lot_id = 'e1610000-0000-4000-8000-000000000001';
  SELECT id INTO second_reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = party_order_id
    AND product_lot_id = 'e1610000-0000-4000-8000-000000000002';

  PERFORM public.create_production_order_draft(
    'e1300000-0000-4000-8000-000000000005',
    2,
    'Otra variedad de masa',
    'e1500000-0000-4000-8000-000000000024'
  );
  SELECT production_order_id INTO output_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000024';
  PERFORM public.transition_production_order_lifecycle(
    output_id, 'release', NULL,
    'e1500000-0000-4000-8000-000000000025'
  );
  BEGIN
    PERFORM public.start_production_order_with_mass_surplus_reuse(
      output_id, ARRAY[second_reservation_id],
      'e1500000-0000-4000-8000-000000000026'
    );
    RAISE EXCEPTION 'a surplus was reused in another mass variety'
      USING ERRCODE = 'PZ031';
  EXCEPTION
    WHEN check_violation THEN NULL;
    WHEN SQLSTATE 'PZ031' THEN RAISE;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = second_reservation_id
      AND surplus_disposition IS NULL
  ) THEN
    RAISE EXCEPTION 'rejected cross-variety reuse changed the source surplus';
  END IF;

  PERFORM public.dispose_production_mass_surplus_as_waste(
    'e1910000-0000-4000-8000-000000000003',
    'Recorte no reutilizable'
  );

  PERFORM public.create_production_order_draft(
    'e1300000-0000-4000-8000-000000000002',
    2,
    'Reutilizar sobrante en masa estándar',
    'e1500000-0000-4000-8000-000000000021'
  );
  SELECT production_order_id INTO dough_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000021';
  PERFORM public.transition_production_order_lifecycle(
    dough_order_id, 'release', NULL,
    'e1500000-0000-4000-8000-000000000022'
  );
  PERFORM public.start_production_order_with_mass_surplus_reuse(
    dough_order_id,
    ARRAY[first_reservation_id, second_reservation_id],
    'e1500000-0000-4000-8000-000000000023'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = 'e1910000-0000-4000-8000-000000000003'
      AND surplus_disposition = 'waste'
      AND surplus_disposition_reason = 'Recorte no reutilizable'
      AND surplus_destination_production_order_id IS NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = first_reservation_id
      AND surplus_disposition = 'reuse'
      AND surplus_destination_production_order_id = dough_order_id
      AND surplus_quantity = 0.05
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = second_reservation_id
      AND surplus_disposition = 'reuse'
      AND surplus_destination_production_order_id = dough_order_id
      AND surplus_quantity = 0.05
  ) THEN
    RAISE EXCEPTION 'surplus destination was not recorded with its source';
  END IF;

  BEGIN
    PERFORM public.dispose_production_mass_surplus_as_waste(
      second_reservation_id, 'Segundo destino no permitido'
    );
    RAISE EXCEPTION 'a reused surplus accepted a second destination'
      USING ERRCODE = 'PZ030';
  EXCEPTION
    WHEN check_violation THEN NULL;
    WHEN SQLSTATE 'PZ030' THEN RAISE;
  END;

  -- Fixture: ingredientes del siguiente lote ya fueron consumidos.
  PERFORM set_config('test.mass_dough_order_id', dough_order_id::text, true);
END;
$test$;

RESET ROLE;
  UPDATE public.production_order_items
  SET consumed_quantity = planned_quantity,
      status = 'completed'
  WHERE production_order_id = current_setting('test.mass_dough_order_id')::uuid;
SET LOCAL ROLE authenticated;

DO $test$
DECLARE
  dough_order_id uuid;
  output_id uuid;
BEGIN
  dough_order_id := current_setting('test.mass_dough_order_id')::uuid;
  output_id := public.complete_production_order_with_mass_output(
    dough_order_id, 2.15,
    'e1500000-0000-4000-8000-000000000027'
  );
  IF public.complete_production_order_with_mass_output(
      dough_order_id, 2.15,
      'e1500000-0000-4000-8000-000000000027'
    ) IS DISTINCT FROM output_id THEN
    RAISE EXCEPTION 'mass output completion was not idempotent';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_outputs
    WHERE id = output_id
      AND production_order_id = dough_order_id
      AND mass_quantity_produced = 2.15
      AND quantity_produced = 1
      AND quality_status = 'pending'
  ) OR (
    SELECT count(*) FROM public.production_order_product_lot_reservations
    WHERE surplus_destination_production_order_id = dough_order_id
      AND surplus_destination_output_id = output_id
      AND surplus_disposition = 'reuse'
  ) <> 2 THEN
    RAISE EXCEPTION
      'new mass batch did not record measured weight and source linkage before Quality';
  END IF;

  IF (
    SELECT count(*) FROM public.production_outputs
    WHERE production_order_id = dough_order_id
  ) <> 1 THEN
    RAISE EXCEPTION 'retry duplicated the new mass output';
  END IF;
END;
$test$;

-- Emula la escritura atómica de Calidad después de una inspección aprobada.
RESET ROLE;
UPDATE public.production_outputs
SET quality_status = 'released'
WHERE id = (
  SELECT production_output_id
  FROM public.production_mass_output_completion_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000027'
);
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_order_id, production_output_id,
  initial_quantity, quantity, status
)
SELECT
  'e1610000-0000-4000-8000-000000000003',
  output.product_id,
  'LFC-MASS-REUSED',
  output.production_order_id,
  output.id,
  output.quantity_produced,
  output.quantity_produced,
  'available'
FROM public.production_outputs AS output
JOIN public.production_mass_output_completion_operations AS completion
  ON completion.production_output_id = output.id
WHERE completion.idempotency_key = 'e1500000-0000-4000-8000-000000000027';
INSERT INTO public.inventory_movements (
  item_type, item_id, product_id, movement_type, quantity,
  reference_type, reference_id, created_by, notes
)
SELECT
  'product', lot.product_id, lot.product_id, 'entry', 1,
  'production_lot', lot.id, 'e1100000-0000-4000-8000-000000000001',
  'Mass output quality release fixture'
FROM public.product_lots AS lot
WHERE lot.id = 'e1610000-0000-4000-8000-000000000003';
SET LOCAL ROLE authenticated;

DO $test$
BEGIN
  IF (
    SELECT count(*) FROM public.production_order_product_lot_reservations
    WHERE surplus_destination_product_lot_id = 'e1610000-0000-4000-8000-000000000003'
      AND surplus_disposition = 'reuse'
  ) <> 2 OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1610000-0000-4000-8000-000000000003'
      AND initial_quantity = 2.15
      AND quantity = 2.15
      AND status = 'available'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.inventory_movements
    WHERE reference_id = 'e1610000-0000-4000-8000-000000000003'
      AND quantity = 2.15
  ) THEN
    RAISE EXCEPTION
      'Quality release did not preserve the measured mass or source lot traceability';
  END IF;
END;
$test$;

-- A 50-mini recipe uses 500 g net filling (5 g ham + 5 g cheese per piece).
-- The prepared filling is a distinct kg product; its lots retain a $20/kg
-- output valuation. Withdraw 520 g and allocate the measured 20 g waste once.
RESET ROLE;
INSERT INTO public.products (
  id, slug, internal_code, name, status, unit_of_measure_id
) VALUES (
  'e1200000-0000-4000-8000-000000000006',
  'lifecycle-mini-ham-cheese', 'LFC-MINI-HC',
  'Lifecycle Mini Ham Cheese', 'active',
  'e1210000-0000-4000-8000-000000000002'
), (
  'e1200000-0000-4000-8000-000000000008',
  'lifecycle-traditional-ham-cheese', 'LFC-TRAD-HC',
  'Lifecycle Traditional Ham Cheese', 'active',
  'e1210000-0000-4000-8000-000000000002'
);
INSERT INTO public.recipes (
  id, product_id, name, yield_quantity, unit_of_measure_id, is_active
) VALUES
  ('e1300000-0000-4000-8000-000000000007',
   'e1200000-0000-4000-8000-000000000006',
   'Lifecycle Mini Ham Cheese Recipe', 50,
   'e1210000-0000-4000-8000-000000000002', true),
  ('e1300000-0000-4000-8000-000000000008',
   'e1200000-0000-4000-8000-000000000008',
   'Lifecycle Traditional Ham Cheese Recipe', 50,
   'e1210000-0000-4000-8000-000000000002', true);
INSERT INTO public.products (
  id, slug, internal_code, name, status, category_id, family_id,
  unit_of_measure_id
)
SELECT
  'e1200000-0000-4000-8000-000000000007',
  'lifecycle-ham-cheese-filling', 'RELL-50-50-JAM-QUESO',
  'Lifecycle Ham Cheese Filling', 'active',
  family.category_id, family.id,
  'e1210000-0000-4000-8000-000000000001'
FROM public.product_families AS family
WHERE family.slug = 'ingredientes-preparados'
  AND family.category_id IS NOT NULL
  AND family.is_active IS TRUE
  AND family.deleted_at IS NULL;
INSERT INTO public.raw_materials (
  id, slug, internal_code, name, unit_of_measure_id,
  current_stock, average_cost, last_cost, is_active
) VALUES
  (
    'e1420000-0000-4000-8000-000000000001',
    'lifecycle-grated-ham', 'LFC-HAM-GRATED', 'Lifecycle Grated Ham',
    'e1210000-0000-4000-8000-000000000001', 1, 20, 20, true
  ),
  (
    'e1420000-0000-4000-8000-000000000002',
    'lifecycle-grated-cheese', 'LFC-CHEESE-GRATED', 'Lifecycle Grated Cheese',
    'e1210000-0000-4000-8000-000000000001', 1, 20, 20, true
  );
INSERT INTO public.recipes (
  id, product_id, name, yield_quantity, unit_of_measure_id, is_active
) VALUES (
  'e1300000-0000-4000-8000-000000000009',
  'e1200000-0000-4000-8000-000000000007',
  'Lifecycle Ham Cheese Filling Recipe', 1,
  'e1210000-0000-4000-8000-000000000001', true
);
INSERT INTO public.recipe_items (
  id, recipe_id, raw_material_id, product_id, quantity
) VALUES
  ('e1450000-0000-4000-8000-000000000011',
   'e1300000-0000-4000-8000-000000000009',
   'e1420000-0000-4000-8000-000000000001', NULL, 0.5),
  ('e1450000-0000-4000-8000-000000000012',
   'e1300000-0000-4000-8000-000000000009',
   'e1420000-0000-4000-8000-000000000002', NULL, 0.5);
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000009', 0.1,
  'Preparacion de relleno lote A',
  'e1500000-0000-4000-8000-000000000028'
);
RESET ROLE;
UPDATE public.production_orders
SET production_status = 'in_progress'
WHERE id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000028'
);
UPDATE public.production_order_items
SET consumed_quantity = planned_quantity, status = 'completed'
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000028'
);
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  order_id uuid;
  output_id uuid;
BEGIN
  SELECT production_order_id INTO order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000028';
  IF NOT EXISTS (
    SELECT 1 FROM public.production_orders
    WHERE id = order_id AND planned_quantity = 0.1
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_id AND planned_quantity = 0.05
  ) THEN
    RAISE EXCEPTION 'A prepared-ingredient family must allow a fractional kg order before downstream recipes exist.';
  END IF;

  output_id := public.complete_production_order_with_mass_output(
    order_id, 0.1, 'e1500000-0000-4000-8000-000000000040'
  );
  IF public.complete_production_order_with_mass_output(
      order_id, 0.1, 'e1500000-0000-4000-8000-000000000040'
    ) IS DISTINCT FROM output_id THEN
    RAISE EXCEPTION 'Prepared-ingredient mass output completion was not idempotent.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_outputs
    WHERE id = output_id AND product_id = 'e1200000-0000-4000-8000-000000000007'
      AND quantity_produced = 1 AND mass_quantity_produced = 0.1
      AND quality_status = 'pending'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_orders
    WHERE id = order_id AND production_status = 'completed'
  ) OR (
    SELECT count(*) FROM public.production_outputs
    WHERE production_order_id = order_id
  ) <> 1 THEN
    RAISE EXCEPTION 'Prepared-ingredient completion did not create one pending kg output.';
  END IF;
END;
$test$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000009', 0.1,
  'Reject unequal measured filling components',
  'e1500000-0000-4000-8000-000000000073'
);
RESET ROLE;
UPDATE public.production_orders
SET production_status = 'in_progress'
WHERE id = (SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000073');
WITH ranked_items AS (
  SELECT id, row_number() OVER (ORDER BY raw_material_id) AS component_number
  FROM public.production_order_items
  WHERE production_order_id = (SELECT production_order_id
    FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000073')
)
UPDATE public.production_order_items AS item
SET consumed_quantity = CASE WHEN ranked.component_number = 1 THEN 0.04 ELSE 0.06 END,
    status = 'completed'
FROM ranked_items AS ranked
WHERE item.id = ranked.id;
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  order_id uuid;
  rejected boolean := false;
BEGIN
  SELECT production_order_id INTO order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000073';
  BEGIN
    PERFORM public.complete_production_order_with_mass_output(
      order_id, 0.1, 'e1500000-0000-4000-8000-000000000074'
    );
  EXCEPTION WHEN check_violation THEN
    rejected := true;
  END;
  IF NOT rejected
    OR (SELECT production_status FROM public.production_orders WHERE id = order_id)
      <> 'in_progress'
    OR EXISTS (SELECT 1 FROM public.production_outputs
      WHERE production_order_id = order_id) THEN
    RAISE EXCEPTION 'A 50/50 filling batch closed with unequal incorporated ham and cheese.';
  END IF;
END;
$test$;
RESET ROLE;
INSERT INTO public.recipe_items (
  id, recipe_id, raw_material_id, product_id, quantity
) VALUES
  ('e1450000-0000-4000-8000-000000000007',
   'e1300000-0000-4000-8000-000000000007', NULL,
   'e1200000-0000-4000-8000-000000000002', 0.5),
  ('e1450000-0000-4000-8000-000000000008',
   'e1300000-0000-4000-8000-000000000008', NULL,
   'e1200000-0000-4000-8000-000000000002', 1.4),
  ('e1450000-0000-4000-8000-000000000009',
   'e1300000-0000-4000-8000-000000000007', NULL,
   'e1200000-0000-4000-8000-000000000007', 0.5),
  ('e1450000-0000-4000-8000-000000000010',
   'e1300000-0000-4000-8000-000000000008', NULL,
   'e1200000-0000-4000-8000-000000000007', 1.4);
DO $test$
BEGIN
  IF (
    SELECT count(*)
    FROM public.recipe_items
    WHERE recipe_id = 'e1300000-0000-4000-8000-000000000007'
      AND product_id IS NOT NULL
  ) <> 2 OR NOT EXISTS (
    SELECT 1
    FROM public.recipe_items AS item
    JOIN public.products AS product ON product.id = item.product_id
    JOIN public.product_families AS family ON family.id = product.family_id
    WHERE item.recipe_id = 'e1300000-0000-4000-8000-000000000007'
      AND family.slug = 'ingredientes-preparados'
  ) THEN
    RAISE EXCEPTION 'A mini empanada recipe must combine one dough variety and its prepared filling.';
  END IF;
END;
$test$;
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000009', 0.45,
  'Preparacion de relleno lote B',
  'e1500000-0000-4000-8000-000000000038'
);
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000009', 0.1,
  'Preparacion historica sin costo',
  'e1500000-0000-4000-8000-000000000039'
);
RESET ROLE;
UPDATE public.production_orders
SET production_status = 'completed', produced_quantity = 1, completed_at = now()
WHERE id IN (
  SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key IN (
    'e1500000-0000-4000-8000-000000000028',
    'e1500000-0000-4000-8000-000000000038',
    'e1500000-0000-4000-8000-000000000039'
  )
);
UPDATE public.production_order_items
SET consumed_quantity = planned_quantity, status = 'completed'
WHERE production_order_id IN (
  SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key IN (
    'e1500000-0000-4000-8000-000000000028',
    'e1500000-0000-4000-8000-000000000038',
    'e1500000-0000-4000-8000-000000000039'
  )
);
UPDATE public.production_outputs AS output_row
SET unit_cost = 20,
    total_cost = 2,
    quality_status = 'released'
FROM public.production_order_lifecycle_operations AS operation
WHERE output_row.production_order_id = operation.production_order_id
  AND operation.idempotency_key = 'e1500000-0000-4000-8000-000000000028';
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_output_id,
  initial_quantity, quantity, status
) VALUES (
  'e1620000-0000-4000-8000-000000000001',
  'e1200000-0000-4000-8000-000000000007',
  'LFC-FILL-A', (
    SELECT output_row.id
    FROM public.production_outputs AS output_row
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = output_row.production_order_id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000028'
  ),
  0.1, 0.1, 'available'
);
INSERT INTO public.production_outputs (
  id, production_order_id, product_id, quantity_produced,
  mass_quantity_produced, unit_cost, total_cost, quality_status
)
SELECT
  'e1600000-0000-4000-8000-000000000004',
  operation.production_order_id,
  'e1200000-0000-4000-8000-000000000007',
  1, 0.45, 20, 9, 'released'
FROM public.production_order_lifecycle_operations AS operation
WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000038';
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_output_id,
  initial_quantity, quantity, status
) VALUES (
  'e1620000-0000-4000-8000-000000000002',
  'e1200000-0000-4000-8000-000000000007',
  'LFC-FILL-B', 'e1600000-0000-4000-8000-000000000004',
  0.45, 0.45, 'available'
);
INSERT INTO public.production_outputs (
  id, production_order_id, product_id, quantity_produced,
  mass_quantity_produced, quality_status
)
SELECT
  'e1600000-0000-4000-8000-000000000005',
  operation.production_order_id,
  'e1200000-0000-4000-8000-000000000007',
  1, 0.1, 'released'
FROM public.production_order_lifecycle_operations AS operation
WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000039';
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_output_id,
  initial_quantity, quantity, status
) VALUES (
  'e1620000-0000-4000-8000-000000000003',
  'e1200000-0000-4000-8000-000000000007',
  'LFC-FILL-UNKNOWN-VALUE', 'e1600000-0000-4000-8000-000000000005',
  0.1, 0.1, 'available'
);
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000007', 50,
  '50 minis: 5 g jamón + 5 g queso por pieza',
  'e1500000-0000-4000-8000-000000000029'
);
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000008', 50,
  '50 tradicionales: 14 g jamón + 14 g queso por pieza',
  'e1500000-0000-4000-8000-000000000030'
);
DO $test$
DECLARE
  rejected boolean := false;
BEGIN
  BEGIN
    PERFORM public.create_production_order_draft(
      'e1300000-0000-4000-8000-000000000007', 0.5,
      'Fractional finished pieces must be rejected',
      'e1500000-0000-4000-8000-000000000041'
    );
  EXCEPTION
    WHEN SQLSTATE '22023' THEN rejected := true;
  END;
  IF NOT rejected OR EXISTS (
    SELECT 1 FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000041'
  ) THEN
    RAISE EXCEPTION 'Fractional finished-piece order was not rejected atomically.';
  END IF;
END;
$test$;
DO $test$
DECLARE
  mini_order_id uuid;
  traditional_order_id uuid;
BEGIN
  SELECT production_order_id INTO mini_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029';
  SELECT production_order_id INTO traditional_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000030';
  IF NOT EXISTS (
    SELECT 1 FROM public.production_orders AS order_row
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = order_row.id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000028'
      AND order_row.planned_quantity = 0.1
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_orders AS order_row
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = order_row.id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000038'
      AND order_row.planned_quantity = 0.45
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = mini_order_id
      AND product_id = 'e1200000-0000-4000-8000-000000000007'
      AND planned_quantity = 0.5
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = traditional_order_id
      AND product_id = 'e1200000-0000-4000-8000-000000000007'
      AND planned_quantity = 1.4
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = mini_order_id
      AND product_id = 'e1200000-0000-4000-8000-000000000002'
      AND planned_quantity = 0.5
  ) OR (SELECT remaining_value FROM public.product_lots
        WHERE id = 'e1620000-0000-4000-8000-000000000003') IS NOT NULL THEN
    RAISE EXCEPTION 'Recipe planning or preservation of an unknown historical value failed.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = traditional_order_id
      AND product_id = 'e1200000-0000-4000-8000-000000000002'
      AND planned_quantity = 1.4
  ) THEN
    RAISE EXCEPTION 'Recipe planning must preserve separate dough and filling quantities of 0.5 kg for minis and 1.4 kg for traditional empanadas.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.recipe_items
    WHERE recipe_id = 'e1300000-0000-4000-8000-000000000009'
      AND raw_material_id = 'e1420000-0000-4000-8000-000000000001'
      AND quantity = 0.5
  ) OR NOT EXISTS (
    SELECT 1 FROM public.recipe_items
    WHERE recipe_id = 'e1300000-0000-4000-8000-000000000009'
      AND raw_material_id = 'e1420000-0000-4000-8000-000000000002'
      AND quantity = 0.5
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = item.production_order_id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000028'
      AND item.raw_material_id = 'e1420000-0000-4000-8000-000000000001'
      AND item.planned_quantity = 0.05
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = item.production_order_id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000028'
      AND item.raw_material_id = 'e1420000-0000-4000-8000-000000000002'
      AND item.planned_quantity = 0.05
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = item.production_order_id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000038'
      AND item.raw_material_id = 'e1420000-0000-4000-8000-000000000001'
      AND item.planned_quantity = 0.225
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items AS item
    JOIN public.production_order_lifecycle_operations AS operation
      ON operation.production_order_id = item.production_order_id
    WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000038'
      AND item.raw_material_id = 'e1420000-0000-4000-8000-000000000002'
      AND item.planned_quantity = 0.225
  ) THEN
    RAISE EXCEPTION 'Filling production must plan a 50/50 ham and cheese mix in kg.';
  END IF;
END;
$test$;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000007', 100,
  'Reject unknown intermediate lot value',
  'e1500000-0000-4000-8000-000000000035'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000035'),
  'release', NULL, 'e1500000-0000-4000-8000-000000000036'
);
DO $test$
DECLARE
  rejected_order_id uuid;
  rejection_message text;
  rejected boolean := false;
BEGIN
  SELECT production_order_id INTO rejected_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000035';

  BEGIN
    PERFORM public.start_production_order_with_mass_lot_reservations(
      rejected_order_id,
      '[]'::jsonb,
      'e1500000-0000-4000-8000-000000000037'
    );
    RAISE EXCEPTION 'Unknown intermediate lot value was accepted.'
      USING ERRCODE = 'PZ037';
  EXCEPTION
    WHEN check_violation THEN
      GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
      rejected := rejection_message LIKE 'Saldo costeado insuficiente para el producto intermedio %';
    WHEN SQLSTATE 'PZ037' THEN rejected := false;
  END;

  IF NOT rejected
    OR NOT EXISTS (
      SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000003'
        AND quantity = 0.1 AND remaining_value IS NULL
    )
    OR EXISTS (
      SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE production_order_id = rejected_order_id
    )
    OR NOT EXISTS (
      SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000001'
        AND quantity = 0.1 AND remaining_value = 2
    )
    OR NOT EXISTS (
      SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000002'
        AND quantity = 0.45 AND remaining_value = 9
    )
    OR (SELECT production_status FROM public.production_orders
        WHERE id = rejected_order_id) <> 'released' THEN
    RAISE EXCEPTION 'Insufficient valued stock did not reject atomically while skipping unknown-value inventory.';
  END IF;
END;
$test$;
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  'release', NULL, 'e1500000-0000-4000-8000-000000000031'
);
SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  (SELECT jsonb_agg(jsonb_build_object(
    'productId', item.product_id, 'quantity', item.planned_quantity
  ) ORDER BY item.product_id)
   FROM public.production_order_items AS item
   WHERE item.production_order_id = (
     SELECT production_order_id FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'
   ) AND item.product_id IS NOT NULL),
  'e1500000-0000-4000-8000-000000000032'
);
SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  (SELECT jsonb_agg(jsonb_build_object(
    'productId', item.product_id, 'quantity', item.planned_quantity
  ) ORDER BY item.product_id)
   FROM public.production_order_items AS item
   WHERE item.production_order_id = (
     SELECT production_order_id FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'
   ) AND item.product_id IS NOT NULL),
  'e1500000-0000-4000-8000-000000000032'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  ARRAY(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029')),
  'e1500000-0000-4000-8000-000000000059'
);
SELECT public.complete_production_order_with_mass_lot_yield(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  50, 0, NULL,
  '[{"product_lot_id":"e1620000-0000-4000-8000-000000000001","surplus_quantity":0},
    {"product_lot_id":"e1620000-0000-4000-8000-000000000002","surplus_quantity":0},
    {"product_lot_id":"e1610000-0000-4000-8000-000000000001","surplus_quantity":0}]'::jsonb,
  'e1500000-0000-4000-8000-000000000033'
);
SELECT public.complete_production_order_with_mass_lot_yield(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  50, 0, NULL,
  '[{"product_lot_id":"e1620000-0000-4000-8000-000000000001","surplus_quantity":0},
    {"product_lot_id":"e1620000-0000-4000-8000-000000000002","surplus_quantity":0},
    {"product_lot_id":"e1610000-0000-4000-8000-000000000001","surplus_quantity":0}]'::jsonb,
  'e1500000-0000-4000-8000-000000000033'
);
DO $test$
DECLARE
  mini_order_id uuid;
BEGIN
  SELECT production_order_id INTO mini_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029';
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = mini_order_id
      AND product_lot_id = 'e1620000-0000-4000-8000-000000000001'
      AND reserved_quantity = 0.1 AND consumed_quantity = 0.1
      AND surplus_quantity = 0 AND reserved_value = 2
      AND consumed_value = 2 AND surplus_value = 0
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = mini_order_id
      AND product_lot_id = 'e1620000-0000-4000-8000-000000000002'
      AND reserved_quantity = 0.4 AND consumed_quantity = 0.4
      AND surplus_quantity = 0 AND reserved_value = 8
      AND consumed_value = 8 AND surplus_value = 0
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations AS reservation
    JOIN public.production_order_items AS item
      ON item.id = reservation.production_order_item_id
    WHERE reservation.production_order_id = mini_order_id
      AND reservation.product_lot_id = 'e1610000-0000-4000-8000-000000000001'
      AND item.product_id = 'e1200000-0000-4000-8000-000000000002'
      AND reservation.consumed_quantity = 0.5
      AND reservation.reserved_value = 0
      AND item.status = 'completed'
      AND item.consumed_quantity = 0.5
  ) THEN
    RAISE EXCEPTION 'Automatic 500 g allocation did not reserve costed fill and mass lots.';
  END IF;
  IF (SELECT count(*) FROM public.production_outputs
      WHERE production_order_id = mini_order_id) <> 1
    OR (SELECT count(*) FROM public.production_output_completion_operations
        WHERE production_order_id = mini_order_id
          AND idempotency_key = 'e1500000-0000-4000-8000-000000000033') <> 1
    OR NOT EXISTS (
      SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000001'
        AND quantity = 0 AND remaining_value = 0
    ) OR NOT EXISTS (
      SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000002'
        AND quantity = 0.05 AND remaining_value = 1
    ) THEN
    RAISE EXCEPTION 'Idempotent withdrawal duplicated output or misvalued remaining lot balances.';
  END IF;
END;
$test$;
-- The automatic reservation is exactly the recipe requirement; separate
-- surplus disposition remains covered by the earlier explicit-surplus fixture.
RESET ROLE;
SELECT set_config(
  'request.jwt.claim.sub', 'e1100000-0000-4000-8000-000000000001', true
);
SET LOCAL ROLE authenticated;
SELECT public.settle_production_cost(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  0, 0, 'e1500000-0000-4000-8000-000000000034'
);
SELECT public.settle_production_cost(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029'),
  0, 0, 'e1500000-0000-4000-8000-000000000034'
);
DO $test$
DECLARE
  mini_order_id uuid;
BEGIN
  SELECT production_order_id INTO mini_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000029';
  IF NOT EXISTS (
    SELECT 1 FROM public.production_costs
    WHERE production_order_id = mini_order_id
      AND material_cost = 10 AND total_cost = 10
  ) OR (SELECT count(*) FROM public.production_cost_settlement_operations
        WHERE production_order_id = mini_order_id
          AND idempotency_key = 'e1500000-0000-4000-8000-000000000034') <> 1 THEN
    RAISE EXCEPTION 'Intermediate lot and measured waste cost was not charged once.';
  END IF;
END;
$test$;

-- Legacy intermediate outputs with unknown origin cost stay blocked after the
-- recovery route is removed. The rejection must be atomic and preserve the
-- lot, reservation, and released Quality state.
RESET ROLE;
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, quantity, unit_cost, status
) VALUES
  ('e1460000-0000-4000-8000-000000000001',
   'e1420000-0000-4000-8000-000000000001',
   'LFC-LEGACY-HAM-COST', 0.05, 20, 'depleted'),
  ('e1460000-0000-4000-8000-000000000002',
   'e1420000-0000-4000-8000-000000000002',
   'LFC-LEGACY-CHEESE-COST', 0.05, 20, 'depleted');

INSERT INTO public.production_order_consumptions (
  production_order_item_id, raw_material_lot_id, quantity
)
SELECT item.id,
  CASE item.raw_material_id
    WHEN 'e1420000-0000-4000-8000-000000000001' THEN
      'e1460000-0000-4000-8000-000000000001'::uuid
    ELSE 'e1460000-0000-4000-8000-000000000002'::uuid
  END,
  0.05
FROM public.production_order_items AS item
WHERE item.production_order_id = (
  SELECT production_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000039'
);

SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000007', 1,
  'Legacy partial reservation cost recovery fixture',
  'e1500000-0000-4000-8000-000000000042'
);
RESET ROLE;

ALTER TABLE public.production_order_product_lot_reservations
  DISABLE TRIGGER production_order_product_lot_reservation_value;
-- Construct a legacy row that predates measured physical-withdrawal confirmation.
-- Keep the guard active for the RPC behavior assertions below.
ALTER TABLE public.production_order_product_lot_reservations
  DISABLE TRIGGER production_order_prepared_product_requires_withdrawal_confirmation;
INSERT INTO public.production_order_product_lot_reservations (
  production_order_id, production_order_item_id, product_lot_id,
  reserved_quantity, created_by
)
SELECT operation.production_order_id, item.id,
  'e1620000-0000-4000-8000-000000000003', 0.04,
  'e1100000-0000-4000-8000-000000000001'
FROM public.production_order_lifecycle_operations AS operation
JOIN public.production_order_items AS item
  ON item.production_order_id = operation.production_order_id
WHERE operation.idempotency_key = 'e1500000-0000-4000-8000-000000000042'
  AND item.product_id = 'e1200000-0000-4000-8000-000000000007';
ALTER TABLE public.production_order_product_lot_reservations
  ENABLE TRIGGER production_order_product_lot_reservation_value;

UPDATE public.product_lots
SET quantity = 0.06, remaining_value = NULL
WHERE id = 'e1620000-0000-4000-8000-000000000003';
UPDATE public.production_order_product_lot_reservations
SET consumed_quantity = 0.03, surplus_quantity = 0.01
WHERE product_lot_id = 'e1620000-0000-4000-8000-000000000003';
UPDATE public.production_order_product_lot_reservations
SET reserved_value = NULL, consumed_value = NULL, surplus_value = NULL
WHERE product_lot_id = 'e1620000-0000-4000-8000-000000000003';
ALTER TABLE public.production_order_product_lot_reservations
  ENABLE TRIGGER production_order_prepared_product_requires_withdrawal_confirmation;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  source_order_id uuid;
  rejected boolean := false;
  rejection_message text;
BEGIN
  SELECT production_order_id INTO source_order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000039';

  IF to_regprocedure('public.recover_legacy_intermediate_output_cost(uuid,numeric,numeric,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'The removed legacy cost-recovery RPC remains callable.';
  END IF;
  BEGIN
    PERFORM public.settle_production_cost(
      source_order_id, 0, 0, 'e1500000-0000-4000-8000-000000000043'
    );
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
    rejected := true;
  END;
  IF NOT rejected OR rejection_message NOT LIKE '%Production cost is frozen after quality disposition%'
     OR (SELECT count(*) FROM public.production_costs WHERE production_order_id = source_order_id) <> 0
     OR (SELECT count(*) FROM public.production_cost_settlement_operations WHERE production_order_id = source_order_id) <> 0
     OR (SELECT count(*) FROM public.production_cost_history WHERE production_order_id = source_order_id) <> 0
     OR NOT EXISTS (SELECT 1 FROM public.product_lots WHERE id = 'e1620000-0000-4000-8000-000000000003'
       AND initial_quantity = 0.1 AND quantity = 0.06 AND remaining_value IS NULL)
     OR NOT EXISTS (SELECT 1 FROM public.production_order_product_lot_reservations
       WHERE product_lot_id = 'e1620000-0000-4000-8000-000000000003'
         AND reserved_quantity = 0.04 AND consumed_quantity = 0.03 AND surplus_quantity = 0.01
         AND reserved_value IS NULL AND consumed_value IS NULL AND surplus_value IS NULL)
     OR NOT EXISTS (SELECT 1 FROM public.production_outputs WHERE production_order_id = source_order_id
       AND mass_quantity_produced = 0.1 AND quality_status = 'released'
       AND unit_cost IS NULL AND total_cost IS NULL) THEN
    RAISE EXCEPTION 'Unknown cost recovery was not rejected atomically or changed lot, reservation, or Quality state.';
  END IF;
END;
$test$;

-- One released 550 g filling batch supplies two separate orders. The first
-- weighs 520 g, incorporates 500 g and records 20 g as measured waste; the
-- second consumes the remaining 30 g. Component costs are captured once in
-- the preparation order, then carried by the single released filling lot.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000009', 0.55,
  'Shared 50/50 filling batch for two orders',
  'e1500000-0000-4000-8000-000000000044'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'),
  'release', NULL, 'e1500000-0000-4000-8000-000000000045'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'),
  'start', NULL, 'e1500000-0000-4000-8000-000000000046'
);
RESET ROLE;
UPDATE public.production_order_items
SET consumed_quantity = planned_quantity, status = 'completed'
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
);
INSERT INTO public.raw_material_lots (
  id, raw_material_id, lot_number, quantity, unit_cost, status
) VALUES
  ('e1460000-0000-4000-8000-000000000005',
   'e1420000-0000-4000-8000-000000000001',
   'LFC-SHARED-BATCH-HAM', 0.275, 20, 'depleted'),
  ('e1460000-0000-4000-8000-000000000006',
   'e1420000-0000-4000-8000-000000000002',
   'LFC-SHARED-BATCH-CHEESE', 0.275, 20, 'depleted');
INSERT INTO public.production_order_consumptions (
  production_order_item_id, raw_material_lot_id, quantity
)
SELECT item.id,
  CASE item.raw_material_id
    WHEN 'e1420000-0000-4000-8000-000000000001' THEN
      'e1460000-0000-4000-8000-000000000005'::uuid
    ELSE 'e1460000-0000-4000-8000-000000000006'::uuid
  END,
  item.planned_quantity
FROM public.production_order_items AS item
WHERE item.production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
);
SET LOCAL ROLE authenticated;
SELECT public.complete_production_order_with_mass_output(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'),
  0.55, 'e1500000-0000-4000-8000-000000000047'
);
RESET ROLE;
INSERT INTO public.inventory_locations (
  id, slug, name, is_active, location_use, storage_condition
) VALUES (
  'e1670000-0000-4000-8000-000000000001',
  'lifecycle-shared-filling-location', 'Lifecycle Shared Filling Location',
  true, 'prepared_ingredient', 'refrigerated'
), (
  'e1670000-0000-4000-8000-000000000002',
  'lifecycle-incompatible-filling-location', 'Lifecycle Incompatible Filling Location',
  true, 'raw_material', 'refrigerated'
);
INSERT INTO public.products (
  id, slug, internal_code, name, status, category_id, family_id,
  unit_of_measure_id
)
SELECT
  'e1200000-0000-4000-8000-000000000011',
  'lifecycle-shared-filling-batch', 'LFC-SHARED-FILL-BATCH',
  'Lifecycle Shared Filling Batch', 'active',
  family.category_id, family.id,
  'e1210000-0000-4000-8000-000000000001'
FROM public.product_families AS family
WHERE family.slug = 'ingredientes-preparados'
  AND family.category_id IS NOT NULL
  AND family.is_active IS TRUE
  AND family.deleted_at IS NULL;
UPDATE public.production_outputs
SET product_id = 'e1200000-0000-4000-8000-000000000011',
    quality_status = 'released', unit_cost = 20, total_cost = 11
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
);
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_order_id, production_output_id,
  initial_quantity, quantity, remaining_value, expiration_date, status,
  inventory_location_id
) VALUES (
  'e1620000-0000-4000-8000-000000000004',
  'e1200000-0000-4000-8000-000000000011',
  'LFC-SHARED-FILL-550G',
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'),
  (SELECT id FROM public.production_outputs WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
  )),
  0.55, 0.55, 11, CURRENT_DATE + 30, 'available',
  'e1670000-0000-4000-8000-000000000001'
);
RESET ROLE;
INSERT INTO public.products (
  id, slug, internal_code, name, status, unit_of_measure_id
) VALUES
  ('e1200000-0000-4000-8000-000000000009',
   'lifecycle-filling-consumer-a', 'LFC-FILL-CONSUMER-A',
   'Lifecycle Filling Consumer A', 'active', 'e1210000-0000-4000-8000-000000000002'),
  ('e1200000-0000-4000-8000-000000000010',
   'lifecycle-filling-consumer-b', 'LFC-FILL-CONSUMER-B',
   'Lifecycle Filling Consumer B', 'active', 'e1210000-0000-4000-8000-000000000002');
INSERT INTO public.recipes (
  id, product_id, name, yield_quantity, unit_of_measure_id, is_active
) VALUES
  ('e1300000-0000-4000-8000-000000000010',
   'e1200000-0000-4000-8000-000000000009',
   'Lifecycle Filling Consumer A Recipe', 1, 'e1210000-0000-4000-8000-000000000002', true),
  ('e1300000-0000-4000-8000-000000000011',
   'e1200000-0000-4000-8000-000000000010',
   'Lifecycle Filling Consumer B Recipe', 1, 'e1210000-0000-4000-8000-000000000002', true);
INSERT INTO public.recipe_items (id, recipe_id, raw_material_id, product_id, quantity)
VALUES
  ('e1450000-0000-4000-8000-000000000013',
   'e1300000-0000-4000-8000-000000000010', NULL,
   'e1200000-0000-4000-8000-000000000011', 0.5),
  ('e1450000-0000-4000-8000-000000000014',
   'e1300000-0000-4000-8000-000000000011', NULL,
   'e1200000-0000-4000-8000-000000000011', 0.05);
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000010', 1,
  'Shared filling batch order A', 'e1500000-0000-4000-8000-000000000048'
);
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000011', 1,
  'Shared filling batch order B', 'e1500000-0000-4000-8000-000000000049'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  'release', NULL, 'e1500000-0000-4000-8000-000000000050'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'),
  'release', NULL, 'e1500000-0000-4000-8000-000000000051'
);
DO $test$
DECLARE
  order_b uuid;
  rejected boolean := false;
  rejection_message text;
BEGIN
  SELECT production_order_id INTO order_b
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049';
  BEGIN
    PERFORM public.start_production_order_with_mass_lot_reservations(
      order_b, '[]'::jsonb, 'e1500000-0000-4000-8000-000000000060'
    );
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
    rejected := rejection_message LIKE 'Confirma el retiro%'
      AND rejection_message LIKE '%del producto preparado antes de marcarlo como retirado.';
  END;
  IF NOT rejected
    OR EXISTS (SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE production_order_id = order_b)
    OR (SELECT production_status FROM public.production_orders WHERE id = order_b) <> 'released'
    OR NOT EXISTS (SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000004'
        AND quantity = 0.55 AND remaining_value = 11) THEN
    RAISE EXCEPTION 'The legacy start RPC bypassed physical confirmation for prepared filling.';
  END IF;
END;
$test$;
SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  '[{"productId":"e1200000-0000-4000-8000-000000000011","quantity":0.52}]'::jsonb,
  'e1500000-0000-4000-8000-000000000052'
);
DO $test$
DECLARE
  order_b uuid;
  rejected boolean := false;
BEGIN
  SELECT production_order_id INTO order_b FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049';
  BEGIN
    PERFORM public.start_production_order_with_measured_product_withdrawals(
      order_b,
      '[{"productId":"e1200000-0000-4000-8000-000000000011","quantity":0.05}]'::jsonb,
      'e1500000-0000-4000-8000-000000000061'
    );
  EXCEPTION WHEN check_violation THEN
    rejected := true;
  END;
  IF NOT rejected
    OR EXISTS (SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE production_order_id = order_b)
    OR NOT EXISTS (SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000004'
        AND quantity = 0.55 AND remaining_value = 0.6) THEN
    RAISE EXCEPTION 'Order B reservation regression failed: rejected=%, reservations=%, lot=%.',
      rejected,
      (SELECT count(*) FROM public.production_order_product_lot_reservations
       WHERE production_order_id = order_b),
      (SELECT jsonb_build_object('quantity', quantity, 'remaining_value', remaining_value)
       FROM public.product_lots WHERE id = 'e1620000-0000-4000-8000-000000000004');
  END IF;
END;
$test$;
DO $test$
DECLARE
  order_id uuid;
  rejected boolean := false;
  rejection_message text;
BEGIN
  SELECT production_order_id INTO order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048';
  BEGIN
    PERFORM public.complete_production_order_with_mass_lot_yield(
      order_id, 1, 0, NULL,
      '[{"product_lot_id":"e1620000-0000-4000-8000-000000000004","surplus_quantity":0.02}]'::jsonb,
      'e1500000-0000-4000-8000-000000000058'
    );
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
    rejected := rejection_message LIKE '%Confirma el retiro físico%';
  END;
  IF NOT rejected
    OR EXISTS (SELECT 1 FROM public.production_outputs WHERE production_order_id = order_id)
    OR NOT EXISTS (SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000004'
        AND quantity = 0.55 AND remaining_value = 0.6)
    OR NOT EXISTS (SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE production_order_id = order_id AND consumed_quantity IS NULL
        AND withdrawal_status = 'reserved') THEN
    RAISE EXCEPTION 'An order was closed before its physical lot withdrawal was confirmed.';
  END IF;
END;
$test$;
DO $test$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1620000-0000-4000-8000-000000000004'
      AND quantity = 0.55 AND remaining_value = 0.6
  ) OR NOT EXISTS (
    SELECT 1 FROM public.inventory_product_lots_available_fefo
    WHERE id = 'e1620000-0000-4000-8000-000000000004'
      AND quantity = 0.03 AND remaining_value = 0.6
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048')
      AND reserved_quantity = 0.52 AND reserved_value = 10.4
      AND withdrawal_status = 'reserved'
  ) THEN
    RAISE EXCEPTION 'Reservation must reduce available quantity and assign cost without reducing physical lot quantity.';
  END IF;
END;
$test$;
SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  '[{"productId":"e1200000-0000-4000-8000-000000000011","quantity":0.52}]'::jsonb,
  'e1500000-0000-4000-8000-000000000052'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  ARRAY[(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'))],
  'e1500000-0000-4000-8000-000000000056'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  ARRAY[(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'))],
  'e1500000-0000-4000-8000-000000000056'
);
SELECT public.complete_production_order_with_mass_lot_yield(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  1, 0, NULL,
  '[{"product_lot_id":"e1620000-0000-4000-8000-000000000004","surplus_quantity":0.02}]'::jsonb,
  'e1500000-0000-4000-8000-000000000054'
);
SELECT public.complete_production_order_with_mass_lot_yield(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  1, 0, NULL,
  '[{"product_lot_id":"e1620000-0000-4000-8000-000000000004","surplus_quantity":0.02}]'::jsonb,
  'e1500000-0000-4000-8000-000000000054'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  ARRAY[(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'))],
  'e1500000-0000-4000-8000-000000000056'
);
SELECT public.record_production_intermediate_surplus_unresolved(
  (SELECT id FROM public.production_order_product_lot_reservations
   WHERE production_order_id = (SELECT production_order_id
     FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048')),
  'Prueba: pendiente confirmar si se incorporó, se descartó o se recuperó.'
);
DO $test$
DECLARE
  order_a uuid;
BEGIN
  SELECT production_order_id INTO order_a FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048';
  BEGIN
    UPDATE public.production_outputs SET quality_status = 'released'
    WHERE production_order_id = order_a;
    RAISE EXCEPTION 'Quality release proceeded with unresolved surplus';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
  IF EXISTS (SELECT 1 FROM public.production_outputs
    WHERE production_order_id = order_a AND quality_status = 'released') THEN
    RAISE EXCEPTION 'The unresolved surplus did not keep Quality blocked.';
  END IF;
END;
$test$;
DO $test$
DECLARE
  order_a uuid;
  rejected boolean := false;
BEGIN
  SELECT production_order_id INTO order_a
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048';
  BEGIN
    PERFORM public.settle_production_cost(
      order_a, 0, 0, 'e1500000-0000-4000-8000-000000000072'
    );
  EXCEPTION WHEN check_violation THEN
    rejected := true;
  END;
  IF NOT rejected OR EXISTS (
    SELECT 1 FROM public.production_costs WHERE production_order_id = order_a
  ) THEN
    RAISE EXCEPTION 'Production cost was settled before the measured surplus received a documented disposition.';
  END IF;
END;
$test$;
RESET ROLE;
UPDATE public.product_lots
SET inventory_location_id = 'e1670000-0000-4000-8000-000000000002'
WHERE id = 'e1620000-0000-4000-8000-000000000004';
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  reservation_id uuid;
  rejected boolean := false;
BEGIN
  SELECT id INTO reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'
  );
  BEGIN
    PERFORM public.return_production_intermediate_surplus_to_source_lot(
      reservation_id, 'folio=QA-SIM-FILL-01; fecha/hora=2026-12-09 10:00; lectura=4 C; especificación=2-5 C'
    );
  EXCEPTION WHEN check_violation THEN
    rejected := true;
  END;
  IF NOT rejected
    OR (SELECT quantity FROM public.product_lots
        WHERE id = 'e1620000-0000-4000-8000-000000000004') <> 0.03
    OR (SELECT surplus_disposition FROM public.production_order_product_lot_reservations
        WHERE id = reservation_id) IS DISTINCT FROM 'unresolved'
    OR EXISTS (SELECT 1 FROM public.inventory_movements
        WHERE reference_type = 'production_intermediate_surplus_return'
          AND reference_id = reservation_id) THEN
    RAISE EXCEPTION 'A surplus return replenished a lot after its location became incompatible.';
  END IF;
END;
$test$;
RESET ROLE;
UPDATE public.product_lots
SET inventory_location_id = 'e1670000-0000-4000-8000-000000000001'
WHERE id = 'e1620000-0000-4000-8000-000000000004';
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.raw_materials
    WHERE prepared_product_id = 'e1200000-0000-4000-8000-000000000011'
  ) THEN
    RAISE EXCEPTION 'The normal filling batch fixture must not require a synthetic raw-material storage policy.';
  END IF;
END;
$test$;
RESET ROLE;
UPDATE public.product_lots
SET quantity = 0, remaining_value = 0, status = 'depleted'
WHERE id = 'e1620000-0000-4000-8000-000000000004';
UPDATE public.inventory_locations
SET storage_condition = 'dry'
WHERE id = 'e1670000-0000-4000-8000-000000000001';
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  reservation_id uuid;
  rejected boolean := false;
  rejection_message text;
  movement_count_before integer;
BEGIN
  SELECT id INTO reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'
  );
  SELECT count(*)::integer INTO movement_count_before
  FROM public.inventory_movements
  WHERE reference_type = 'production_intermediate_surplus_return'
    AND reference_id = reservation_id;
  BEGIN
    PERFORM public.return_production_intermediate_surplus_to_source_lot(
      reservation_id,
      'folio=QA-SIM-FILL-02; fecha/hora=2026-12-09 10:05; lectura=4 C; especificación=2-5 C'
    );
  EXCEPTION WHEN check_violation THEN
    GET STACKED DIAGNOSTICS rejection_message = MESSAGE_TEXT;
    rejected := rejection_message LIKE '%condición aprobada%'
      AND rejection_message LIKE '%ubicación%';
  END;
  IF NOT rejected
    OR NOT EXISTS (
      SELECT 1 FROM public.product_lots
      WHERE id = 'e1620000-0000-4000-8000-000000000004'
        AND approved_storage_condition = 'refrigerated'
        AND inventory_location_id = 'e1670000-0000-4000-8000-000000000001'
        AND quantity = 0 AND remaining_value = 0 AND status = 'depleted'
    )
    OR NOT EXISTS (
      SELECT 1 FROM public.inventory_locations
      WHERE id = 'e1670000-0000-4000-8000-000000000001'
        AND location_use = 'prepared_ingredient'
        AND storage_condition = 'dry'
        AND is_active IS TRUE
    )
    OR NOT EXISTS (
      SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE id = reservation_id
        AND surplus_disposition = 'unresolved'
        AND surplus_destination_product_lot_id IS NULL
    )
    OR (SELECT count(*) FROM public.inventory_movements
      WHERE reference_type = 'production_intermediate_surplus_return'
        AND reference_id = reservation_id) <> movement_count_before THEN
    RAISE EXCEPTION 'A refrigerated filling surplus was returned to a dry location or partially changed inventory.';
  END IF;
END;
$test$;
RESET ROLE;
UPDATE public.inventory_locations
SET storage_condition = 'refrigerated'
WHERE id = 'e1670000-0000-4000-8000-000000000001';
UPDATE public.product_lots
SET quantity = 0.03, remaining_value = 0.6, status = 'available'
WHERE id = 'e1620000-0000-4000-8000-000000000004';
SET LOCAL ROLE authenticated;
SELECT public.return_production_intermediate_surplus_to_source_lot(
  (SELECT id FROM public.production_order_product_lot_reservations
   WHERE production_order_id = (SELECT production_order_id
     FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048')),
  'folio=QA-SIM-FILL-01; fecha/hora=2026-12-09 10:00; lectura=4 C; especificación=2-5 C'
);
SELECT public.return_production_intermediate_surplus_to_source_lot(
  (SELECT id FROM public.production_order_product_lot_reservations
   WHERE production_order_id = (SELECT production_order_id
     FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048')),
  'folio=QA-SIM-FILL-01; fecha/hora=2026-12-09 10:00; lectura=4 C; especificación=2-5 C'
);
DO $test$
DECLARE
  order_a uuid;
  reservation_id uuid;
BEGIN
  SELECT production_order_id INTO order_a FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048';
  SELECT id INTO reservation_id FROM public.production_order_product_lot_reservations
  WHERE production_order_id = order_a;
  IF NOT EXISTS (SELECT 1 FROM public.product_lots
    WHERE id = 'e1620000-0000-4000-8000-000000000004'
      AND quantity = 0.05 AND remaining_value = 1
      AND expiration_date = CURRENT_DATE + 30 AND status = 'available')
    OR NOT EXISTS (SELECT 1 FROM public.production_order_product_lot_reservations
      WHERE id = reservation_id AND surplus_disposition = 'returned_to_source'
        AND surplus_disposition_reason LIKE 'folio=QA-SIM-FILL-01%'
        AND surplus_destination_product_lot_id = 'e1620000-0000-4000-8000-000000000004')
    OR (SELECT count(*) FROM public.inventory_movements
      WHERE reference_type = 'production_intermediate_surplus_return'
        AND reference_id = reservation_id
        AND movement_type = 'entry' AND quantity = 0.02) <> 1 THEN
    RAISE EXCEPTION 'Recovered filling was not returned once to its source lot with original expiry and value.';
  END IF;
END;
$test$;
SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'),
  '[{"productId":"e1200000-0000-4000-8000-000000000011","quantity":0.05}]'::jsonb,
  'e1500000-0000-4000-8000-000000000053'
);
RESET ROLE;
UPDATE public.product_lots
SET expiration_date = CURRENT_DATE - 1
WHERE id = 'e1620000-0000-4000-8000-000000000004';
SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  order_b uuid;
  reservation_id uuid;
  rejected boolean := false;
BEGIN
  SELECT production_order_id INTO order_b
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049';
  SELECT id INTO reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = order_b;
  BEGIN
    PERFORM public.confirm_production_order_product_lot_withdrawals(
      order_b, ARRAY[reservation_id], 'e1500000-0000-4000-8000-000000000057'
    );
  EXCEPTION WHEN check_violation THEN
    rejected := true;
  END;
  IF NOT rejected THEN
    RAISE EXCEPTION 'An expired reserved lot was accepted for physical withdrawal.';
  END IF;
END;
$test$;
RESET ROLE;
DO $test$
DECLARE
  order_b uuid;
  reservation_id uuid;
BEGIN
  SELECT production_order_id INTO order_b
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049';
  SELECT id INTO reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = order_b;
  IF EXISTS (SELECT 1 FROM public.production_order_product_lot_withdrawal_operations
        WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000057')
    OR (SELECT quantity FROM public.product_lots
        WHERE id = 'e1620000-0000-4000-8000-000000000004') <> 0.05
    OR (SELECT withdrawal_status FROM public.production_order_product_lot_reservations
        WHERE id = reservation_id) <> 'reserved' THEN
    RAISE EXCEPTION 'An expired reserved lot was physically withdrawn or partially confirmed.';
  END IF;
END;
$test$;
UPDATE public.product_lots
SET expiration_date = CURRENT_DATE + 30
WHERE id = 'e1620000-0000-4000-8000-000000000004';
SET LOCAL ROLE authenticated;
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'),
  ARRAY[(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'))],
  'e1500000-0000-4000-8000-000000000057'
);
SELECT public.complete_production_order_with_mass_lot_yield(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'),
  1, 0, NULL,
  '[{"product_lot_id":"e1620000-0000-4000-8000-000000000004","surplus_quantity":0.02}]'::jsonb,
  'e1500000-0000-4000-8000-000000000055'
);
SELECT public.dispose_production_mass_surplus_as_waste(
  (SELECT id FROM public.production_order_product_lot_reservations
   WHERE production_order_id = (SELECT production_order_id
     FROM public.production_order_lifecycle_operations
     WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049')),
  'Merma medida: 20 g descartados durante el trabajo de la orden.'
);
SELECT public.settle_production_cost(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048'),
  0, 0, 'e1500000-0000-4000-8000-000000000068'
);
SELECT public.settle_production_cost(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'),
  0, 0, 'e1500000-0000-4000-8000-000000000069'
);
DO $test$
DECLARE
  order_a uuid;
  order_b uuid;
BEGIN
  SELECT production_order_id INTO order_a FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000048';
  SELECT production_order_id INTO order_b FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049';
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = order_a
      AND product_lot_id = 'e1620000-0000-4000-8000-000000000004'
      AND reserved_quantity = 0.52 AND consumed_quantity = 0.5
      AND surplus_quantity = 0.02 AND reserved_value = 10.4
      AND consumed_value = 10 AND surplus_value = 0.4
      AND surplus_disposition = 'returned_to_source'
      AND surplus_destination_product_lot_id = 'e1620000-0000-4000-8000-000000000004'
      AND withdrawal_status = 'withdrawn'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = order_b
      AND product_lot_id = 'e1620000-0000-4000-8000-000000000004'
      AND reserved_quantity = 0.05 AND consumed_quantity = 0.03
      AND surplus_quantity = 0.02 AND reserved_value = 1
      AND consumed_value = 0.6 AND surplus_value = 0.4
      AND surplus_disposition = 'waste'
      AND withdrawal_status = 'withdrawn'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1620000-0000-4000-8000-000000000004'
      AND initial_quantity = 0.55 AND quantity = 0 AND remaining_value = 0
      AND expiration_date = CURRENT_DATE + 30 AND status = 'depleted'
  ) OR (
    SELECT sum(reservation.consumed_quantity)
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.product_lot_id = 'e1620000-0000-4000-8000-000000000004'
  ) <> 0.53 OR (
    SELECT sum(reservation.surplus_quantity)
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.product_lot_id = 'e1620000-0000-4000-8000-000000000004'
  ) <> 0.04 OR (
    SELECT count(*) FROM public.production_outputs
    WHERE production_order_id IN (order_a, order_b)
  ) <> 2 THEN
    RAISE EXCEPTION 'Two orders did not reconcile one 550 g filling batch, costs, outputs, a 20 g return, and 20 g measured waste.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_costs
    WHERE production_order_id = order_a AND material_cost = 10 AND total_cost = 10
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_costs
    WHERE production_order_id = order_b AND material_cost = 1 AND total_cost = 1
  ) OR (
    SELECT sum(material_cost) FROM public.production_costs
    WHERE production_order_id IN (order_a, order_b)
  ) <> 11 THEN
    RAISE EXCEPTION 'Cost settlement counted the 20 g returned to source again across the two orders.';
  END IF;
  IF (
    SELECT count(*) FROM public.production_order_consumptions AS consumption
    JOIN public.production_order_items AS item
      ON item.id = consumption.production_order_item_id
    WHERE item.production_order_id = (
      SELECT production_order_id FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
    )
  ) <> 2 OR (
    SELECT round(sum(consumption.quantity * lot.unit_cost), 4)
    FROM public.production_order_consumptions AS consumption
    JOIN public.production_order_items AS item
      ON item.id = consumption.production_order_item_id
    JOIN public.raw_material_lots AS lot ON lot.id = consumption.raw_material_lot_id
    WHERE item.production_order_id = (
      SELECT production_order_id FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
    )
  ) <> 11 OR (
    SELECT count(*) FROM public.production_order_consumptions AS consumption
    JOIN public.production_order_items AS item
      ON item.id = consumption.production_order_item_id
    WHERE item.production_order_id IN (order_a, order_b)
  ) <> 0 THEN
    RAISE EXCEPTION 'The 50/50 batch did not retain both source lot cost snapshots exactly once.';
  END IF;
  IF (
    SELECT round(sum(consumption.quantity), 4)
    FROM public.production_order_consumptions AS consumption
    JOIN public.production_order_items AS item
      ON item.id = consumption.production_order_item_id
    WHERE item.production_order_id = (
      SELECT production_order_id FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
    ) AND item.raw_material_id = 'e1420000-0000-4000-8000-000000000001'
  ) <> 0.275 OR (
    SELECT round(sum(consumption.quantity), 4)
    FROM public.production_order_consumptions AS consumption
    JOIN public.production_order_items AS item
      ON item.id = consumption.production_order_item_id
    WHERE item.production_order_id = (
      SELECT production_order_id FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000044'
    ) AND item.raw_material_id = 'e1420000-0000-4000-8000-000000000002'
  ) <> 0.275 THEN
    RAISE EXCEPTION 'The scaled filling batch did not consume exactly 275 g from each component.';
  END IF;
END;
$test$;

-- Above-recipe incorporation requires a documented manager review before Quality.
RESET ROLE;
UPDATE public.production_outputs
SET product_id = 'e1200000-0000-4000-8000-000000000011',
    quality_status = 'released', unit_cost = 20, total_cost = 11
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'
);
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_order_id, production_output_id,
  initial_quantity, quantity, remaining_value, expiration_date, status,
  inventory_location_id
) VALUES (
  'e1620000-0000-4000-8000-000000000005',
  'e1200000-0000-4000-8000-000000000011',
  'LFC-OVERCONSUMPTION-SOURCE',
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'),
  (SELECT id FROM public.production_outputs WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000049'
  )),
  0.55, 0.55, 11, CURRENT_DATE + 30, 'available',
  'e1670000-0000-4000-8000-000000000001'
);
SET LOCAL ROLE authenticated;
SELECT public.create_production_order_draft(
  'e1300000-0000-4000-8000-000000000010', 1,
  'Prepared filling over-recipe approval', 'e1500000-0000-4000-8000-000000000062'
);
SELECT public.transition_production_order_lifecycle(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'),
  'release', NULL, 'e1500000-0000-4000-8000-000000000063'
);
SELECT public.start_production_order_with_measured_product_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'),
  '[{"productId":"e1200000-0000-4000-8000-000000000011","quantity":0.52}]'::jsonb,
  'e1500000-0000-4000-8000-000000000064'
);
SELECT public.confirm_production_order_product_lot_withdrawals(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'),
  ARRAY[(SELECT id FROM public.production_order_product_lot_reservations
    WHERE production_order_id = (SELECT production_order_id
      FROM public.production_order_lifecycle_operations
      WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'))],
  'e1500000-0000-4000-8000-000000000065'
);
SELECT public.complete_production_order_with_mass_lot_yield(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'),
  1, 0, NULL,
  '[{"product_lot_id":"e1620000-0000-4000-8000-000000000005","surplus_quantity":0}]'::jsonb,
  'e1500000-0000-4000-8000-000000000066'
);
RESET ROLE;
DO $test$
DECLARE
  order_id uuid;
  rejected boolean := false;
BEGIN
  SELECT production_order_id INTO order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062';
  BEGIN
    UPDATE public.production_outputs SET quality_status = 'released'
    WHERE production_order_id = order_id;
  EXCEPTION WHEN check_violation THEN
    rejected := true;
  END;
  IF NOT rejected OR NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_id AND planned_quantity = 0.5
      AND consumed_quantity = 0.52
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE production_order_id = order_id AND reserved_quantity = 0.52
      AND consumed_quantity = 0.52 AND surplus_quantity = 0
      AND reserved_value = 10.4 AND consumed_value = 10.4
  ) THEN
    RAISE EXCEPTION 'Quality release did not block the unreviewed 20 g over-recipe incorporation.';
  END IF;
END;
$test$;
SET LOCAL ROLE authenticated;
SELECT public.approve_production_intermediate_overconsumption(
  (SELECT id FROM public.production_order_items WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
  )),
  'Jefe de Producción aprobó 20 g extra incorporados tras revisar el pesaje.',
  'e1500000-0000-4000-8000-000000000067'
);
SAVEPOINT overconsumption_return_correction;
SELECT public.correct_approved_production_intermediate_overconsumption_as_returned_surplus(
  (SELECT id FROM public.production_order_items WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
  )),
  (SELECT id FROM public.production_order_product_lot_reservations WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
  )),
  'Corrección de prueba: los 20 g no se incorporaron; devolver al lote de origen.',
  'folio=QA-SIM-CORRECTION-01; lectura refrigerada conforme al registro de prueba',
  'e1500000-0000-4000-8000-000000000068'
);
SELECT public.correct_approved_production_intermediate_overconsumption_as_returned_surplus(
  (SELECT id FROM public.production_order_items WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
  )),
  (SELECT id FROM public.production_order_product_lot_reservations WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
  )),
  'Corrección de prueba: los 20 g no se incorporaron; devolver al lote de origen.',
  'folio=QA-SIM-CORRECTION-01; lectura refrigerada conforme al registro de prueba',
  'e1500000-0000-4000-8000-000000000068'
);
DO $test$
DECLARE
  order_id uuid;
  reservation_id uuid;
BEGIN
  SELECT production_order_id INTO order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062';
  SELECT id INTO reservation_id FROM public.production_order_product_lot_reservations
  WHERE production_order_id = order_id;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_id AND planned_quantity = 0.5
      AND consumed_quantity = 0.5
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = reservation_id AND reserved_quantity = 0.52
      AND consumed_quantity = 0.5 AND surplus_quantity = 0.02
      AND reserved_value = 10.4 AND consumed_value = 10 AND surplus_value = 0.4
      AND surplus_disposition = 'returned_to_source'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1620000-0000-4000-8000-000000000005'
      AND quantity = 0.05 AND remaining_value = 1
      AND expiration_date = CURRENT_DATE + 30
      AND approved_storage_condition = 'refrigerated'
  ) OR (
    SELECT count(*) FROM public.inventory_movements
    WHERE reference_type = 'production_intermediate_surplus_return'
      AND reference_id = reservation_id AND quantity = 0.02
  ) <> 1 OR (
    SELECT count(*) FROM public.production_intermediate_consumption_corrections
    WHERE production_order_id = order_id
      AND production_order_item_id = (
        SELECT id FROM public.production_order_items WHERE production_order_id = order_id
      ) AND returned_quantity = 0.02
      AND returned_value = 0.4
      AND original_lot_number = 'LFC-OVERCONSUMPTION-SOURCE'
      AND original_expiration_date = CURRENT_DATE + 30
  ) <> 1 OR (
    SELECT count(*) FROM public.production_intermediate_consumption_reviews
    WHERE production_order_id = order_id AND incorporated_quantity = 0.52
  ) <> 1 THEN
    RAISE EXCEPTION 'The approved but unincorporated 20 g were not corrected, audited, and returned idempotently.';
  END IF;
END;
$test$;
ROLLBACK TO SAVEPOINT overconsumption_return_correction;
SET LOCAL ROLE authenticated;
SELECT public.approve_production_intermediate_overconsumption(
  (SELECT id FROM public.production_order_items WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
  )),
  'Jefe de Producción aprobó 20 g extra incorporados tras revisar el pesaje.',
  'e1500000-0000-4000-8000-000000000067'
);
RESET ROLE;
UPDATE public.production_outputs SET quality_status = 'released'
WHERE production_order_id = (
  SELECT production_order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062'
);
DO $test$
DECLARE
  order_id uuid;
BEGIN
  SELECT production_order_id INTO order_id FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1500000-0000-4000-8000-000000000062';
  IF (SELECT count(*) FROM public.production_intermediate_consumption_reviews
      WHERE production_order_id = order_id AND recipe_quantity = 0.5
        AND incorporated_quantity = 0.52
        AND reviewed_by = 'e1100000-0000-4000-8000-000000000001') <> 1
    OR NOT EXISTS (SELECT 1 FROM public.production_outputs
      WHERE production_order_id = order_id AND quality_status = 'released') THEN
    RAISE EXCEPTION 'The reviewed over-recipe incorporation was not audited once before Quality release.';
  END IF;
END;
$test$;

ROLLBACK;
