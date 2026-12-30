import Link from 'next/link';
import { notFound } from 'next/navigation';

import { createTypedClient } from '@/infrastructure/integrations/supabase/server';

function knownValue(status: string, value: string | null): string {
  if (status === 'observed') return value ?? 'Dato observado sin valor';
  return status === 'unknown' ? 'Desconocido' : 'No observado';
}

function temperatureLabel(
  status: string,
  celsius: number | null,
  measured: string | null,
  instrument: string | null,
): string {
  if (status !== 'measured') return status === 'unknown' ? 'Desconocida' : 'No medida';
  return `${celsius} °C · ${measured} · instrumento ${instrument}`;
}

export default async function StorageObservationDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createTypedClient();
  const { data: observation, error } = await supabase
    .from('quality_storage_observations')
    .select('*')
    .eq('id', id)
    .maybeSingle();
  if (error) throw new Error('No fue posible consultar la observación de conservación.');
  if (!observation) notFound();

  const [lotResult, userResult, specResult] = await Promise.all([
    supabase
      .from('product_lots')
      .select('lot_number, product_id, products(name, internal_code)')
      .eq('id', observation.product_lot_id)
      .maybeSingle(),
    supabase.from('profiles').select('full_name').eq('id', observation.recorded_by).maybeSingle(),
    observation.specification_id
      ? supabase.from('quality_storage_specifications').select('specification_code, version, status, proposed_min_temperature_c, proposed_max_temperature_c').eq('id', observation.specification_id).maybeSingle()
      : Promise.resolve({ data: null, error: null }),
  ]);
  if (lotResult.error || userResult.error || specResult.error) {
    throw new Error('No fue posible cargar los datos relacionados con la observación.');
  }
  const lot = lotResult.data;
  const productName = lot?.products?.name ?? lot?.products?.internal_code ?? 'Producto';
  const spec = specResult.data;

  return (
    <main className="mx-auto max-w-4xl space-y-6 p-6">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-3xl font-bold">Observación de conservación</h1>
          <p className="mt-2 text-gray-600">{productName} · lote {lot?.lot_number ?? 'desconocido'}</p>
        </div>
        <Link href="/qa/storage-observations" className="rounded border px-4 py-2">Volver</Link>
      </header>

      <section role="status" className="rounded-xl border border-amber-300 bg-amber-50 p-4">
        <strong>Pendiente de decisión de Calidad.</strong>
        <p className="mt-1 text-sm">Esta observación no acredita la conservación histórica ni habilita el lote para reserva, consumo o liberación.</p>
      </section>

      <section className="grid gap-3 rounded-xl border p-5 md:grid-cols-2">
        <Evidence label="Especificación capturada" value={spec ? `${spec.specification_code} v${spec.version} · Borrador` : 'No había ficha asociada al guardar'} />
        {spec && spec.proposed_min_temperature_c !== null && spec.proposed_max_temperature_c !== null ? (
          <Evidence label="Propuesta pendiente" value={`${spec.proposed_min_temperature_c}–${spec.proposed_max_temperature_c} °C · no es criterio aprobado`} />
        ) : null}
        <Evidence label="Referencia" value={knownValue(observation.reference_status, observation.reference)} />
        <Evidence label="Fecha y hora observadas" value={knownValue(observation.observed_at_status, observation.observed_at_local)} />
        <Evidence label="Caducidad leída" value={knownValue(observation.expiration_status, observation.observed_expiration_date)} />
        <Evidence label="Lote leído" value={knownValue(observation.lot_number_status, observation.observed_lot_number)} />
        <Evidence label="Ubicación física" value={knownValue(observation.location_status, observation.observed_location_name)} />
        <Evidence label="Conservación observada" value={knownValue(observation.condition_status, observation.observed_condition)} />
        <Evidence label="Integridad del empaque o recipiente" value={observation.package_integrity === 'not_inspected' ? 'No inspeccionado' : observation.package_integrity === 'unknown' ? 'Desconocida' : observation.package_integrity === 'intact' ? 'Íntegro' : 'Dañado'} />
        <Evidence label="Temperatura del alimento" value={temperatureLabel(observation.product_temperature_status, observation.product_temperature_c, observation.product_temperature_measured, observation.product_temperature_instrument)} />
        <Evidence label="Temperatura del refrigerador" value={temperatureLabel(observation.refrigerator_temperature_status, observation.refrigerator_temperature_c, observation.refrigerator_temperature_measured, observation.refrigerator_temperature_instrument)} />
        <Evidence label="Registrada" value={`${new Date(observation.recorded_at).toLocaleString('es-MX')} · ${userResult.data?.full_name ?? 'Responsable no disponible'}`} />
        <div className="md:col-span-2"><Evidence label="Notas" value={observation.notes ?? 'Sin notas'} /></div>
      </section>
    </main>
  );
}

function Evidence({ label, value }: { label: string; value: string }) {
  return <div className="rounded border p-3"><div className="text-xs font-semibold uppercase text-gray-500">{label}</div><div className="mt-1 text-sm">{value}</div></div>;
}
