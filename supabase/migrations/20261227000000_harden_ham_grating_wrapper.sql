BEGIN;

REVOKE ALL ON FUNCTION public.record_ham_grating(
  uuid, uuid, numeric, numeric, numeric, date, uuid, text
) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_ham_grating(
  uuid, uuid, numeric, numeric, numeric, date, uuid, text
) TO authenticated;

COMMIT;
