BEGIN;

CREATE OR REPLACE FUNCTION public.guard_raw_material_lot_quantity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.status <> 'available'
     AND NEW.quantity IS DISTINCT FROM OLD.quantity
     AND NOT (
       OLD.status = 'quarantine'
       AND NEW.quantity = 0
       AND NEW.remaining_value = 0
       AND NEW.storage_condition = 'refrigerated'
       AND EXISTS (
         SELECT 1
         FROM public.prepared_ingredient_product_lot_migrations AS transfer
         JOIN public.product_lots AS product_lot
           ON product_lot.id = transfer.product_lot_id
         JOIN public.raw_materials AS material
           ON material.id = OLD.raw_material_id
         WHERE transfer.raw_material_lot_id = OLD.id
           AND transfer.transfer_type = 'direct_preparation'
           AND transfer.quality_release_decision_id IS NULL
           AND transfer.transferred_quantity = OLD.quantity
           AND transfer.transferred_value IS NOT DISTINCT FROM OLD.remaining_value
           AND product_lot.product_id = material.prepared_product_id
           AND product_lot.quantity = OLD.quantity
           AND product_lot.remaining_value IS NOT DISTINCT FROM OLD.remaining_value
           AND product_lot.status = 'available'
           AND product_lot.expiration_date = NEW.expiration_date
           AND product_lot.inventory_location_id = NEW.inventory_location_id
       )
     )
  THEN
    RAISE EXCEPTION 'Quarantined raw material lot quantity cannot be changed.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.guard_raw_material_lot_quantity()
  FROM PUBLIC, anon, authenticated;

COMMIT;
