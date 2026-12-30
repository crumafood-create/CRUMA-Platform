import Link from 'next/link';

import { createTypedClient } from '@/infrastructure/integrations/supabase/server';

export default async function StorageObservationsPage() {
  const supabase = await createTypedClient();
  const [observationsResult, specificationsResult] = await Promise.all([
    supabase
      .from('quality_storage_observations')
      .select('id, product_lot_id, specification_id, decision_status, recorded_at, recorded_by, reference_status, reference, product_temperature_status, refrigerator_temperature_status')
      .order('recorded_at', { ascending: false })
      .limit(100),
    supabase
      .from('quality_storage_specifications')
      .select('id, specification_code, version, status, product_id, proposed_min_temperature_c, proposed_max_temperature_c')
      .order('specification_code')
      .order('version', { ascending: false }),
  ]);
  const missingSchemaError = [observationsResult.error, specificationsResult.error]
    .find((error) => error && ['42P01', 'PGRST205'].includes(error.code));
  if (missingSchemaError) {
    return (
      <main className="mx-auto max-w-5xl space-y-6 p-6">
        <header className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h1 className="text-3xl font-bold">Observaciones de conservación</h1>
            <p className="mt-2 text-sm text-gray-600">Evidencia actual para revisión de Calidad.</p>
          </div>
          <Link href="/qa" className="rounded border px-4 py-2">Volver a Calidad</Link>
        </header>
        <section role="alert" className="rounded-xl border border-amber-300 bg-amber-50 p-5">
          <h2 className="font-semibold">La función todavía no está instalada en la base conectada</h2>
          <p className="mt-2 text-sm">
            Falta aplicar <code>20270105000000_draft_prepared_storage_specs_and_observations.sql</code>
            {' '}en la base de desarrollo. Hasta entonces no se pueden consultar ni guardar observaciones.
            Este aviso no cambia ni libera ningún lote.
          </p>
          <p className="mt-2 text-xs text-amber-900">Código de base de datos: {missingSchemaError.code}</p>
        </section>
      </main>
    );
  }
  if (observationsResult.error || specificationsResult.error) {
    const errorCode = observationsResult.error?.code ?? specificationsResult.error?.code ?? 'desconocido';
    throw new Error(`No fue posible consultar las observaciones de conservación (código ${errorCode}).`);
  }

  const observations = observationsResult.data ?? [];
  const lotIds = [...new Set(observations.map((row) => row.product_lot_id))];
  const [lotsResult, productsResult] = await Promise.all([
    lotIds.length
      ? supabase.from('product_lots').select('id, lot_number, product_id').in('id', lotIds)
      : Promise.resolve({ data: [], error: null }),
    supabase.from('products').select('id, name, internal_code'),
  ]);
  if (lotsResult.error || productsResult.error) {
    throw new Error('No fue posible consultar los productos observados.');
  }
  const lots = new Map((lotsResult.data ?? []).map((lot) => [lot.id, lot]));
  const products = new Map((productsResult.data ?? []).map((product) => [product.id, product]));

  return (
    <main className="mx-auto max-w-5xl space-y-6 p-6">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-3xl font-bold">Observaciones de conservación</h1>
          <p className="mt-2 text-sm text-gray-600">
            Evidencia actual para revisión de Calidad. Ningún registro libera ni habilita el lote.
          </p>
        </div>
        <div className="flex gap-2">
          <Link href="/qa/storage-observations/create" className="rounded bg-slate-900 px-4 py-2 text-white">Nueva observación</Link>
          <Link href="/qa" className="rounded border px-4 py-2">Volver a Calidad</Link>
        </div>
      </header>

      <section className="rounded-xl border p-5">
        <h2 className="font-semibold">Fichas de conservación</h2>
        {specificationsResult.data?.length ? (
          <ul className="mt-3 space-y-2 text-sm">
            {specificationsResult.data.map((spec) => {
              const product = productsResult.data?.find((row) => row.id === spec.product_id);
              return (
                <li key={spec.id} className="rounded border p-3">
                  <strong>{product?.name ?? product?.internal_code ?? 'Producto'}</strong>
                  {' · '}{spec.specification_code} v{spec.version} · {spec.status === 'approved' ? 'Aprobada' : spec.status === 'retired' ? 'Retirada' : 'Borrador'}
                  {spec.proposed_min_temperature_c !== null && spec.proposed_max_temperature_c !== null
                    ? ` · propuesta ${spec.proposed_min_temperature_c}–${spec.proposed_max_temperature_c} °C`
                    : ''}
                </li>
              );
            })}
          </ul>
        ) : <p className="mt-2 text-sm">Aún no hay fichas registradas.</p>}
      </section>

      <section className="space-y-3">
        <h2 className="text-xl font-semibold">Registros recientes</h2>
        {observations.length ? observations.map((observation) => {
          const lot = lots.get(observation.product_lot_id);
          const product = lot ? products.get(lot.product_id) : null;
          return (
            <Link key={observation.id} href={`/qa/storage-observations/${observation.id}`} className="block rounded-xl border p-4 hover:bg-slate-50">
              <div className="font-semibold">{product?.name ?? 'Producto'} · lote {lot?.lot_number ?? 'desconocido'}</div>
              <div className="mt-1 text-sm text-gray-600">
                {new Date(observation.recorded_at).toLocaleString('es-MX')} · Pendiente de decisión de Calidad
              </div>
              <div className="mt-1 text-sm text-gray-600">
                Referencia: {observation.reference_status === 'observed' ? observation.reference : 'sin dato observado'} ·
                {' '}temperatura del alimento: {observation.product_temperature_status === 'measured' ? 'medida' : observation.product_temperature_status === 'not_measured' ? 'no medida' : 'desconocida'} ·
                {' '}refrigerador: {observation.refrigerator_temperature_status === 'measured' ? 'medida' : observation.refrigerator_temperature_status === 'not_measured' ? 'no medida' : 'desconocida'}
              </div>
            </Link>
          );
        }) : <p className="rounded border p-5">Todavía no hay observaciones registradas.</p>}
      </section>
    </main>
  );
}
