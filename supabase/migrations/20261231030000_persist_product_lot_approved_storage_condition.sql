-- Persist the storage condition evidenced at release on each new product lot.
-- Existing lots remain NULL: their historical approved condition is not inferred
-- from the current physical location.
BEGIN;

ALTER TABLE public.product_lots
  ADD COLUMN approved_storage_condition text,
  ADD CONSTRAINT product_lots_approved_storage_condition_check
    CHECK (approved_storage_condition IS NULL OR approved_storage_condition IN (
      'dry', 'refrigerated', 'frozen'
    ));

COMMENT ON COLUMN public.product_lots.approved_storage_condition IS
  'Condition explicitly approved for this lot, captured from its classified release destination. NULL on historical lots whose condition cannot be established from evidence.';

CREATE OR REPLACE FUNCTION public.capture_product_lot_approved_storage_condition()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  location_row public.inventory_locations%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.inventory_location_id IS NULL THEN
      IF NEW.approved_storage_condition IS NOT NULL THEN
        RAISE EXCEPTION 'La condición aprobada requiere un destino físico clasificado.'
          USING ERRCODE = '23514';
      END IF;
      RETURN NEW;
    END IF;

    SELECT * INTO location_row
    FROM public.inventory_locations AS location
    WHERE location.id = NEW.inventory_location_id
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'No existe la ubicación física del lote.'
        USING ERRCODE = '23503';
    END IF;

    IF NEW.approved_storage_condition IS NOT NULL THEN
      IF location_row.is_active IS DISTINCT FROM true
        OR location_row.deleted_at IS NOT NULL
        OR location_row.storage_condition IS DISTINCT FROM NEW.approved_storage_condition THEN
        RAISE EXCEPTION 'La condición aprobada del lote no coincide con su destino clasificado.'
          USING ERRCODE = '23514';
      END IF;
    ELSIF location_row.is_active IS TRUE
      AND location_row.deleted_at IS NULL
      AND location_row.storage_condition IS NOT NULL THEN
      NEW.approved_storage_condition := location_row.storage_condition;
    END IF;
    RETURN NEW;
  END IF;

  IF OLD.approved_storage_condition IS NOT NULL
    AND NEW.approved_storage_condition IS DISTINCT FROM OLD.approved_storage_condition THEN
    RAISE EXCEPTION 'La condición aprobada del lote es inmutable.'
      USING ERRCODE = '23514';
  END IF;

  IF OLD.approved_storage_condition IS NULL
    AND NEW.approved_storage_condition IS NOT NULL THEN
    IF NEW.inventory_location_id IS NULL THEN
      RAISE EXCEPTION 'La condición aprobada requiere una ubicación física.'
        USING ERRCODE = '23514';
    END IF;
    SELECT * INTO location_row
    FROM public.inventory_locations AS location
    WHERE location.id = NEW.inventory_location_id
    FOR SHARE;
    IF NOT FOUND
      OR location_row.is_active IS DISTINCT FROM true
      OR location_row.deleted_at IS NOT NULL
      OR location_row.storage_condition IS DISTINCT FROM NEW.approved_storage_condition THEN
      RAISE EXCEPTION 'La ubicación no coincide con la condición aprobada del lote.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  -- Do not derive a condition for a legacy NULL lot during a transfer.
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.capture_product_lot_approved_storage_condition()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER capture_product_lot_approved_storage_condition
BEFORE INSERT OR UPDATE OF inventory_location_id, approved_storage_condition
ON public.product_lots
FOR EACH ROW
EXECUTE FUNCTION public.capture_product_lot_approved_storage_condition();

-- The earlier prepared-ingredient writer inserts before assigning its location.
-- Wrap it so its explicit quality-release condition is persisted on the new lot.
CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated, service_role;
ALTER FUNCTION public.release_prepared_ingredient_quality_lot(uuid, text, uuid, date, text)
  RENAME TO release_prepared_quality_lot_legacy;
ALTER FUNCTION public.release_prepared_quality_lot_legacy(uuid, text, uuid, date, text)
  SET SCHEMA app_private;
REVOKE ALL ON FUNCTION app_private.release_prepared_quality_lot_legacy(uuid, text, uuid, date, text)
  FROM PUBLIC, anon, authenticated, service_role;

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
  decision_id uuid;
  product_lot_id uuid;
BEGIN
  IF p_storage_condition IS NULL OR p_storage_condition NOT IN ('dry', 'refrigerated') THEN
    RAISE EXCEPTION 'Calidad debe indicar una condición seca o refrigerada.'
      USING ERRCODE = '22023';
  END IF;

  decision_id := app_private.release_prepared_quality_lot_legacy(
    p_inspection_id, p_storage_condition, p_inventory_location_id,
    p_expiration_date, p_reason
  );

  SELECT migration.product_lot_id INTO product_lot_id
  FROM public.prepared_ingredient_product_lot_migrations AS migration
  WHERE migration.quality_release_decision_id = decision_id
  FOR SHARE;
  IF product_lot_id IS NULL THEN
    RAISE EXCEPTION 'No se encontró el lote de producto de la liberación de Calidad.'
      USING ERRCODE = '23514';
  END IF;

  UPDATE public.product_lots
  SET approved_storage_condition = p_storage_condition
  WHERE id = product_lot_id;
  RETURN decision_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.release_prepared_ingredient_quality_lot(uuid, text, uuid, date, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.release_prepared_ingredient_quality_lot(uuid, text, uuid, date, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.validate_returned_intermediate_surplus_location()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  source_lot public.product_lots%ROWTYPE;
  product_row public.products%ROWTYPE;
  location_row public.inventory_locations%ROWTYPE;
  family_row public.product_families%ROWTYPE;
BEGIN
  IF NEW.surplus_disposition IS DISTINCT FROM 'returned_to_source'
    OR OLD.surplus_disposition IS NOT DISTINCT FROM 'returned_to_source' THEN
    RETURN NEW;
  END IF;

  SELECT * INTO source_lot
  FROM public.product_lots AS lot
  WHERE lot.id = NEW.product_lot_id
  FOR UPDATE;
  IF NOT FOUND OR source_lot.inventory_location_id IS NULL THEN
    RAISE EXCEPTION 'El lote de origen no tiene una ubicación física compatible para recibir el sobrante.'
      USING ERRCODE = '23514';
  END IF;
  IF source_lot.approved_storage_condition IS NULL
    OR source_lot.approved_storage_condition NOT IN ('dry', 'refrigerated') THEN
    RAISE EXCEPTION 'El lote no conserva evidencia de su condición aprobada; el sobrante permanece apartado.'
      USING ERRCODE = '23514';
  END IF;

  SELECT * INTO product_row
  FROM public.products AS product
  WHERE product.id = source_lot.product_id
  FOR SHARE;
  SELECT * INTO family_row
  FROM public.product_families AS family
  WHERE family.id = product_row.family_id
  FOR SHARE;
  IF NOT FOUND OR family_row.slug IS DISTINCT FROM 'ingredientes-preparados'
    OR family_row.is_active IS DISTINCT FROM true
    OR family_row.deleted_at IS NOT NULL THEN
    RAISE EXCEPTION 'El producto del lote no está clasificado como ingrediente preparado.'
      USING ERRCODE = '23514';
  END IF;

  SELECT * INTO location_row
  FROM public.inventory_locations AS location
  WHERE location.id = source_lot.inventory_location_id
  FOR SHARE;
  IF NOT FOUND OR location_row.is_active IS DISTINCT FROM true
    OR location_row.deleted_at IS NOT NULL
    OR location_row.location_use IS DISTINCT FROM 'prepared_ingredient'
    OR location_row.storage_condition IS DISTINCT FROM source_lot.approved_storage_condition THEN
    RAISE EXCEPTION 'La ubicación no coincide con la condición aprobada del lote; el sobrante permanece apartado.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.validate_returned_intermediate_surplus_location()
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
