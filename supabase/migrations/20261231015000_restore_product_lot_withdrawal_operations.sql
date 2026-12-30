-- Restore the idempotency log required when confirming measured intermediate
-- product withdrawals. The remote dev project records the original migration
-- as applied, but the relation is absent there. On clean databases the original
-- migration already created this table, so this compatibility migration is a
-- no-op for the existing relation.
BEGIN;

CREATE TABLE IF NOT EXISTS public.production_order_product_lot_withdrawal_operations (
  idempotency_key uuid PRIMARY KEY,
  production_order_id uuid NOT NULL
    REFERENCES public.production_orders(id) ON DELETE RESTRICT,
  reservation_ids uuid[] NOT NULL,
  created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (cardinality(reservation_ids) > 0)
);

DO $block$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute AS attribute
    WHERE attribute.attrelid = 'public.production_order_product_lot_withdrawal_operations'::regclass
      AND attribute.attname = 'idempotency_key'
      AND attribute.atttypid = 'uuid'::regtype
      AND attribute.attnotnull
      AND NOT attribute.attisdropped
  ) OR NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute AS attribute
    WHERE attribute.attrelid = 'public.production_order_product_lot_withdrawal_operations'::regclass
      AND attribute.attname = 'production_order_id'
      AND attribute.atttypid = 'uuid'::regtype
      AND attribute.attnotnull
      AND NOT attribute.attisdropped
  ) OR NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute AS attribute
    WHERE attribute.attrelid = 'public.production_order_product_lot_withdrawal_operations'::regclass
      AND attribute.attname = 'reservation_ids'
      AND attribute.atttypid = 'uuid[]'::regtype
      AND attribute.attnotnull
      AND NOT attribute.attisdropped
  ) OR NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute AS attribute
    WHERE attribute.attrelid = 'public.production_order_product_lot_withdrawal_operations'::regclass
      AND attribute.attname = 'created_by'
      AND attribute.atttypid = 'uuid'::regtype
      AND attribute.attnotnull
      AND NOT attribute.attisdropped
  ) OR NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_attribute AS attribute
    WHERE attribute.attrelid = 'public.production_order_product_lot_withdrawal_operations'::regclass
      AND attribute.attname = 'created_at'
      AND attribute.atttypid = 'timestamp with time zone'::regtype
      AND attribute.attnotnull
      AND NOT attribute.attisdropped
  ) THEN
    RAISE EXCEPTION 'La tabla de idempotencia de retiros existe con una estructura incompatible.';
  END IF;
END;
$block$;

ALTER TABLE public.production_order_product_lot_withdrawal_operations
  ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.production_order_product_lot_withdrawal_operations
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
