#!/usr/bin/env bash

set -euo pipefail

database_container="$(
  docker ps \
    --filter 'name=^/supabase_db_' \
    --format '{{.Names}}' \
    | head -1
)"

if [[ -z "$database_container" ]]; then
  echo "No se encontró un contenedor PostgreSQL local de Supabase." >&2
  exit 1
fi

run_sql() {
  docker exec -i "$database_container" \
    psql -U postgres -d postgres -v ON_ERROR_STOP=1
}

cleanup_file="supabase/tests/database/production_order_mass_reservation_concurrency_cleanup.sql"
cleanup() {
  run_sql < "$cleanup_file" >/dev/null 2>&1 || true
}
trap cleanup EXIT

run_sql < supabase/tests/database/production_order_mass_reservation_concurrency_setup.sql

start_a="BEGIN; SET LOCAL request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001'; SELECT public.start_production_order_with_measured_product_withdrawals((SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000002'), '[{\"productId\":\"e1820000-0000-4000-8000-000000000001\",\"quantity\":1}]'::jsonb, 'e1860000-0000-4000-8000-000000000006'); SELECT public.confirm_production_order_product_lot_withdrawals((SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000002'), ARRAY(SELECT id FROM public.production_order_product_lot_reservations WHERE production_order_id = (SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000002')), 'e1860000-0000-4000-8000-00000000000e'); SELECT pg_sleep(2); COMMIT;"
start_b="BEGIN; SET LOCAL request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001'; SELECT public.start_production_order_with_measured_product_withdrawals((SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000003'), '[{\"productId\":\"e1820000-0000-4000-8000-000000000001\",\"quantity\":1}]'::jsonb, 'e1860000-0000-4000-8000-000000000007'); COMMIT;"

output_a="$(mktemp)"
output_b="$(mktemp)"
docker exec -e PGAPPNAME=mass-reservation-a "$database_container" psql -U postgres -d postgres \
  -v ON_ERROR_STOP=1 -c "$start_a" > "$output_a" 2>&1 &
session_a=$!

lock_held=false
for attempt in {1..100}; do
  if docker exec "$database_container" psql -U postgres -d postgres \
    -Atc "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE application_name = 'mass-reservation-a' AND state = 'active' AND query LIKE '%pg_sleep(2)%')" \
    | grep -qx t
  then
    lock_held=true
    break
  fi
    sleep 0.1
done

if [[ "$lock_held" != true ]]; then
  echo "La primera sesión no alcanzó el punto de espera conservando el bloqueo del lote." >&2
  cat "$output_a" >&2
  wait "$session_a" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi

if docker exec "$database_container" psql -U postgres -d postgres \
  -v ON_ERROR_STOP=1 -c "$start_b" > "$output_b" 2>&1
then
  echo "La segunda orden consumió masa que ya no estaba disponible." >&2
  cat "$output_b" >&2
  wait "$session_a" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi

wait "$session_a"
if ! grep -Fq "Saldo costeado insuficiente para el producto intermedio" "$output_b"; then
  echo "La segunda transacción falló por una causa distinta al saldo insuficiente:" >&2
  cat "$output_b" >&2
  rm -f "$output_a" "$output_b"
  exit 1
fi

run_sql < supabase/tests/database/production_order_mass_reservation_concurrency_assert.sql
rm -f "$output_a" "$output_b"

return_a="BEGIN; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001'; SELECT public.return_production_intermediate_surplus_to_source_lot((SELECT id FROM public.production_order_product_lot_reservations WHERE production_order_id = (SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008') AND product_lot_id = 'e1880000-0000-4000-8000-000000000002'), 'folio=QA-RACE-A; fecha=2026-12-09; lectura=4 C; rango=2-5 C'); SELECT pg_sleep(2); COMMIT;"
return_b="BEGIN; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001'; SELECT public.return_production_intermediate_surplus_to_source_lot((SELECT id FROM public.production_order_product_lot_reservations WHERE production_order_id = (SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008') AND product_lot_id = 'e1880000-0000-4000-8000-000000000002'), 'folio=QA-RACE-B; fecha=2026-12-09; lectura=4 C; rango=2-5 C'); COMMIT;"
output_a="$(mktemp)"
output_b="$(mktemp)"
docker exec -e PGAPPNAME=mass-surplus-return-a "$database_container" psql -U postgres -d postgres \
  -v ON_ERROR_STOP=1 -c "$return_a" > "$output_a" 2>&1 &
session_a=$!

lock_held=false
for attempt in {1..100}; do
  if docker exec "$database_container" psql -U postgres -d postgres \
    -Atc "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE application_name = 'mass-surplus-return-a' AND state = 'active' AND query LIKE '%pg_sleep(2)%')" \
    | grep -qx t
  then
    lock_held=true
    break
  fi
  sleep 0.1
done
if [[ "$lock_held" != true ]]; then
  echo "La primera devolucion no mantuvo la reserva bloqueada para la prueba de carrera." >&2
  cat "$output_a" >&2
  wait "$session_a" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi

docker exec -e PGAPPNAME=mass-surplus-return-b "$database_container" psql -U postgres -d postgres \
  -v ON_ERROR_STOP=1 -c "$return_b" > "$output_b" 2>&1 &
session_b=$!
blocked=false
for attempt in {1..100}; do
  if docker exec "$database_container" psql -U postgres -d postgres -Atc \
    "SELECT EXISTS (SELECT 1 FROM pg_stat_activity AS blocked JOIN LATERAL unnest(pg_blocking_pids(blocked.pid)) AS blocker(pid) ON true JOIN pg_stat_activity AS holder ON holder.pid = blocker.pid WHERE blocked.application_name = 'mass-surplus-return-b' AND holder.application_name = 'mass-surplus-return-a')" \
    | grep -qx t
  then
    blocked=true
    break
  fi
  sleep 0.1
done
if [[ "$blocked" != true ]]; then
  echo "La segunda decision no espero por el bloqueo de la primera devolucion." >&2
  cat "$output_a" "$output_b" >&2
  wait "$session_a" || true
  wait "$session_b" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi
if wait "$session_b"; then
  echo "Dos decisiones distintas se aplicaron a la misma reserva." >&2
  cat "$output_b" >&2
  wait "$session_a" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi
wait "$session_a"
if ! grep -Fq "El sobrante debe estar pendiente" "$output_b"; then
  echo "La segunda decision fallo por una causa distinta a que la reserva ya se resolvio:" >&2
  cat "$output_b" >&2
  rm -f "$output_a" "$output_b"
  exit 1
fi
run_sql < supabase/tests/database/production_order_mass_surplus_return_concurrency_assert.sql
rm -f "$output_a" "$output_b"

return_settlement_a="BEGIN; SELECT 1 FROM public.production_orders WHERE id = (SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008') FOR UPDATE; SELECT 1 FROM public.production_outputs WHERE production_order_id = (SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008') FOR UPDATE; SELECT pg_sleep(2); SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001'; SELECT public.settle_production_cost((SELECT production_order_id FROM public.production_order_lifecycle_operations WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'), 0, 0, 'e1860000-0000-4000-8000-000000000010'); COMMIT;"
return_settlement_b="BEGIN; SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001'; SELECT public.return_production_intermediate_surplus_to_source_lot('e1900000-0000-4000-8000-000000000001', 'folio=QA-SETTLEMENT-RACE; fecha=2026-12-09; lectura=4 C; rango=2-5 C'); COMMIT;"
output_a="$(mktemp)"
output_b="$(mktemp)"
docker exec -e PGAPPNAME=mass-surplus-settlement-a "$database_container" psql -U postgres -d postgres \
  -v ON_ERROR_STOP=1 -c "$return_settlement_a" > "$output_a" 2>&1 &
session_a=$!
lock_held=false
for attempt in {1..100}; do
  if docker exec "$database_container" psql -U postgres -d postgres \
    -Atc "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE application_name = 'mass-surplus-settlement-a' AND state = 'active' AND query LIKE '%pg_sleep(2)%')" \
    | grep -qx t
  then
    lock_held=true
    break
  fi
  sleep 0.1
done
if [[ "$lock_held" != true ]]; then
  echo "La liquidacion no alcanzo la espera conservando los bloqueos de orden y salida." >&2
  cat "$output_a" >&2
  wait "$session_a" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi

docker exec -e PGAPPNAME=mass-surplus-settlement-b "$database_container" psql -U postgres -d postgres \
  -v ON_ERROR_STOP=1 -c "$return_settlement_b" > "$output_b" 2>&1 &
session_b=$!
blocked=false
for attempt in {1..100}; do
  if docker exec "$database_container" psql -U postgres -d postgres -Atc \
    "SELECT EXISTS (SELECT 1 FROM pg_stat_activity AS blocked JOIN LATERAL unnest(pg_blocking_pids(blocked.pid)) AS blocker(pid) ON true JOIN pg_stat_activity AS holder ON holder.pid = blocker.pid WHERE blocked.application_name = 'mass-surplus-settlement-b' AND holder.application_name = 'mass-surplus-settlement-a')" \
    | grep -qx t
  then
    blocked=true
    break
  fi
  sleep 0.1
done
if [[ "$blocked" != true ]]; then
  echo "La devolucion no espero por el orden de bloqueos de la liquidacion." >&2
  cat "$output_a" "$output_b" >&2
  wait "$session_a" || true
  wait "$session_b" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi
if wait "$session_a"; then
  echo "La liquidacion acepto una reserva que aun no tenia destino." >&2
  cat "$output_a" >&2
  wait "$session_b" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi
if ! grep -Fq "Measured intermediate surplus must have a documented disposition before cost settlement." "$output_a" \
  || grep -Fq "deadlock detected" "$output_a" "$output_b"; then
  echo "La carrera devolucion-liquidacion fallo por una causa distinta al bloqueo preventivo esperado:" >&2
  cat "$output_a" "$output_b" >&2
  wait "$session_b" || true
  rm -f "$output_a" "$output_b"
  exit 1
fi
wait "$session_b"

run_sql <<'SQL'
SET ROLE authenticated;
SET request.jwt.claim.sub = 'e1800000-0000-4000-8000-000000000001';
SELECT public.settle_production_cost(
  (SELECT production_order_id FROM public.production_order_lifecycle_operations
   WHERE idempotency_key = 'e1860000-0000-4000-8000-000000000008'),
  0, 0, 'e1860000-0000-4000-8000-000000000010'
);
RESET ROLE;
SQL
run_sql < supabase/tests/database/production_order_mass_surplus_return_settlement_concurrency_assert.sql
rm -f "$output_a" "$output_b"
echo "Concurrencia FEFO, decisiones de devolucion e interaccion con liquidacion: aprobadas."
