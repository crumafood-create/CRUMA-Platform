CREATE FUNCTION public.confirm_production_order_product_lot_withdrawals(
  p_production_order_id uuid,
  p_reservation_ids uuid[],
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  reservation_row public.production_order_product_lot_reservations%ROWTYPE;
  existing_operation public.production_order_product_lot_withdrawal_operations%ROWTYPE;
  expected_ids uuid[];
  requested_ids uuid[];
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege USING MESSAGE = 'Physical product withdrawal requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL
    OR p_reservation_ids IS NULL OR cardinality(p_reservation_ids) = 0
    OR array_position(p_reservation_ids, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'Confirma los lotes asignados antes de registrar su retiro físico.'
      USING ERRCODE = '22023';
  END IF;

  SELECT array_agg(id ORDER BY id) INTO requested_ids
  FROM (SELECT DISTINCT unnest(p_reservation_ids) AS id) AS ids;
  IF cardinality(requested_ids) <> cardinality(p_reservation_ids) THEN
    RAISE EXCEPTION 'Cada lote reservado debe confirmarse una sola vez.' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO order_row FROM public.production_orders
  WHERE id = p_production_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO existing_operation
  FROM public.production_order_product_lot_withdrawal_operations
  WHERE idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF existing_operation.production_order_id IS DISTINCT FROM p_production_order_id
      OR existing_operation.reservation_ids IS DISTINCT FROM requested_ids THEN
      RAISE EXCEPTION 'La clave de idempotencia se reutilizó con otros lotes.' USING ERRCODE = '23505';
    END IF;
    RETURN p_production_order_id;
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'in_progress' THEN
    RAISE EXCEPTION 'Solo una orden en producción puede confirmar el retiro físico.'
      USING ERRCODE = '23514';
  END IF;

  SELECT array_agg(reservation.id ORDER BY reservation.id) INTO expected_ids
  FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.production_order_id = p_production_order_id
    AND reservation.withdrawal_status = 'reserved';
  IF expected_ids IS NULL OR expected_ids IS DISTINCT FROM requested_ids THEN
    RAISE EXCEPTION 'Confirma exactamente los lotes FEFO que se reservaron para esta orden.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.production_order_product_lot_withdrawal_operations (
    idempotency_key, production_order_id, reservation_ids, created_by
  ) VALUES (p_idempotency_key, p_production_order_id, requested_ids, auth.uid());

  FOR reservation_row IN
    SELECT reservation.*
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.id = ANY(requested_ids)
      AND reservation.production_order_id = p_production_order_id
      AND reservation.withdrawal_status = 'reserved'
    ORDER BY reservation.product_lot_id
    FOR UPDATE
  LOOP
    UPDATE public.product_lots AS lot
    SET quantity = lot.quantity - reservation_row.reserved_quantity,
      status = CASE WHEN lot.quantity = reservation_row.reserved_quantity THEN 'depleted' ELSE lot.status END,
      updated_at = now()
    WHERE lot.id = reservation_row.product_lot_id
      AND lot.quantity >= reservation_row.reserved_quantity
      AND lot.status = 'available';
    IF NOT FOUND THEN
      RAISE EXCEPTION 'El saldo físico del lote % ya no cubre su reserva.', reservation_row.product_lot_id
        USING ERRCODE = '23514';
    END IF;
    UPDATE public.production_order_product_lot_reservations
    SET withdrawal_status = 'withdrawn',
      physical_withdrawal_idempotency_key = p_idempotency_key,
      physically_withdrawn_at = now(),
      physically_withdrawn_by = auth.uid()
    WHERE id = reservation_row.id;
  END LOOP;
  RETURN p_production_order_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.confirm_production_order_product_lot_withdrawals(uuid, uuid[], uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.confirm_production_order_product_lot_withdrawals(uuid, uuid[], uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
