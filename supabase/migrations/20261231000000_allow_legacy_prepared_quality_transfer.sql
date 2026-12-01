BEGIN;

-- A historical Quality release transfers its quarantined raw-lot bridge into a
-- prepared product lot. Keep the bridge quantity immutable except for the
-- exact, passed Quality decision and matching product-lot transfer recorded
-- by release_prepared_ingredient_quality_lot.
CREATE OR REPLACE FUNCTION public.guard_raw_material_lot_quantity()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  IF OLD.status = 'quarantine' AND NEW.quantity = 0 THEN
    RAISE NOTICE 'quality transfer diagnostic: old %, new %, candidates %',
      jsonb_build_object(
        'id', OLD.id, 'raw_material_id', OLD.raw_material_id, 'status', OLD.status,
        'quantity', OLD.quantity, 'value', OLD.remaining_value,
        'new_status', NEW.status, 'new_quantity', NEW.quantity,
        'condition', NEW.storage_condition, 'expiration', NEW.expiration_date,
        'location', NEW.inventory_location_id
      ),
      jsonb_build_object('remaining_value', NEW.remaining_value),
      coalesce((
        SELECT jsonb_agg(jsonb_build_object(
          'transfer_type', transfer.transfer_type,
          'decision_id', transfer.quality_release_decision_id,
          'quantity', transfer.transferred_quantity, 'value', transfer.transferred_value,
          'product_id', product_lot.product_id, 'product_quantity', product_lot.quantity,
          'product_value', product_lot.remaining_value, 'product_status', product_lot.status,
          'product_expiration', product_lot.expiration_date, 'product_location', product_lot.inventory_location_id,
          'decision', decision.decision, 'subject', decision.subject_type,
          'decision_lot', decision.raw_material_lot_id, 'inspection_status', inspection.status,
          'release_match', (
            transfer.transferred_quantity = OLD.quantity
            AND transfer.transferred_value IS NOT DISTINCT FROM OLD.remaining_value
            AND product_lot.product_id = material.prepared_product_id
            AND product_lot.quantity = OLD.quantity
            AND product_lot.remaining_value IS NOT DISTINCT FROM OLD.remaining_value
            AND product_lot.status = 'available'
            AND product_lot.expiration_date = NEW.expiration_date
            AND product_lot.inventory_location_id = NEW.inventory_location_id
            AND transfer.transfer_type = 'quality_release'
            AND transfer.quality_release_decision_id IS NOT NULL
            AND decision.subject_type = 'raw_material_lot'
            AND decision.raw_material_lot_id = OLD.id
            AND decision.decision = 'release'
            AND inspection.status = 'passed'
          )
        ))
        FROM public.prepared_ingredient_product_lot_migrations AS transfer
        LEFT JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
        LEFT JOIN public.quality_release_decisions AS decision ON decision.id = transfer.quality_release_decision_id
        LEFT JOIN public.quality_inspections AS inspection ON inspection.id = decision.inspection_id
        LEFT JOIN public.raw_materials AS material ON material.id = OLD.raw_material_id
        WHERE transfer.raw_material_lot_id = OLD.id
      ), '[]'::jsonb);
  END IF;

  IF OLD.status <> 'available'
     AND NEW.quantity IS DISTINCT FROM OLD.quantity
     AND NOT (
       OLD.status = 'quarantine'
       AND NEW.quantity = 0
       AND NEW.storage_condition = 'refrigerated'
       AND EXISTS (
         SELECT 1
         FROM public.prepared_ingredient_product_lot_migrations AS transfer
         JOIN public.product_lots AS product_lot
           ON product_lot.id = transfer.product_lot_id
         JOIN public.raw_materials AS material
           ON material.id = OLD.raw_material_id
         WHERE transfer.raw_material_lot_id = OLD.id
           AND transfer.transferred_quantity = OLD.quantity
           AND transfer.transferred_value IS NOT DISTINCT FROM OLD.remaining_value
           AND product_lot.product_id = material.prepared_product_id
           AND product_lot.quantity = OLD.quantity
           AND product_lot.remaining_value IS NOT DISTINCT FROM OLD.remaining_value
           AND product_lot.status = 'available'
           AND product_lot.expiration_date = NEW.expiration_date
           AND product_lot.inventory_location_id = NEW.inventory_location_id
           AND (
             (
               transfer.transfer_type = 'direct_preparation'
               AND transfer.quality_release_decision_id IS NULL
               AND NEW.remaining_value = 0
             )
             OR (
               transfer.transfer_type = 'quality_release'
               AND transfer.quality_release_decision_id IS NOT NULL
               AND NEW.remaining_value IS NOT DISTINCT FROM OLD.remaining_value
               AND EXISTS (
                 SELECT 1
                 FROM public.quality_release_decisions AS decision
                 JOIN public.quality_inspections AS inspection
                   ON inspection.id = decision.inspection_id
                 WHERE decision.id = transfer.quality_release_decision_id
                   AND decision.subject_type = 'raw_material_lot'
                   AND decision.raw_material_lot_id = OLD.id
                   AND decision.decision = 'release'
                   AND inspection.status = 'passed'
               )
             )
           )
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
