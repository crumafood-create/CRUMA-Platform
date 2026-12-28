CREATE OR REPLACE FUNCTION public.snapshot_intermediate_lot_reservation_value()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  already_reserved_quantity numeric(18,4);
  unreserved_quantity numeric(18,4);
  allocated_value numeric(18,4);
BEGIN
  SELECT * INTO lot
  FROM public.product_lots
  WHERE id = NEW.product_lot_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Intermediate-product lot was not found.'
      USING ERRCODE = 'P0002';
  END IF;

  IF lot.remaining_value IS NULL THEN
    RAISE EXCEPTION
      'Intermediate-product lot has no known value; resolve its production cost before consumption.'
      USING ERRCODE = '23514';
  END IF;

  SELECT coalesce(sum(reservation.reserved_quantity), 0)
  INTO already_reserved_quantity
  FROM public.production_order_product_lot_reservations AS reservation
  WHERE reservation.product_lot_id = lot.id
    AND reservation.withdrawal_status = 'reserved';

  unreserved_quantity := lot.quantity - already_reserved_quantity;
  IF unreserved_quantity <= 0 OR NEW.reserved_quantity > unreserved_quantity THEN
    RAISE EXCEPTION 'Intermediate-product lot has insufficient unreserved quantity.'
      USING ERRCODE = '23514';
  END IF;

  allocated_value := CASE
    WHEN NEW.reserved_quantity = unreserved_quantity THEN lot.remaining_value
    ELSE round(lot.remaining_value * NEW.reserved_quantity / unreserved_quantity, 4)
  END;

  NEW.reserved_value := allocated_value;
  UPDATE public.product_lots
  SET remaining_value = lot.remaining_value - allocated_value,
      updated_at = now()
  WHERE id = lot.id;

  RETURN NEW;
END;
$function$;

NOTIFY pgrst, 'reload schema';
