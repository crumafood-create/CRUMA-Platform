BEGIN;

CREATE TABLE public.product_lot_location_transfer_operations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key uuid NOT NULL UNIQUE,
  product_lot_id uuid NOT NULL REFERENCES public.product_lots(id) ON DELETE RESTRICT,
  source_location_id uuid NOT NULL REFERENCES public.inventory_locations(id) ON DELETE RESTRICT,
  destination_location_id uuid NOT NULL REFERENCES public.inventory_locations(id) ON DELETE RESTRICT,
  quantity numeric(18,4) NOT NULL CHECK (quantity > 0),
  remaining_value numeric(18,4),
  storage_condition text NOT NULL CHECK (storage_condition IN ('dry', 'refrigerated', 'frozen')),
  reason text NOT NULL CHECK (NULLIF(btrim(reason), '') IS NOT NULL AND length(btrim(reason)) <= 500),
  transferred_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  transferred_at timestamptz NOT NULL DEFAULT now(),
  CHECK (source_location_id <> destination_location_id)
);

ALTER TABLE public.product_lot_location_transfer_operations ENABLE ROW LEVEL SECURITY;
CREATE POLICY product_lot_location_transfer_operations_admin_read
  ON public.product_lot_location_transfer_operations FOR SELECT TO authenticated
  USING (public.is_admin(auth.uid()));
REVOKE ALL ON TABLE public.product_lot_location_transfer_operations FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.product_lot_location_transfer_operations TO authenticated;

CREATE OR REPLACE FUNCTION public.transfer_intermediate_product_lot_location(
  p_lot_id uuid,
  p_destination_location_id uuid,
  p_reason text,
  p_idempotency_key uuid
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  source_location public.inventory_locations%ROWTYPE;
  destination_location public.inventory_locations%ROWTYPE;
  existing_operation public.product_lot_location_transfer_operations%ROWTYPE;
  transfer_operation_id uuid;
  expected_use text;
BEGIN
  IF NOT coalesce(public.is_admin(auth.uid()), false) THEN
    RAISE EXCEPTION 'Only an administrator may transfer product lots.' USING ERRCODE = '42501';
  END IF;
  IF p_lot_id IS NULL OR p_destination_location_id IS NULL
     OR p_idempotency_key IS NULL OR nullif(btrim(p_reason), '') IS NULL
     OR length(btrim(p_reason)) > 500 THEN
    RAISE EXCEPTION 'Lot, destination, reason and idempotency key are required.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_idempotency_key::text, 0));
  SELECT * INTO existing_operation
  FROM public.product_lot_location_transfer_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.product_lot_id = p_lot_id
       AND existing_operation.destination_location_id = p_destination_location_id
       AND existing_operation.reason = btrim(p_reason) THEN
      RETURN existing_operation.id;
    END IF;
    RAISE EXCEPTION 'The idempotency key was already used for a different transfer.' USING ERRCODE = '23505';
  END IF;

  SELECT * INTO lot
  FROM public.product_lots
  WHERE id = p_lot_id
  FOR UPDATE;
  IF NOT FOUND OR lot.quantity <= 0 OR lot.status <> 'available'
     OR (lot.expiration_date IS NOT NULL AND lot.expiration_date < CURRENT_DATE) THEN
    RAISE EXCEPTION 'Only a non-expired available product lot with balance can be transferred.' USING ERRCODE = '23514';
  END IF;

  SELECT CASE
    WHEN EXISTS (
      SELECT 1 FROM public.products AS product
      JOIN public.product_families AS family ON family.id = product.family_id
      WHERE product.id = lot.product_id
        AND family.slug = 'ingredientes-preparados'
        AND family.is_active IS TRUE AND family.deleted_at IS NULL
    ) OR EXISTS (
      SELECT 1 FROM public.recipe_items AS item WHERE item.product_id = lot.product_id
    ) THEN 'prepared_ingredient'
    ELSE 'finished_product'
  END INTO expected_use;

  PERFORM 1
  FROM public.inventory_locations AS location
  WHERE location.id IN (lot.inventory_location_id, p_destination_location_id)
  ORDER BY location.id
  FOR SHARE;

  SELECT * INTO source_location
  FROM public.inventory_locations
  WHERE id = lot.inventory_location_id AND is_active AND deleted_at IS NULL;
  SELECT * INTO destination_location
  FROM public.inventory_locations
  WHERE id = p_destination_location_id AND is_active AND deleted_at IS NULL;

  IF NOT FOUND OR source_location.id IS NULL OR destination_location.id = source_location.id
     OR source_location.location_use IS DISTINCT FROM expected_use
     OR source_location.storage_condition IS NULL
     OR (expected_use = 'prepared_ingredient' AND source_location.storage_condition <> 'refrigerated')
     OR destination_location.location_use IS DISTINCT FROM expected_use
     OR destination_location.storage_condition IS DISTINCT FROM source_location.storage_condition THEN
    RAISE EXCEPTION 'Source and destination must be distinct active locations compatible with the product and its current condition.' USING ERRCODE = '23514';
  END IF;

  UPDATE public.product_lots
  SET inventory_location_id = destination_location.id,
      location_name = destination_location.name,
      updated_at = now()
  WHERE id = lot.id;

  INSERT INTO public.product_lot_location_transfer_operations (
    idempotency_key, product_lot_id, source_location_id, destination_location_id,
    quantity, remaining_value, storage_condition, reason, transferred_by
  ) VALUES (
    p_idempotency_key, lot.id, source_location.id, destination_location.id,
    lot.quantity, lot.remaining_value, source_location.storage_condition, btrim(p_reason), auth.uid()
  ) RETURNING id INTO transfer_operation_id;

  RETURN transfer_operation_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.transfer_intermediate_product_lot_location(uuid, uuid, text, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.transfer_intermediate_product_lot_location(uuid, uuid, text, uuid)
  TO authenticated;

COMMIT;
