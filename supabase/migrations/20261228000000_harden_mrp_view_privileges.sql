BEGIN;

-- The MRP page is an authenticated read-only consumer. Its view recreation
-- previously restored all table privileges, including write-adjacent rights.
REVOKE ALL ON TABLE public.mrp_requirements, public.mrp_purchase_requirements
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.mrp_requirements, public.mrp_purchase_requirements
  TO authenticated;

COMMIT;

