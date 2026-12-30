BEGIN;

CREATE OR REPLACE FUNCTION public.snapshot_intermediate_lot_reservation_value()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  prior_reserved_quantity numeric(18,4);
  available_quantity numeric(18,4);
  allocated_value numeric(18,4);
BEGIN
  SELECT * INTO lot
  FROM public.product_lots
  WHERE id = NEW.product_lot_id
  FOR UPDATE;
  IF NOT FOUND OR lot.remaining_value IS NULL THEN
    RAISE EXCEPTION 'Intermediate-product lot has no known value; resolve its production cost before consumption.'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.withdrawal_status = 'withdrawn' THEN
    -- The legacy mass start RPC already decremented quantity before this insert.
    available_quantity := lot.quantity + NEW.reserved_quantity;
  ELSE
    SELECT coalesce(sum(reservation.reserved_quantity), 0)
    INTO prior_reserved_quantity
    FROM public.production_order_product_lot_reservations AS reservation
    WHERE reservation.product_lot_id = lot.id
      AND reservation.withdrawal_status = 'reserved';
    available_quantity := lot.quantity - prior_reserved_quantity;
    IF available_quantity < NEW.reserved_quantity OR available_quantity <= 0 THEN
      RAISE EXCEPTION 'Intermediate-product lot has insufficient unreserved quantity.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  allocated_value := CASE
    WHEN NEW.reserved_quantity = available_quantity THEN lot.remaining_value
    ELSE round(lot.remaining_value * NEW.reserved_quantity / available_quantity, 4)
  END;
  NEW.reserved_value := allocated_value;
  UPDATE public.product_lots
  SET remaining_value = lot.remaining_value - allocated_value,
    updated_at = now()
  WHERE id = lot.id;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.snapshot_intermediate_lot_reservation_value()
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;

