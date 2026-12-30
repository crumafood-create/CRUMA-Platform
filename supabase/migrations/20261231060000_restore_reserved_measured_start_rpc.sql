-- Restore the explicit reserved state required by physical withdrawal confirmation.
CREATE OR REPLACE FUNCTION public.start_production_order_with_measured_product_withdrawals(
  p_production_order_id uuid,
  p_product_withdrawals jsonb,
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
  family_slug text;
  output_family_slug text;
  requested_quantity numeric(18,4);
  pending_quantity numeric(18,4);
  allocated_quantity numeric(18,4);
  already_reserved_quantity numeric(18,4);
  requested_withdrawals jsonb;
  stored_withdrawals jsonb;
  requested_count integer;
  distinct_count integer;
  allocation_count integer := 0;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production order start requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL
    OR p_product_withdrawals IS NULL
    OR jsonb_typeof(p_product_withdrawals) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_product_withdrawals) = 0 THEN
    RAISE EXCEPTION 'Registra el peso retirado de cada producto intermedio.'
      USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(p_product_withdrawals) AS entry(value)
    WHERE jsonb_typeof(entry.value) IS DISTINCT FROM 'object'
      OR NOT (entry.value ? 'productId')
      OR NOT (entry.value ? 'quantity')
  ) THEN
    RAISE EXCEPTION 'La lista de pesos retirados no es vÃ¡lida.'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    jsonb_agg(jsonb_build_object(
      'productId', input."productId",
      'quantity', input.quantity
    ) ORDER BY input."productId"),
    count(*)::integer,
    count(DISTINCT input."productId")::integer
  INTO requested_withdrawals, requested_count, distinct_count
  FROM jsonb_to_recordset(p_product_withdrawals)
    AS input("productId" uuid, quantity numeric);

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_product_withdrawals)
      AS input("productId" uuid, quantity numeric)
    WHERE input."productId" IS NULL
      OR input.quantity IS NULL
      OR input.quantity <= 0
      OR input.quantity::text IN ('NaN', 'Infinity', '-Infinity')
      OR input.quantity <> round(input.quantity, 4)
  ) OR requested_count <> distinct_count THEN
    RAISE EXCEPTION 'Cada retiro debe ser positivo, Ãºnico por producto y tener hasta cuatro decimales.'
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
    SELECT jsonb_agg(jsonb_build_object(
      'productId', stored.product_id,
      'quantity', stored.quantity
    ) ORDER BY stored.product_id)
    INTO stored_withdrawals
    FROM (
      SELECT lot.product_id, round(sum(reservation.reserved_quantity), 4) AS quantity
      FROM public.production_order_product_lot_reservations AS reservation
      JOIN public.product_lots AS lot ON lot.id = reservation.product_lot_id
      WHERE reservation.production_order_id = p_production_order_id
      GROUP BY lot.product_id
    ) AS stored;
    IF stored_withdrawals IS DISTINCT FROM requested_withdrawals THEN
      RAISE EXCEPTION 'Idempotency key was reused with different measured withdrawals.'
        USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;

  SELECT * INTO order_row
  FROM public.production_orders
  WHERE id = p_production_order_id
  FOR UPDATE;
  IF NOT FOUND OR order_row.production_status IS DISTINCT FROM 'released' THEN
    RAISE EXCEPTION 'Only released production orders can reserve intermediate product lots.'
      USING ERRCODE = '23514';
  END IF;

  SELECT family.slug INTO output_family_slug
  FROM public.recipes AS recipe
  JOIN public.products AS output_product ON output_product.id = recipe.product_id
  LEFT JOIN public.product_families AS family ON family.id = output_product.family_id
  WHERE recipe.id = order_row.recipe_id;

  PERFORM item.id
  FROM public.production_order_items AS item
  WHERE item.production_order_id = order_row.id
    AND item.product_id IS NOT NULL
  ORDER BY item.product_id, item.id
  FOR UPDATE OF item;

  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
  ) OR requested_count <> (
    SELECT count(*) FROM public.production_order_items
    WHERE production_order_id = order_row.id AND product_id IS NOT NULL
  ) OR EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_product_withdrawals)
      AS input("productId" uuid, quantity numeric)
    LEFT JOIN public.production_order_items AS item
      ON item.production_order_id = order_row.id
      AND item.product_id = input."productId"
    WHERE item.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Registra exactamente un retiro para cada producto intermedio de la orden.'
      USING ERRCODE = '22023';
  END IF;

  -- Lock all eligible lots in stable order; every concurrent order recalculates
  -- its FEFO assignment after the previous reservation commits.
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
    SELECT * FROM public.production_order_items AS item
    WHERE item.production_order_id = order_row.id
      AND item.product_id IS NOT NULL
    ORDER BY item.product_id
  LOOP
    SELECT input.quantity INTO requested_quantity
    FROM jsonb_to_recordset(p_product_withdrawals)
      AS input("productId" uuid, quantity numeric)
    WHERE input."productId" = item_row.product_id;
    pending_quantity := round(greatest(
      item_row.planned_quantity - coalesce(item_row.consumed_quantity, 0), 0
    ), 4);
    SELECT family.slug INTO family_slug
    FROM public.products AS product
    LEFT JOIN public.product_families AS family ON family.id = product.family_id
    WHERE product.id = item_row.product_id;

    IF requested_quantity < pending_quantity THEN
      RAISE EXCEPTION 'El retiro de % no puede ser menor que la cantidad requerida por receta (%).',
        item_row.product_id, pending_quantity
        USING ERRCODE = '23514';
    END IF;
    IF requested_quantity IS DISTINCT FROM pending_quantity
      AND (family_slug IS DISTINCT FROM 'ingredientes-preparados'
        OR output_family_slug IS NOT DISTINCT FROM 'ingredientes-preparados') THEN
      RAISE EXCEPTION 'El retiro de % debe coincidir con la cantidad pendiente de receta (%).',
        item_row.product_id, pending_quantity
        USING ERRCODE = '23514';
    END IF;

    pending_quantity := requested_quantity;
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
      SELECT coalesce(sum(reservation.reserved_quantity), 0)
      INTO already_reserved_quantity
      FROM public.production_order_product_lot_reservations AS reservation
      WHERE reservation.product_lot_id = lot_row.id
        AND reservation.withdrawal_status = 'reserved';
      allocated_quantity := least(
        greatest(lot_row.quantity - already_reserved_quantity, 0),
        pending_quantity
      );
      IF allocated_quantity <= 0 THEN CONTINUE; END IF;

      INSERT INTO public.production_order_product_lot_reservations (
        production_order_id,
        production_order_item_id,
        product_lot_id,
        reserved_quantity,
        created_by,
        withdrawal_status
      ) VALUES (
        order_row.id,
        item_row.id,
        lot_row.id,
        allocated_quantity,
        auth.uid(),
        'reserved'
      );
      pending_quantity := round(pending_quantity - allocated_quantity, 4);
      allocation_count := allocation_count + 1;
    END LOOP;

    IF pending_quantity > 0 THEN
      RAISE EXCEPTION
        'Saldo costeado insuficiente para el producto intermedio %. Faltan % unidades base.',
        item_row.product_id, pending_quantity
        USING ERRCODE = '23514';
    END IF;
  END LOOP;

  IF allocation_count = 0 THEN
    RAISE EXCEPTION 'La orden no tiene cantidades pendientes de producto intermedio.'
      USING ERRCODE = '23514';
  END IF;

  PERFORM public.transition_production_order_lifecycle(
    order_row.id, 'start', NULL, p_idempotency_key
  );
  RETURN order_row.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.start_production_order_with_measured_product_withdrawals(uuid, jsonb, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.start_production_order_with_measured_product_withdrawals(uuid, jsonb, uuid)
  TO authenticated;

