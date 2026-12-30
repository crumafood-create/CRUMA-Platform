import Link from 'next/link';

import { recordProductLotStorageObservation } from '../../actions';
import { createTypedClient } from '@/infrastructure/integrations/supabase/server';
import { ProductLotStorageObservationForm } from '@/modules/quality/components/forms/product-lot-storage-observation-form';

export default async function CreateStorageObservationPage({
  searchParams,
}: {
  searchParams: Promise<{ lot_id?: string }>;
}) {
  const { lot_id: initialLotId } = await searchParams;
  const supabase = await createTypedClient();
  const [lotsResult, locationsResult, specificationsResult] = await Promise.all([
    supabase
      .from('product_lots')
      .select('id, lot_number, quantity, expiration_date, status, inventory_location_id, approved_storage_condition, products!inner(name, internal_code, units_of_measure(code)), inventory_locations(name)')
      .in('products.internal_code', ['PRD-JAM-RALLADO', 'PRD-QSO-RALLADO'])
      .gt('quantity', 0)
      .order('expiration_date', { ascending: true, nullsFirst: false }),
    supabase
      .from('inventory_locations')
      .select('id, name')
      .eq('is_active', true)
      .is('deleted_at', null)
      .order('name'),
    supabase
      .from('quality_storage_specifications')
      .select('specification_code, version, status, proposed_min_temperature_c, proposed_max_temperature_c')
      .in('specification_code', ['HAM-GRATED-REF', 'CHEESE-GRATED-REF'])
      .order('version', { ascending: false }),
  ]);
  if (lotsResult.error || locationsResult.error || specificationsResult.error) {
    throw new Error('No fue posible cargar los lotes y fichas de conservación.');
  }

  const lots = (lotsResult.data ?? []).map((lot) => ({
    id: lot.id,
    productName: lot.products.name,
    lotNumber: lot.lot_number,
    quantity: Number(lot.quantity),
    unit: lot.products.units_of_measure?.code ?? 'unidades',
    expirationDate: lot.expiration_date,
    locationName: lot.inventory_locations?.name ?? null,
  }));
  const locations = locationsResult.data ?? [];
  const specs = specificationsResult.data ?? [];

  return (
    <main className="mx-auto max-w-5xl space-y-6 p-6">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-3xl font-bold">Nueva observación de conservación</h1>
          <p className="mt-2 text-sm text-gray-600">
            Registra únicamente lo observado y medido ahora. La evidencia queda pendiente de Calidad.
          </p>
        </div>
        <Link href="/qa/storage-observations" className="rounded border px-4 py-2">Volver</Link>
      </header>

      <section className="rounded-xl border p-5">
        <h2 className="font-semibold">Fichas de conservación</h2>
        {specs.length ? (
          <ul className="mt-2 space-y-2 text-sm">
            {specs.map((spec) => (
              <li key={`${spec.specification_code}-${spec.version}`}>
                {spec.specification_code} · v{spec.version} · {spec.status === 'approved' ? 'Aprobada' : spec.status === 'retired' ? 'Retirada' : 'Borrador'}
                {spec.proposed_min_temperature_c !== null && spec.proposed_max_temperature_c !== null
                  ? ` · propuesta ${spec.proposed_min_temperature_c}–${spec.proposed_max_temperature_c} °C`
                  : ''}
              </li>
            ))}
          </ul>
        ) : <p className="mt-2 text-sm">No hay fichas registradas.</p>}
        <p className="mt-3 text-sm text-amber-800">
          Estas propuestas no acreditan la conservación histórica ni autorizan consumo o liberación.
        </p>
      </section>

      {lots.length ? (
        <ProductLotStorageObservationForm
          action={recordProductLotStorageObservation}
          lots={lots}
          locations={locations}
          initialLotId={initialLotId}
        />
      ) : (
        <p className="rounded border p-5">No hay lotes con saldo para los productos preparados seleccionados.</p>
      )}
    </main>
  );
}
