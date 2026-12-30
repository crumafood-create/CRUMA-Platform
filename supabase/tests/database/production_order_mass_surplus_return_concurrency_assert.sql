DO $test$
DECLARE
  reservation_id uuid;
BEGIN
  SELECT id INTO reservation_id
  FROM public.production_order_product_lot_reservations
  WHERE production_order_id = (
    SELECT production_order_id FROM public.production_order_lifecycle_operations
    WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1880000-0000-4000-8000-000000000002'
      AND initial_quantity = 0.52 AND quantity = 0.02
      AND remaining_value = 0.2
      AND expiration_date = CURRENT_DATE + 14
      AND status = 'available'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = reservation_id
      AND surplus_quantity = 0.02 AND surplus_value = 0.2
      AND surplus_disposition = 'returned_to_source'
      AND surplus_destination_product_lot_id = 'e1880000-0000-4000-8000-000000000002'
      AND surplus_disposition_reason = 'folio=QA-RACE-A; fecha=2026-12-09; lectura=4 C; rango=2-5 C'
  ) OR (
    SELECT count(*) FROM public.inventory_movements
    WHERE reference_type = 'production_intermediate_surplus_return'
      AND reference_id = reservation_id
      AND movement_type = 'entry' AND quantity = 0.02
  ) <> 1 THEN
    RAISE EXCEPTION 'Concurrent decisions returned the same surplus more than once or changed the source expiry.';
  END IF;
END;
$test$;
