import Link from 'next/link';
import { notFound } from 'next/navigation';

import { createTypedClient } from '@/infrastructure/integrations/supabase/server';

type IntermediateReservation = {
  id: string;
  production_order_item_id: string;
  product_lot_id: string;
  reserved_quantity: number | string;
  consumed_quantity: number | string | null;
  surplus_quantity: number | string | null;
  reserved_value: number | string | null;
  consumed_value: number | string | null;
  surplus_value: number | string | null;
};

type IntermediateLot = {
  id: string;
  product_id: string;
  lot_number: string;
  expiration_date: string | null;
  production_order_id: string | null;
  production_output_id: string | null;
};

function formatMoney(value: number | string | null): string {
  return value === null ? 'Costo histórico no disponible' : `$${Number(value).toFixed(4)} MXN`;
}

export default async function ProductionConsumptionsPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createTypedClient();
  const { data: order, error: orderError } = await supabase
    .from('production_orders')
    .select('id, production_number')
    .eq('id', id)
    .maybeSingle();

  if (orderError) throw new Error(orderError.message);
  if (!order) notFound();

  const [
    { data: consumptions, error: consumptionsError },
    { data: reservationRows, error: reservationsError },
  ] = await Promise.all([
    supabase
      .from('production_order_consumptions')
      .select(`
        id,
        quantity,
        unit_cost,
        total_cost,
        created_at,
        raw_material_lots!production_order_consumptions_raw_material_lot_id_fkey(
          lot_number,
          expiration_date
        ),
        production_order_items!inner(
          production_order_id,
          raw_materials!production_order_items_raw_material_id_fkey(
            name,
            internal_code
          )
        )
      `)
      .eq('production_order_items.production_order_id', id)
      .order('created_at', { ascending: true }),
    supabase
      .from('production_order_product_lot_reservations')
      .select('*')
      .eq('production_order_id', id)
      .order('created_at', { ascending: true }),
  ]);

  if (consumptionsError) throw new Error(consumptionsError.message);
  if (reservationsError) throw new Error(reservationsError.message);

  // select('*') keeps this page compatible with generated types until the
  // database type generator sees the new value snapshot columns.
  const reservations = (reservationRows ?? []) as unknown as IntermediateReservation[];
  const lotIds = [...new Set(reservations.map((row) => row.product_lot_id))];
  const { data: lots, error: lotsError } = lotIds.length
    ? await supabase
        .from('product_lots')
        .select('id, product_id, lot_number, expiration_date, production_order_id, production_output_id')
        .in('id', lotIds)
    : { data: [], error: null };
  if (lotsError) throw new Error(lotsError.message);

  const lotRows = (lots ?? []) as unknown as IntermediateLot[];
  const outputIds = [...new Set(lotRows.flatMap((lot) => lot.production_output_id ? [lot.production_output_id] : []))];
  const { data: outputs, error: outputsError } = outputIds.length
    ? await supabase
        .from('production_outputs')
        .select('id, production_order_id')
        .in('id', outputIds)
    : { data: [], error: null };
  if (outputsError) throw new Error(outputsError.message);

  const outputOrderById = new Map((outputs ?? []).map((output) => [output.id, output.production_order_id]));
  const productIds = [...new Set(lotRows.map((lot) => lot.product_id))];
  const { data: products, error: productsError } = productIds.length
    ? await supabase
        .from('products')
        .select('id, name, internal_code')
        .in('id', productIds)
    : { data: [], error: null };
  if (productsError) throw new Error(productsError.message);

  const lotById = new Map(lotRows.map((lot) => [lot.id, lot]));
  const productById = new Map((products ?? []).map((product) => [product.id, product]));
  const hasConsumption = (consumptions?.length ?? 0) > 0 || reservations.length > 0;

  return (
    <main className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-4xl font-bold">Consumos de Lotes</h1>
          <p className="mt-1 text-sm text-gray-500">{order.production_number}</p>
        </div>
        <Link href={`/production-orders/${id}`} className="rounded border px-4 py-2">
          Volver
        </Link>
      </div>

      <div className="rounded-2xl border p-6">
        {hasConsumption ? (
          <div className="space-y-4">
            {consumptions?.map((consumption) => {
              const material = consumption.production_order_items?.raw_materials;
              const lot = consumption.raw_material_lots;

              return (
                <div key={consumption.id} className="rounded-lg border p-4">
                  <div className="font-semibold">{material?.name ?? 'Materia prima'}</div>
                  <div className="text-sm text-gray-500">{material?.internal_code ?? '-'}</div>
                  <div className="mt-3">
                    <span className="font-medium">Lote:</span> {lot?.lot_number ?? '-'}
                  </div>
                  <div>
                    <span className="font-medium">Consumido:</span> {consumption.quantity}
                  </div>
                  <div>
                    <span className="font-medium">Costo unitario:</span> ${Number(consumption.unit_cost).toFixed(4)} MXN
                  </div>
                  <div>
                    <span className="font-medium">Costo total:</span> ${Number(consumption.total_cost).toFixed(4)} MXN
                  </div>
                  {lot?.expiration_date && (
                    <div className="text-sm text-gray-500">
                      Caduca: {new Date(lot.expiration_date).toLocaleDateString()}
                    </div>
                  )}
                </div>
              );
            })}

            {reservations.map((reservation) => {
              const lot = lotById.get(reservation.product_lot_id);
              const product = lot ? productById.get(lot.product_id) : undefined;
              const reservedQuantity = Number(reservation.reserved_quantity);
              const consumedQuantity = Number(reservation.consumed_quantity ?? 0);
              const surplusQuantity = Number(reservation.surplus_quantity ?? 0);
              const unitValue = reservation.reserved_value === null || reservedQuantity <= 0
                ? null
                : Number(reservation.reserved_value) / reservedQuantity;

              return (
                <div key={reservation.id} className="rounded-lg border border-blue-200 p-4">
                  <div className="font-semibold">{product?.name ?? 'Producto intermedio'}</div>
                  <div className="text-sm text-gray-500">{product?.internal_code ?? '-'}</div>
                  <div className="mt-3">
                    <span className="font-medium">Lote de origen:</span> {lot?.lot_number ?? '-'}
                  </div>
                  <div>
                    <span className="font-medium">Retirado:</span> {reservedQuantity.toFixed(4)} kg
                  </div>
                  <div>
                    <span className="font-medium">Incorporado al producto:</span> {consumedQuantity.toFixed(4)} kg
                    {' · costo '}{formatMoney(reservation.consumed_value)}
                  </div>
                  {surplusQuantity > 0 && (
                    <div>
                      <span className="font-medium">Sobrante destinado:</span> {surplusQuantity.toFixed(4)} kg
                      {' · costo '}{formatMoney(reservation.surplus_value)}
                    </div>
                  )}
                  <div>
                    <span className="font-medium">Costo asignado al retiro:</span> {formatMoney(reservation.reserved_value)}
                  </div>
                  {unitValue !== null && (
                    <div>
                      <span className="font-medium">Costo unitario del lote:</span> ${unitValue.toFixed(4)} MXN/kg
                    </div>
                  )}
                  {lot?.expiration_date && (
                    <div className="text-sm text-gray-500">
                      Caduca: {new Date(lot.expiration_date).toLocaleDateString()}
                    </div>
                  )}
                  {(lot?.production_order_id || (lot?.production_output_id && outputOrderById.get(lot.production_output_id))) && (
                    <div className="mt-2">
                      <Link
                        href={`/lots/production/${lot.production_order_id ?? outputOrderById.get(lot.production_output_id ?? '')}`}
                        className="text-sm text-blue-700 underline"
                      >
                        Ver ingredientes y trazabilidad del lote
                      </Link>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        ) : (
          <p className="text-gray-500">Esta producción todavía no tiene consumos registrados.</p>
        )}
      </div>
    </main>
  );
}
