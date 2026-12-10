DO $test$
DECLARE
  order_id uuid;
BEGIN
  SELECT production_order_id INTO order_id
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008';

  RAISE NOTICE 'reservation: %', (
    SELECT row_to_json(reservation)
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.id = 'e1900000-0000-4000-8000-000000000001'
  );
  RAISE NOTICE 'returned lot: %', (
    SELECT row_to_json(lot) FROM public.product_lots AS lot
    WHERE lot.id = 'e1880000-0000-4000-8000-000000000003'
  );
  RAISE NOTICE 'cost: %', (
    SELECT row_to_json(cost) FROM public.production_costs AS cost
    WHERE cost.production_order_id = order_id
  );
  RAISE NOTICE 'settlement operation: %', (
    SELECT row_to_json(operation) FROM public.production_cost_settlement_operations AS operation
    WHERE operation.production_order_id = order_id
      AND operation.idempotency_key = 'e1860000-0000-4000-8000-000000000010'
  );
  RAISE NOTICE 'return movement count: %', (
    SELECT count(*) FROM public.inventory_movements
    WHERE reference_type = 'production_intermediate_surplus_return'
      AND reference_id IN (
        SELECT id FROM public.production_order_product_lot_reservations
        WHERE production_order_id = order_id
          AND surplus_disposition = 'returned_to_source'
      )
      AND movement_type = 'entry' AND quantity = 0.02
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_product_lot_reservations
    WHERE id = 'e1900000-0000-4000-8000-000000000001'
      AND surplus_disposition = 'returned_to_source'
      AND consumed_value = 0 AND surplus_value = 0.2
      AND surplus_destination_product_lot_id = 'e1880000-0000-4000-8000-000000000003'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.product_lots
    WHERE id = 'e1880000-0000-4000-8000-000000000003'
      AND quantity = 0.02 AND remaining_value = 0.2 AND status = 'available'
      AND expiration_date = CURRENT_DATE + 14
  ) OR NOT EXISTS (
    SELECT 1 FROM public.production_costs
    WHERE production_order_id = order_id AND material_cost = 5
      AND total_cost = 5 AND unit_cost = 10
  ) OR (
    SELECT count(*) FROM public.production_cost_settlement_operations
    WHERE production_order_id = order_id
      AND idempotency_key = 'e1860000-0000-4000-8000-000000000010'
      AND material_cost = 5 AND total_cost = 5
  ) <> 1 OR (
    SELECT count(*) FROM public.inventory_movements
    WHERE reference_type = 'production_intermediate_surplus_return'
      AND reference_id IN (
        SELECT id FROM public.production_order_product_lot_reservations
        WHERE production_order_id = order_id
          AND surplus_disposition = 'returned_to_source'
      )
      AND movement_type = 'entry' AND quantity = 0.02
  ) <> 2 THEN
    RAISE EXCEPTION
      'Concurrent return and settlement must return the lot once and settle only the $5 consumed value.';
  END IF;
END;
$test$;
