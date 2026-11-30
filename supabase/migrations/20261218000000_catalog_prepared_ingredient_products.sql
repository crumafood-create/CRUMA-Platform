BEGIN;

ALTER TABLE public.raw_materials
  ADD COLUMN prepared_product_id uuid REFERENCES public.products(id) ON DELETE RESTRICT;

DO $prepared_family$
DECLARE
  v_category_id uuid;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.categories
    WHERE lower(name) IN ('materias primas', 'materia prima')
      AND is_active IS TRUE AND deleted_at IS NULL
  ) THEN
    INSERT INTO public.categories (slug, name, description, is_active)
    VALUES ('materias-primas', 'Materias Primas',
      'Productos semielaborados preparados en planta y materias primas del catálogo.', true)
    ON CONFLICT (slug) DO NOTHING;
  END IF;
  SELECT category.id INTO v_category_id
  FROM public.categories AS category
  WHERE lower(category.name) IN ('materias primas', 'materia prima')
    AND category.is_active IS TRUE AND category.deleted_at IS NULL
  ORDER BY CASE WHEN lower(category.name) = 'materias primas' THEN 0 ELSE 1 END,
    category.created_at, category.id
  LIMIT 1;
  IF v_category_id IS NULL THEN
    RAISE EXCEPTION 'The active raw-material product category is required to create prepared-ingredient products.';
  END IF;

  INSERT INTO public.product_families (category_id, slug, name, description, is_active)
  VALUES (v_category_id, 'ingredientes-preparados', 'Ingredientes preparados',
    'Semielaborados producidos en planta y sujetos a revisión de Calidad.', true)
  ON CONFLICT (slug) DO NOTHING;

  IF NOT EXISTS (
    SELECT 1 FROM public.product_families AS family
    WHERE family.slug = 'ingredientes-preparados'
      AND family.category_id = v_category_id
      AND family.is_active IS TRUE AND family.deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'The prepared-ingredient product family belongs to a different or inactive category.';
  END IF;
END;
$prepared_family$;

WITH prepared_codes(raw_code, product_code) AS (
  VALUES
    ('MP-PAL-QUESO-PARTY', 'PRD-PAL-QUESO-PARTY'),
    ('MP-PAL-QUESO-TRAD', 'PRD-PAL-QUESO-TRAD'),
    ('MP-QSO-RECORTE', 'PRD-QSO-RECORTE'),
    ('MP-QSO-RALLADO', 'PRD-QSO-RALLADO'),
    ('MP-JAM-RALLADO', 'PRD-JAM-RALLADO')
)
INSERT INTO public.products (
  category_id, family_id, unit_of_measure_id, slug, internal_code, name,
  description, status, is_active, min_stock
)
SELECT
  family.category_id,
  family.id,
  material.unit_of_measure_id,
  'prepared-' || material.slug,
  prepared_codes.product_code,
  material.name,
  coalesce(material.description, 'Ingrediente preparado por producción; lote sujeto a liberación de Calidad.'),
  'active', true, 0
FROM prepared_codes
JOIN public.raw_materials AS material ON material.internal_code = prepared_codes.raw_code
JOIN public.product_families AS family ON family.slug = 'ingredientes-preparados'
WHERE NOT EXISTS (
  SELECT 1 FROM public.products AS existing
  WHERE existing.internal_code = prepared_codes.product_code
     OR existing.slug = 'prepared-' || material.slug
);

DO $validate_prepared_products$
DECLARE
  mapping record;
  material public.raw_materials%ROWTYPE;
  product public.products%ROWTYPE;
BEGIN
  FOR mapping IN
    SELECT * FROM (VALUES
      ('MP-PAL-QUESO-PARTY', 'PRD-PAL-QUESO-PARTY'),
      ('MP-PAL-QUESO-TRAD', 'PRD-PAL-QUESO-TRAD'),
      ('MP-QSO-RECORTE', 'PRD-QSO-RECORTE'),
      ('MP-QSO-RALLADO', 'PRD-QSO-RALLADO'),
      ('MP-JAM-RALLADO', 'PRD-JAM-RALLADO')
    ) AS codes(raw_code, product_code)
  LOOP
    SELECT * INTO material FROM public.raw_materials WHERE internal_code = mapping.raw_code;
    IF NOT FOUND THEN CONTINUE; END IF;
    SELECT * INTO product FROM public.products WHERE internal_code = mapping.product_code;
    IF NOT FOUND OR product.unit_of_measure_id IS DISTINCT FROM material.unit_of_measure_id
       OR product.family_id IS DISTINCT FROM (
         SELECT id FROM public.product_families WHERE slug = 'ingredientes-preparados'
       ) THEN
      RAISE EXCEPTION 'Prepared product % is missing or conflicts with its unit/family.', mapping.product_code;
    END IF;
    UPDATE public.raw_materials
    SET prepared_product_id = product.id, updated_at = now()
    WHERE id = material.id;
  END LOOP;
END;
$validate_prepared_products$;

CREATE TABLE public.prepared_ingredient_product_lot_migrations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  raw_material_lot_id uuid NOT NULL UNIQUE REFERENCES public.raw_material_lots(id) ON DELETE RESTRICT,
  product_lot_id uuid NOT NULL UNIQUE REFERENCES public.product_lots(id) ON DELETE RESTRICT,
  quality_release_decision_id uuid NOT NULL REFERENCES public.quality_release_decisions(id) ON DELETE RESTRICT,
  transfer_type text NOT NULL CHECK (transfer_type IN ('backfill', 'quality_release')),
  transferred_quantity numeric(18,4) NOT NULL CHECK (transferred_quantity > 0),
  transferred_value numeric(18,4),
  transferred_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  transferred_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.prepared_ingredient_product_lot_migrations ENABLE ROW LEVEL SECURITY;
CREATE POLICY prepared_ingredient_product_lot_migrations_admin_read
  ON public.prepared_ingredient_product_lot_migrations FOR SELECT TO authenticated
  USING (public.is_admin(auth.uid()));
REVOKE ALL ON TABLE public.prepared_ingredient_product_lot_migrations FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.prepared_ingredient_product_lot_migrations TO authenticated;

CREATE TEMP TABLE prepared_lot_backfill ON COMMIT DROP AS
SELECT
  raw_lot.id AS raw_lot_id,
  raw_lot.raw_material_id,
  material.prepared_product_id AS product_id,
  raw_lot.lot_number,
  raw_lot.expiration_date,
  raw_lot.quantity,
  raw_lot.remaining_value,
  raw_lot.inventory_location_id,
  release.id AS quality_release_decision_id,
  release.approved_by AS transferred_by
FROM public.raw_material_lots AS raw_lot
JOIN public.raw_materials AS material ON material.id = raw_lot.raw_material_id
JOIN public.cheese_preparation_operations AS operation
  ON operation.output_lot_id = raw_lot.id OR operation.secondary_lot_id = raw_lot.id
JOIN LATERAL (
  SELECT decision.id, decision.approved_by
  FROM public.quality_release_decisions AS decision
  JOIN public.quality_inspections AS inspection ON inspection.id = decision.inspection_id
  WHERE decision.subject_type = 'raw_material_lot'
    AND decision.raw_material_lot_id = raw_lot.id
    AND decision.decision = 'release'
    AND inspection.status = 'passed'
  ORDER BY decision.approved_at DESC, decision.id DESC
  LIMIT 1
) AS release ON true
JOIN public.inventory_locations AS location ON location.id = raw_lot.inventory_location_id
WHERE material.prepared_product_id IS NOT NULL
  AND raw_lot.status = 'available'
  AND raw_lot.quantity > 0
  AND raw_lot.storage_condition = material.required_storage_condition
  AND material.required_storage_condition = 'refrigerated'
  AND material.default_storage_use = 'prepared_ingredient'
  AND location.location_use = 'prepared_ingredient'
  AND location.storage_condition = 'refrigerated'
  AND NOT EXISTS (
    SELECT 1 FROM public.production_order_items AS order_item
    JOIN public.production_orders AS production_order
      ON production_order.id = order_item.production_order_id
    WHERE order_item.raw_material_id = material.id
      AND production_order.production_status IN ('draft', 'released', 'in_progress')
      AND order_item.status <> 'completed'
  )
  AND NOT EXISTS (
    SELECT 1 FROM public.product_lots AS existing
    WHERE existing.product_id = material.prepared_product_id
      AND existing.lot_number = raw_lot.lot_number
  );

DO $validate_backfill_stock$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM prepared_lot_backfill AS source
    JOIN public.raw_materials AS material ON material.id = source.raw_material_id
    GROUP BY material.id, material.current_stock
    HAVING sum(source.quantity) > material.current_stock
  ) THEN
    RAISE EXCEPTION 'Prepared ingredient lot balances exceed their material stock; migration stopped without moving inventory.';
  END IF;
END;
$validate_backfill_stock$;

INSERT INTO public.product_lots (
  product_id, lot_number, expiration_date, quantity, initial_quantity,
  remaining_value, status, released_at, released_by
)
SELECT product_id, lot_number, expiration_date, quantity, quantity,
  remaining_value, 'available', now(), transferred_by
FROM prepared_lot_backfill;

UPDATE public.product_lots AS product_lot
SET inventory_location_id = source.inventory_location_id,
    location_name = location.name,
    updated_at = now()
FROM prepared_lot_backfill AS source
JOIN public.inventory_locations AS location ON location.id = source.inventory_location_id
WHERE product_lot.product_id = source.product_id
  AND product_lot.lot_number = source.lot_number
  AND product_lot.inventory_location_id IS NULL
  AND product_lot.production_output_id IS NULL;

INSERT INTO public.prepared_ingredient_product_lot_migrations (
  raw_material_lot_id, product_lot_id, quality_release_decision_id,
  transfer_type, transferred_quantity, transferred_value, transferred_by
)
SELECT source.raw_lot_id, product_lot.id, source.quality_release_decision_id,
  'backfill', source.quantity, source.remaining_value, source.transferred_by
FROM prepared_lot_backfill AS source
JOIN public.product_lots AS product_lot
  ON product_lot.product_id = source.product_id
  AND product_lot.lot_number = source.lot_number
  AND product_lot.production_output_id IS NULL;

WITH transfer_balances AS (
  SELECT transfer.id, raw_lot.raw_material_id, raw_lot.lot_number,
    transfer.transferred_quantity, transfer.transferred_by,
    material.current_stock AS starting_stock,
    sum(transfer.transferred_quantity) OVER (
      PARTITION BY raw_lot.raw_material_id
      ORDER BY raw_lot.id ROWS UNBOUNDED PRECEDING
    ) AS cumulative_quantity
  FROM public.prepared_ingredient_product_lot_migrations AS transfer
  JOIN public.raw_material_lots AS raw_lot ON raw_lot.id = transfer.raw_material_lot_id
  JOIN public.raw_materials AS material ON material.id = raw_lot.raw_material_id
  WHERE transfer.transfer_type = 'backfill'
)
INSERT INTO public.inventory_movements (
  item_type, item_id, movement_type, quantity, reference_type, reference_id,
  product_id, previous_stock, new_stock, notes, created_by
)
SELECT 'raw_material', balances.raw_material_id, 'exit', balances.transferred_quantity,
  'prepared_ingredient_product_migration', balances.id,
  NULL, balances.starting_stock - (balances.cumulative_quantity - balances.transferred_quantity),
  balances.starting_stock - balances.cumulative_quantity,
  'Traslado de ingrediente preparado a inventario de producto; lote ' || balances.lot_number,
  balances.transferred_by
FROM transfer_balances AS balances;

WITH product_stock AS (
  SELECT product.id AS product_id,
    coalesce((
      SELECT sum(CASE WHEN movement.movement_type = 'entry' THEN movement.quantity
                      WHEN movement.movement_type = 'exit' THEN -movement.quantity ELSE 0 END)
      FROM public.inventory_movements AS movement
      WHERE movement.product_id = product.id
    ), 0) AS starting_stock
  FROM public.products AS product
), transfer_balances AS (
  SELECT transfer.id, product_lot.product_id, product_lot.lot_number,
    transfer.transferred_quantity, transfer.transferred_by, stock.starting_stock,
    sum(transfer.transferred_quantity) OVER (
      PARTITION BY product_lot.product_id
      ORDER BY product_lot.id ROWS UNBOUNDED PRECEDING
    ) AS cumulative_quantity
  FROM public.prepared_ingredient_product_lot_migrations AS transfer
  JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
  JOIN product_stock AS stock ON stock.product_id = product_lot.product_id
  WHERE transfer.transfer_type = 'backfill'
)
INSERT INTO public.inventory_movements (
  item_type, item_id, movement_type, quantity, reference_type, reference_id,
  product_id, previous_stock, new_stock, notes, created_by
)
SELECT 'product', balances.product_id, 'entry', balances.transferred_quantity,
  'prepared_ingredient_product_migration', balances.id,
  balances.product_id,
  balances.starting_stock + (balances.cumulative_quantity - balances.transferred_quantity),
  balances.starting_stock + balances.cumulative_quantity,
  'Ingrediente preparado migrado a inventario de producto; lote ' || balances.lot_number,
  balances.transferred_by
FROM transfer_balances AS balances;

CREATE OR REPLACE VIEW public.inventory_stock AS
SELECT product_id,
  sum(CASE WHEN movement_type = 'entry' THEN quantity
           WHEN movement_type = 'exit' THEN -quantity ELSE 0 END) AS quantity
FROM public.inventory_movements
WHERE product_id IS NOT NULL
GROUP BY product_id;

UPDATE public.raw_material_lots AS raw_lot
SET quantity = 0, updated_at = now()
FROM prepared_lot_backfill AS source
WHERE raw_lot.id = source.raw_lot_id;

UPDATE public.raw_materials AS material
SET current_stock = material.current_stock - totals.quantity, updated_at = now()
FROM (
  SELECT raw_material_id, sum(quantity) AS quantity
  FROM prepared_lot_backfill GROUP BY raw_material_id
) AS totals
WHERE material.id = totals.raw_material_id;

CREATE OR REPLACE FUNCTION public.require_raw_material_reference_for_unprepared_material()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NEW.raw_material_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.raw_materials AS material
    WHERE material.id = NEW.raw_material_id
      AND material.prepared_product_id IS NOT NULL
  ) THEN
    IF TG_TABLE_NAME = 'recipe_items' THEN
      RAISE EXCEPTION 'Prepared ingredients must be referenced through their intermediate product.'
        USING ERRCODE = '23514';
    END IF;
    RAISE EXCEPTION 'Prepared ingredients are manufactured and cannot be purchased as raw materials.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.require_raw_material_reference_for_unprepared_material()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER recipe_items_require_raw_material_not_prepared
  BEFORE INSERT OR UPDATE OF raw_material_id ON public.recipe_items
  FOR EACH ROW EXECUTE FUNCTION public.require_raw_material_reference_for_unprepared_material();
CREATE TRIGGER purchase_order_items_require_raw_material_not_prepared
  BEFORE INSERT OR UPDATE OF raw_material_id ON public.purchase_order_items
  FOR EACH ROW EXECUTE FUNCTION public.require_raw_material_reference_for_unprepared_material();

UPDATE public.recipe_items AS item
SET product_id = material.prepared_product_id,
    raw_material_id = NULL
FROM public.raw_materials AS material
WHERE item.raw_material_id = material.id
  AND material.prepared_product_id IS NOT NULL;

COMMIT;
