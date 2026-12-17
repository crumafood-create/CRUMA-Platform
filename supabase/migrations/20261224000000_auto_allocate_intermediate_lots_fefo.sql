CREATE OR REPLACE FUNCTION public.start_production_order_with_mass_lot_reservations(
  p_production_order_id uuid,
  p_lot_allocations jsonb,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  item_row public.production_order_items%ROWTYPE;
  lot_row public.product_lots%ROWTYPE;
  existing_operation public.production_order_lifecycle_operations%ROWTYPE;
  pending_quantity numeric(18,4);
  allocated_quantity numeric(18,4);
  allocation_count integer := 0;
  product_count integer := 0;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production order start requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Production order and idempotency key are required.'
      USING ERRCODE = '22023';
  END IF;
  IF p_lot_allocations IS NULL
     OR jsonb_typeof(p_lot_allocations) IS DISTINCT FROM 'array'
     OR jsonb_array_length(p_lot_allocations) <> 0 THEN
    RAISE EXCEPTION 'Las cantidades por lote se asignan automáticamente.'
      USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );

  SELECT * INTO existing_operation
  FROM public.production_order_lifecycle_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.production_order_id IS DISTINCT FROM p_production_order_id
       OR existing_operation.operation IS DISTINCT FROM 'start' THEN
      RAISE EXCEPTION 'Idempotency key was reused with different data.'
        USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;

  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002';
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'released' THEN
    RAISE EXCEPTION 'Only released production orders can reserve intermediate lots.'
      USING ERRCODE = '23514';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id = order_row.id
      AND product_id IS NOT NULL
    GROUP BY product_id
    HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Use one recipe line per intermediate product.'
      USING ERRCODE = '23514';
  END IF;

  PERFORM item.id
  FROM public.production_order_items AS item
  WHERE item.production_order_id = order_row.id
    AND item.product_id IS NOT NULL
  ORDER BY item.product_id, item.id
  FOR UPDATE OF item;

  IF NOT EXISTS (
    SELECT 1
    FROM public.production_order_items
    WHERE production_order_id = order_row.id
      AND product_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'This order does not require an intermediate product lot.'
      USING ERRCODE = '23514';
  END IF;

  -- Lock every valued candidate in a stable order before sorting by live balance.
  -- This makes concurrent starts wait, then recalculate FEFO from committed balances.
  PERFORM lot.id
  FROM public.product_lots AS lot
  WHERE lot.product_id IN (
      SELECT item.product_id
      FROM public.production_order_items AS item
      WHERE item.production_order_id = order_row.id
        AND item.product_id IS NOT NULL
    )
    AND lot.status = 'available'
    AND lot.quantity > 0
    AND lot.remaining_value IS NOT NULL
    AND (lot.expiration_date IS NULL OR lot.expiration_date >= CURRENT_DATE)
    AND public.prepared_product_lot_has_quality_release(lot.id, lot.product_id)
  ORDER BY lot.product_id, lot.id
  FOR UPDATE OF lot;

  FOR item_row IN
    SELECT *
    FROM public.production_order_items AS item
    WHERE item.production_order_id = order_row.id
      AND item.product_id IS NOT NULL
    ORDER BY item.product_id
  LOOP
    pending_quantity := round(
      greatest(item_row.planned_quantity - coalesce(item_row.consumed_quantity, 0), 0),
      4
    );
    IF pending_quantity <= 0 THEN
      CONTINUE;
    END IF;
    product_count := product_count + 1;

    FOR lot_row IN
      SELECT lot.*
      FROM public.product_lots AS lot
      WHERE lot.product_id = item_row.product_id
        AND lot.status = 'available'
        AND lot.quantity > 0
        AND lot.remaining_value IS NOT NULL
        AND (lot.expiration_date IS NULL OR lot.expiration_date >= CURRENT_DATE)
        AND public.prepared_product_lot_has_quality_release(lot.id, lot.product_id)
      ORDER BY lot.expiration_date NULLS LAST,
        lot.quantity ASC,
        lot.lot_number ASC,
        lot.id ASC
      FOR UPDATE OF lot
    LOOP
      EXIT WHEN pending_quantity <= 0;
      allocated_quantity := least(lot_row.quantity, pending_quantity);
      IF allocated_quantity <= 0 THEN
        CONTINUE;
      END IF;

      UPDATE public.product_lots
      SET quantity = lot_row.quantity - allocated_quantity,
          status = CASE WHEN lot_row.quantity = allocated_quantity THEN 'depleted' ELSE lot_row.status END,
          updated_at = now()
      WHERE id = lot_row.id;

      INSERT INTO public.production_order_product_lot_reservations (
        production_order_id,
        production_order_item_id,
        product_lot_id,
        reserved_quantity,
        created_by
      ) VALUES (
        order_row.id,
        item_row.id,
        lot_row.id,
        allocated_quantity,
        auth.uid()
      );

      pending_quantity := round(pending_quantity - allocated_quantity, 4);
      allocation_count := allocation_count + 1;
    END LOOP;

    IF pending_quantity > 0 THEN
      RAISE EXCEPTION
        'Saldo costeado insuficiente para el producto intermedio %. Faltan % unidades base.',
        item_row.product_id,
        pending_quantity
        USING ERRCODE = '23514';
    END IF;
  END LOOP;

  IF product_count = 0 OR allocation_count = 0 THEN
    RAISE EXCEPTION 'La orden no tiene cantidades pendientes de producto intermedio.'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.transition_production_order_lifecycle(
    order_row.id,
    'start',
    NULL,
    p_idempotency_key
  );
  RETURN order_row.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.start_production_order_with_mass_lot_reservations(uuid, jsonb, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.start_production_order_with_mass_lot_reservations(uuid, jsonb, uuid)
  TO authenticated;
