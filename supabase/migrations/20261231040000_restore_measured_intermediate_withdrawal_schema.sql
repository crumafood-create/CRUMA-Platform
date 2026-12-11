BEGIN;

-- The development database records 20261226000000 as applied, but the
-- reservation columns and FEFO view are missing. Restore those artifacts
-- without changing historical reservation dispositions or lot balances.
ALTER TABLE public.production_order_product_lot_reservations
  ADD COLUMN IF NOT EXISTS withdrawal_status text NOT NULL DEFAULT 'withdrawn',
  ADD COLUMN IF NOT EXISTS physical_withdrawal_idempotency_key uuid,
  ADD COLUMN IF NOT EXISTS physically_withdrawn_at timestamptz,
  ADD COLUMN IF NOT EXISTS physically_withdrawn_by uuid
    REFERENCES public.profiles(id) ON DELETE RESTRICT;

UPDATE public.production_order_product_lot_reservations
SET withdrawal_status = 'withdrawn'
WHERE withdrawal_status IS NULL;

ALTER TABLE public.production_order_product_lot_reservations
  ALTER COLUMN withdrawal_status SET DEFAULT 'withdrawn',
  ALTER COLUMN withdrawal_status SET NOT NULL;

DO $migration$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.production_order_product_lot_reservations'::regclass
      AND conname = 'production_order_product_lot_reservations_withdrawal_status_check'
  ) THEN
    ALTER TABLE public.production_order_product_lot_reservations
      ADD CONSTRAINT production_order_product_lot_reservations_withdrawal_status_check
      CHECK (withdrawal_status IN ('reserved', 'withdrawn'));
  END IF;
END;
$migration$;

CREATE OR REPLACE FUNCTION public.require_prepared_product_physical_withdrawal_confirmation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  ingredient_family_slug text;
BEGIN
  SELECT family.slug INTO ingredient_family_slug
  FROM public.production_order_items AS item
  JOIN public.products AS product ON product.id = item.product_id
  LEFT JOIN public.product_families AS family ON family.id = product.family_id
  WHERE item.id = NEW.production_order_item_id;

  IF ingredient_family_slug = 'ingredientes-preparados'
    AND NEW.withdrawal_status IS DISTINCT FROM 'reserved' THEN
    RAISE EXCEPTION 'Confirma el retiro físico del producto preparado antes de marcarlo como retirado.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS production_order_prepared_product_requires_withdrawal_confirmation
  ON public.production_order_product_lot_reservations;
CREATE TRIGGER production_order_prepared_product_requires_withdrawal_confirmation
  BEFORE INSERT ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.require_prepared_product_physical_withdrawal_confirmation();
REVOKE ALL ON FUNCTION public.require_prepared_product_physical_withdrawal_confirmation()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE VIEW public.inventory_product_lots_available_fefo
WITH (security_invoker = true) AS
SELECT lot.id,
  lot.product_id,
  lot.lot_number,
  greatest(lot.quantity - coalesce(reservation.reserved_quantity, 0), 0)::numeric(18,4) AS quantity,
  lot.quantity AS physical_quantity,
  lot.expiration_date,
  location.name AS location_name,
  lot.remaining_value
FROM public.product_lots AS lot
LEFT JOIN public.inventory_locations AS location ON location.id = lot.inventory_location_id
LEFT JOIN LATERAL (
  SELECT sum(active.reserved_quantity) AS reserved_quantity,
    sum(active.reserved_value) AS reserved_value
  FROM public.production_order_product_lot_reservations AS active
  WHERE active.product_lot_id = lot.id
    AND active.withdrawal_status = 'reserved'
) AS reservation ON true
WHERE lot.status = 'available'
  AND (lot.expiration_date IS NULL OR lot.expiration_date >= CURRENT_DATE)
  AND public.prepared_product_lot_has_quality_release(lot.id, lot.product_id)
  AND lot.quantity > coalesce(reservation.reserved_quantity, 0);
GRANT SELECT ON public.inventory_product_lots_available_fefo TO authenticated;

CREATE OR REPLACE FUNCTION public.require_physical_intermediate_withdrawal_before_close()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.consumed_quantity IS NULL AND NEW.consumed_quantity IS NOT NULL
    AND OLD.withdrawal_status IS DISTINCT FROM 'withdrawn' THEN
    RAISE EXCEPTION 'Confirma el retiro físico de todos los lotes antes de cerrar la orden.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS production_order_product_lot_requires_physical_withdrawal
  ON public.production_order_product_lot_reservations;
CREATE TRIGGER production_order_product_lot_requires_physical_withdrawal
  BEFORE UPDATE OF consumed_quantity, surplus_quantity
  ON public.production_order_product_lot_reservations
  FOR EACH ROW EXECUTE FUNCTION public.require_physical_intermediate_withdrawal_before_close();
REVOKE ALL ON FUNCTION public.require_physical_intermediate_withdrawal_before_close()
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
