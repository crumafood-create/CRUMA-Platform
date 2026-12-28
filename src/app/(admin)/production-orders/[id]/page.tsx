import crypto from 'node:crypto';
import Link from 'next/link';
import { notFound } from 'next/navigation';

import { createTypedClient } from '@/infrastructure/integrations/supabase/server';

import { ProductionCostForm } from '@/modules/manufacturing/components/forms/production-cost-form';
import {
  allocateIntermediateLotsFefo,
  getIntermediateProductStockStatus,
  getPendingIngredientStockStatus,
} from '@/modules/production/application/production-order-contract';
import { isIntermediateProductionOutput } from '@/modules/production/application/intermediate-production-output';

import {
  releaseProductionOrder,
  startProductionOrder,
  completeProductionOrder,
  confirmProductionOrderProductLotWithdrawalsAction,
  cancelProductionOrder,
  disposeMassSurplusAsWaste,
  returnIntermediateSurplusToSourceLot,
  recordIntermediateSurplusUnresolved,
  approveIntermediateOverconsumption,
  correctApprovedIntermediateOverconsumptionAsReturnedSurplus,
} from '../actions';


type RecipeItem = {
  id: string;
  raw_material_id: string | null;
  product_id: string | null;
  planned_quantity: number;
  consumed_quantity: number | null;
};

type RawMaterial = {
  id: string;
  name: string;
  internal_code: string | null;
};

type InventoryStockRow = {
  item_id: string | null;
  quantity: number | null;
};

type MassProduct = {
  id: string;
  name: string;
  internal_code: string | null;
  unitLabel: string;
  familySlug: string | null;
};

type MassProductLot = {
  id: string;
  product_id: string;
  lot_number: string;
  quantity: number;
  expiration_date: string | null;
  location_name: string | null;
  remaining_value: number | null;
};

type ReservedMassLot = {
  productLotId: string;
  lotNumber: string;
  productId: string;
  quantity: number;
};

type PendingMassSurplus = {
  reservationId: string;
  productLotId: string;
  lotNumber: string;
  quantity: number;
};

function getStatusLabel(status: string): string {
  switch (status) {
    case 'draft':
      return 'Borrador';
    case 'released':
      return 'Liberada';
    case 'in_progress':
      return 'En producción';
    case 'completed':
      return 'Completada';
    case 'cancelled':
      return 'Cancelada';
    default:
      return status;
  }
}

function getSurplusDispositionLabel(disposition: string | null): string {
  switch (disposition) {
    case 'returned_to_source': return 'Devuelto al lote original';
    case 'waste': return 'Merma documentada';
    case 'reuse': return 'Reutilizado en otra orden';
    case 'unresolved': return 'Diferencia sin resolver';
    default: return 'Pendiente de decisión';
  }
}

export default async function ProductionOrderPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const supabase = await createTypedClient();

  const completionIdempotencyKey =
    crypto.randomUUID();

  const costSettlementIdempotencyKey =
    crypto.randomUUID();
  const overconsumptionCorrectionIdempotencyKey = crypto.randomUUID();

  const { data: order } = await supabase
    .from('production_orders')
    .select(
      'id, production_number, recipe_id, planned_quantity, produced_quantity, production_status, notes, started_at, completed_at, created_at'
    )
    .eq('id', id)
    .single();

  if (!order) {
    notFound();
  }

  const { data: currentCost, error: currentCostError } = await supabase
    .from('production_costs')
    .select('labor_cost, overhead_cost')
    .eq('production_order_id', order.id)
    .maybeSingle();
  if (currentCostError) throw new Error('No fue posible consultar el costo de producción.');

  const { data: recipe } = await supabase
    .from('recipes')
    .select('id, name, description, product_id')
    .eq('id', order.recipe_id)
    .single();

  const [
    { count: outputIntermediateUseCount, error: outputIntermediateUseError },
    { data: outputProduct, error: outputProductError },
  ] = await Promise.all([
    supabase
      .from('recipe_items')
      .select('id', { count: 'exact', head: true })
      .eq('product_id', recipe?.product_id ?? ''),
    recipe?.product_id
      ? supabase
          .from('products')
          .select('family_id, unit_of_measure_id')
          .eq('id', recipe.product_id)
          .single()
      : Promise.resolve({ data: null, error: null }),
  ]);
  if (outputIntermediateUseError || outputProductError) {
    throw new Error('No fue posible clasificar el producto de salida de la orden.');
  }
  const [
    { data: outputFamily, error: outputFamilyError },
    { data: outputUnit, error: outputUnitError },
  ] = await Promise.all([
    outputProduct?.family_id
      ? supabase.from('product_families').select('slug').eq('id', outputProduct.family_id).eq('is_active', true).is('deleted_at', null).maybeSingle()
      : Promise.resolve({ data: null, error: null }),
    outputProduct?.unit_of_measure_id
      ? supabase.from('units_of_measure').select('code').eq('id', outputProduct.unit_of_measure_id).maybeSingle()
      : Promise.resolve({ data: null, error: null }),
  ]);
  if (outputFamilyError || outputUnitError) {
    throw new Error('No fue posible consultar la familia o unidad del producto de salida.');
  }
  const isMassOutput = isIntermediateProductionOutput({
    usedByAnotherRecipe: (outputIntermediateUseCount ?? 0) > 0,
    productFamilySlug: outputFamily?.slug ?? null,
    unitCode: outputUnit?.code ?? null,
  });

  const { data: massOutput } = await supabase
    .from('production_outputs')
    .select('mass_quantity_produced, quality_status, unit_cost, total_cost')
    .eq('production_order_id', order.id)
    .not('mass_quantity_produced', 'is', null)
    .maybeSingle();

  const canShowCostSettlementForm =
    order.production_status === 'completed' &&
    massOutput?.quality_status !== 'released';

  const { data: ingredientRows, error: ingredientsError } = await supabase
    .from('production_order_items')
    .select('*')
    .eq('production_order_id', order.id)
    .order('created_at', { ascending: true });
  if (ingredientsError) throw new Error('No fue posible cargar el plan de materiales de la orden.');

  const ingredients: RecipeItem[] = ingredientRows ?? [];

  const ingredientIds = (ingredients ?? []).flatMap((item: RecipeItem) =>
    item.raw_material_id ? [item.raw_material_id] : [],
  );

  let materials: RawMaterial[] = [];
  if (ingredientIds.length > 0) {
    const { data } = await supabase
      .from('raw_materials')
      .select('id, name, internal_code')
      .in('id', ingredientIds);

    materials = data ?? [];
  }

  const massProductIds = [...new Set(
    ingredients.flatMap((item) => item.product_id ? [item.product_id] : []),
  )];
  let massProducts: MassProduct[] = [];
  let massLots: MassProductLot[] = [];
  let reservedMassLots: ReservedMassLot[] = [];
  let pendingMassSurpluses: PendingMassSurplus[] = [];
  let sourceMassSurpluses: Array<{
    reservationId: string;
    lotNumber: string;
    productId: string;
    quantity: number;
    expirationDate: string | null;
    disposition: string | null;
    dispositionReason: string | null;
  }> = [];
  let overconsumptionReviewByItem = new Map<string, {
    reason: string;
    reviewed_at: string;
    reviewed_by: string;
  }>();
  let overconsumptionCorrectionByItem = new Map<string, {
    returned_quantity: number;
    returned_value: number;
    original_lot_number: string;
    original_expiration_date: string | null;
    original_review_reason: string;
    correction_reason: string;
    conservation_evidence: string;
    corrected_at: string;
    corrected_by: string;
  }>();

  const { data: orderMassReservations, error: orderMassReservationsError } = await supabase
    .from('production_order_product_lot_reservations')
    .select('id, production_order_item_id, product_lot_id, reserved_quantity, consumed_quantity, reserved_value, consumed_value, surplus_quantity, surplus_value, surplus_disposition, surplus_disposition_reason, withdrawal_status')
    .eq('production_order_id', order.id)
    .order('product_lot_id');
  if (orderMassReservationsError) {
    throw new Error('No fue posible consultar los lotes de producto intermedio de la orden.');
  }
  const orderLotIds = (orderMassReservations ?? []).map((row) => row.product_lot_id);
  const { data: orderLotRows, error: orderLotRowsError } = orderLotIds.length
    ? await supabase.from('product_lots').select('id, lot_number, product_id, expiration_date').in('id', orderLotIds)
    : { data: [], error: null };
  if (orderLotRowsError) throw new Error('No fue posible consultar los lotes de producto intermedio.');
  const orderLotById = new Map((orderLotRows ?? []).map((lot) => [lot.id, lot]));
  sourceMassSurpluses = (orderMassReservations ?? []).flatMap((row) => {
    const lot = orderLotById.get(row.product_lot_id);
    return row.surplus_quantity && Number(row.surplus_quantity) > 0 && lot?.lot_number && lot.product_id
      ? [{
          reservationId: row.id,
          lotNumber: lot.lot_number,
          productId: lot.product_id,
          quantity: Number(row.surplus_quantity),
          expirationDate: lot.expiration_date,
          disposition: row.surplus_disposition,
          dispositionReason: row.surplus_disposition_reason,
        }]
      : [];
  });

  if (isMassOutput && recipe?.product_id) {
    const { data: pendingRows, error: pendingError } = await supabase
      .from('production_order_product_lot_reservations')
      .select('id, product_lot_id, surplus_quantity')
      .not('surplus_quantity', 'is', null)
      .gt('surplus_quantity', 0)
      .is('surplus_disposition', null);
    if (pendingError) throw new Error('No fue posible consultar los sobrantes pendientes.');
    const pendingLotIds = (pendingRows ?? []).map((row) => row.product_lot_id);
    if (pendingLotIds.length) {
      const { data: pendingLots, error: pendingLotsError } = await supabase
        .from('product_lots')
        .select('id, product_id, lot_number')
        .in('id', pendingLotIds);
      if (pendingLotsError) throw new Error('No fue posible consultar el origen de los sobrantes.');
      const pendingLotById = new Map((pendingLots ?? []).map((lot) => [lot.id, lot]));
      pendingMassSurpluses = (pendingRows ?? []).flatMap((row) => {
        const lot = pendingLotById.get(row.product_lot_id);
        return lot?.product_id === recipe.product_id && lot.lot_number
          ? [{
              reservationId: row.id,
              productLotId: row.product_lot_id,
              lotNumber: lot.lot_number,
              quantity: Number(row.surplus_quantity),
            }]
          : [];
      });
    }
  }

  if (massProductIds.length > 0) {
    const [{ data: products, error: productsError }, { data: lots, error: lotsError }] =
      await Promise.all([
        supabase
          .from('products')
          .select('id, name, internal_code, unit_of_measure_id, family_id')
          .in('id', massProductIds),
        supabase
          .from('inventory_product_lots_available_fefo')
          .select('*')
          .in('product_id', massProductIds)
          .order('expiration_date', { ascending: true })
          .order('quantity', { ascending: true })
          .order('lot_number', { ascending: true }),
      ]);

    if (productsError || lotsError) {
      throw new Error('No fue posible cargar los productos intermedios y sus lotes disponibles.');
    }

    const unitIds = [...new Set((products ?? []).flatMap((product) =>
      product.unit_of_measure_id ? [product.unit_of_measure_id] : [],
    ))];
    const familyIds = [...new Set((products ?? []).flatMap((product) =>
      product.family_id ? [product.family_id] : [],
    ))];
    const [
      { data: units, error: unitsError },
      { data: families, error: familiesError },
    ] = await Promise.all([
      unitIds.length
        ? supabase.from('units_of_measure').select('id, code, name').in('id', unitIds)
        : Promise.resolve({ data: [], error: null }),
      familyIds.length
        ? supabase.from('product_families').select('id, slug').in('id', familyIds)
        : Promise.resolve({ data: [], error: null }),
    ]);
    if (unitsError || familiesError) throw new Error('No fue posible consultar unidades y familias de los productos intermedios.');
    const unitLabels = new Map((units ?? []).map((unit) => [
      unit.id,
      unit.code === 'kg' ? 'kg' :
        ['pza', 'pieza'].includes(unit.code.toLowerCase()) ? 'piezas' :
          `${unit.code} - ${unit.name}`,
    ]));
    const familySlugs = new Map((families ?? []).map((family) => [family.id, family.slug]));
    massProducts = (products ?? []).map((product) => ({
      ...product,
      unitLabel: product.unit_of_measure_id
        ? unitLabels.get(product.unit_of_measure_id) ?? 'Unidad base no disponible'
        : 'Unidad base no disponible',
      familySlug: product.family_id ? familySlugs.get(product.family_id) ?? null : null,
    }));
    const { data: reviewRows, error: reviewError } = await supabase
      .from('production_intermediate_consumption_reviews')
      .select('production_order_item_id, reason, reviewed_at, reviewed_by')
      .eq('production_order_id', order.id);
    if (reviewError) throw new Error('No fue posible consultar la revisión de sobreconsumo.');
    overconsumptionReviewByItem = new Map((reviewRows ?? []).map((review) => [
      review.production_order_item_id,
      { reason: review.reason, reviewed_at: review.reviewed_at, reviewed_by: review.reviewed_by },
    ]));
    const { data: correctionRows, error: correctionError } = await supabase
      .from('production_intermediate_consumption_corrections')
      .select('production_order_item_id, returned_quantity, returned_value, original_lot_number, original_expiration_date, original_review_reason, correction_reason, conservation_evidence, corrected_at, corrected_by')
      .eq('production_order_id', order.id);
    if (correctionError) throw new Error('No fue posible consultar las correcciones del sobreconsumo.');
    overconsumptionCorrectionByItem = new Map((correctionRows ?? []).map((correction) => [
      correction.production_order_item_id,
      correction,
    ]));
    const lotRows = (lots ?? []) as unknown as Array<{
      id: string | null;
      product_id: string | null;
      lot_number: string | null;
      quantity: number | null;
      expiration_date: string | null;
      location_name: string | null;
      remaining_value: number | null;
    }>;
    massLots = lotRows.flatMap((lot) =>
      lot.id && lot.product_id && lot.lot_number
        ? [{
            id: lot.id,
            product_id: lot.product_id,
            lot_number: lot.lot_number,
            quantity: Number(lot.quantity ?? 0),
            expiration_date: lot.expiration_date,
            location_name: lot.location_name,
            remaining_value: lot.remaining_value,
          }]
        : [],
    );

    if (order.production_status === 'in_progress') {
      reservedMassLots = (orderMassReservations ?? []).flatMap((reservation) => {
        const lot = orderLotById.get(reservation.product_lot_id);
        return lot?.lot_number && lot.product_id ? [{
          productLotId: reservation.product_lot_id,
          lotNumber: lot.lot_number,
          productId: lot.product_id,
          quantity: Number(reservation.reserved_quantity),
        }] : [];
      });
    }
  }

  const intermediateLotAllocations = allocateIntermediateLotsFefo(
    ingredients.flatMap((item) => item.product_id
      ? [{
          productId: item.product_id,
          quantity: Math.max(Number(item.planned_quantity) - Number(item.consumed_quantity ?? 0), 0),
        }]
      : []),
    massLots,
  );
  const pendingPhysicalWithdrawals = order.production_status === 'in_progress'
    ? (orderMassReservations ?? [])
      .filter((reservation) => reservation.withdrawal_status === 'reserved')
      .flatMap((reservation) => {
        const lot = orderLotById.get(reservation.product_lot_id);
        return lot?.lot_number && lot.product_id ? [{
          reservationId: reservation.id,
          productLotId: reservation.product_lot_id,
          lotNumber: lot.lot_number,
          productId: lot.product_id,
          quantity: Number(reservation.reserved_quantity),
        }] : [];
      })
    : [];

  let stockRows: InventoryStockRow[] = [];
  if (ingredientIds.length > 0) {
    const { data } = await supabase
      .from('inventory_stock_by_item')
      .select(`
        item_id,
        quantity
      `)
      .eq('item_type', 'raw_material')
      .in('item_id', ingredientIds);

    stockRows = data ?? [];
  }

  const stockMap = stockRows.reduce<Record<string, number>>(
    (acc, row) => {
      if (row.item_id) {
        acc[row.item_id] =
          (acc[row.item_id] ?? 0) + Number(row.quantity ?? 0);
      }

      return acc;
    },
    {}
  );

  const materialMap = new Map(
    materials.map((material) => [material.id, material])
  );
  const reservedValuedQuantityByItem = new Map<string, number>();
  if (order.production_status === 'in_progress') {
    for (const reservation of orderMassReservations ?? []) {
      if (reservation.reserved_value === null) continue;
      const remainingReservedQuantity = Math.max(
        Number(reservation.reserved_quantity) - Number(reservation.consumed_quantity ?? 0),
        0,
      );
      if (remainingReservedQuantity === 0) continue;
      const currentQuantity = reservedValuedQuantityByItem.get(reservation.production_order_item_id) ?? 0;
      reservedValuedQuantityByItem.set(
        reservation.production_order_item_id,
        Math.round((currentQuantity + remainingReservedQuantity) * 10_000) / 10_000,
      );
    }
  }

  const canProduce =
    ingredients.every((item) => {
      if (item.product_id) {
        return getIntermediateProductStockStatus(
          Number(item.planned_quantity),
          Number(item.consumed_quantity ?? 0),
          massLots.filter((lot) => lot.product_id === item.product_id),
          reservedValuedQuantityByItem.get(item.id) ?? 0,
        ).sufficient;
      }
      if (!item.raw_material_id) return false;

      return getPendingIngredientStockStatus(
        Number(item.planned_quantity),
        Number(item.consumed_quantity ?? 0),
        stockMap[item.raw_material_id] ?? 0,
      ).sufficient;
    });

  return (
    <main className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-4xl font-bold">
            Orden de Producción
          </h1>

          <p className="mt-1 text-sm text-gray-500">
            {order.production_number}
          </p>
        </div>

        <Link
          href="/production-orders"
          className="rounded border px-4 py-2"
        >
          Volver
        </Link>
      </div>

      <div className="rounded-2xl border p-6 space-y-4">
        <div>
          <div className="text-sm text-gray-500">
            Receta
          </div>
          <div className="font-semibold">
            {recipe?.name ?? '-'}
          </div>
        </div>

        <div>
          <div className="text-sm text-gray-500">
            Rendimiento planeado{isMassOutput ? ' · kg' : ''}
          </div>
          <div className="font-semibold">
            {order.planned_quantity}
          </div>
        </div>

        <div>
          <div className="text-sm text-gray-500">
            Producido
          </div>
          <div className="font-semibold">
            {massOutput?.mass_quantity_produced !== null && massOutput?.mass_quantity_produced !== undefined
              ? `${Number(massOutput.mass_quantity_produced).toFixed(4)} kg`
              : order.produced_quantity ?? 0}
          </div>
        </div>

        <div>
          <div className="text-sm text-gray-500">
            Estado
          </div>
          <div className="font-semibold">
            {getStatusLabel(order.production_status)}
          </div>
        </div>

        {order.notes ? (
          <div>
            <div className="text-sm text-gray-500">
              Notas
            </div>
            <div>{order.notes}</div>
          </div>
        ) : null}

        {recipe?.description ? (
          <div>
            <div className="text-sm text-gray-500">
              Descripción de receta
            </div>
            <div>{recipe.description}</div>
          </div>
        ) : null}
      </div>

      <div className="rounded-2xl border p-6">
        <div className="mb-4 flex items-center justify-between">
          <h2 className="text-xl font-semibold">
            Materia Prima Requerida
          </h2>

          {!canProduce && (
            <span className="text-sm font-medium text-red-600">
              Stock insuficiente para completar
            </span>
          )}
        </div>

        {ingredients?.length ? (
          <div className="space-y-3">
            {ingredients.map((item) => {
              const material = item.raw_material_id
                ? materialMap.get(item.raw_material_id)
                : undefined;
              const massProduct = item.product_id
                ? massProducts.find((product) => product.id === item.product_id)
                : undefined;

              const required = Number(item.planned_quantity);
              const consumed = Number(item.consumed_quantity ?? 0);
              const reservedForOrder = reservedValuedQuantityByItem.get(item.id) ?? 0;

              const intermediateStock = item.product_id
                ? getIntermediateProductStockStatus(
                    required,
                    consumed,
                    massLots.filter((lot) => lot.product_id === item.product_id),
                    reservedForOrder,
                  )
                : null;
              const available = item.raw_material_id
                ? stockMap[item.raw_material_id] ?? 0
                : Math.max((intermediateStock?.valuedQuantity ?? 0) - reservedForOrder, 0);
              const stockStatus = intermediateStock ?? getPendingIngredientStockStatus(
                required,
                consumed,
                available,
              );
              const enough = stockStatus.sufficient;

              return (
                <div
                  key={item.id}
                  className="rounded border p-3"
                >
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <div className="font-medium">
                        {material?.name ?? massProduct?.name ?? '-'}
                      </div>

                      <div className="text-sm text-gray-500">
                        {material?.internal_code ?? massProduct?.internal_code ?? '-'}
                      </div>
                    </div>

                    <span
                      className={`rounded-full px-3 py-1 text-xs font-semibold ${
                        enough
                          ? 'bg-green-100 text-green-800'
                          : 'bg-red-100 text-red-800'
                      }`}
                    >
                      {enough
                        ? 'Stock suficiente'
                        : 'Stock insuficiente'}
                    </span>
                  </div>

                  <div className="mt-3 grid gap-2 text-sm text-gray-600 md:grid-cols-3">
                    <div>
                      Plan capturado: {item.planned_quantity} {massProduct?.unitLabel ?? ''}
                    </div>

                    <div>
                      Requerido: {required} {massProduct?.unitLabel ?? ''}
                    </div>

                    {item.raw_material_id || item.product_id ? <div>
                      Consumido: {consumed} · Pendiente: {stockStatus.pendingQuantity}
                    </div> : null}

                    <div>
                      {reservedForOrder > 0 ? 'Disponible para otras órdenes' : 'Disponible'}: {available} {massProduct?.unitLabel ?? ''}
                    </div>

                    {reservedForOrder > 0 ? <div>
                      Reservado por esta orden: {reservedForOrder} {massProduct?.unitLabel ?? ''}
                    </div> : null}

                    {intermediateStock ? <div>
                      Existencia física: {intermediateStock.physicalQuantity} {massProduct?.unitLabel ?? ''}
                      {intermediateStock.unvaluedQuantity > 0
                        ? ` · ${intermediateStock.unvaluedQuantity} ${massProduct?.unitLabel ?? ''} con costo de origen pendiente, no consumibles`
                        : ''}
                    </div> : null}

                    {!enough ? <div className="font-medium text-red-700">
                      Faltante para completar: {stockStatus.shortageQuantity} {massProduct?.unitLabel ?? ''}
                    </div> : null}
                  </div>
                  {order.production_status === 'completed'
                    && massProduct?.familySlug === 'ingredientes-preparados'
                    && consumed > required ? (() => {
                      const review = overconsumptionReviewByItem.get(item.id);
                      const excess = Number((consumed - required).toFixed(4));
                      return (
                        <div className={`mt-3 rounded border p-3 text-sm ${review ? 'border-green-300 bg-green-50' : 'border-amber-300 bg-amber-50'}`}>
                          <p className="font-semibold">
                            {review
                              ? `Sobreconsumo revisado y autorizado para incorporarse a esta orden: ${excess} ${massProduct.unitLabel} por encima de receta.`
                              : `Sobreconsumo pendiente de revisión: ${excess} ${massProduct.unitLabel} por encima de receta. Confirma si realmente se incorporó.`}
                          </p>
                          {review ? (
                            <p className="mt-1">
                              Revisado por cuenta administradora del Jefe de Producción · {new Date(review.reviewed_at).toLocaleString('es-MX')} · {review.reason}
                            </p>
                          ) : (
                            <form action={approveIntermediateOverconsumption.bind(null, item.id)} className="mt-3 grid gap-2">
                              <label>
                                Motivo y decisión del Jefe de Producción
                                <textarea name="reason" required maxLength={500} rows={2} className="mt-1 block w-full rounded border px-3 py-2" />
                              </label>
                              <input name="idempotency_key" type="hidden" value={crypto.randomUUID()} />
                              <button type="submit" className="justify-self-start rounded border border-amber-700 px-3 py-2 text-amber-900">
                                Registrar revisión del Jefe de Producción
                              </button>
                              <p className="text-amber-900">Calidad no puede liberar el lote hasta que se revise este sobreconsumo.</p>
                            </form>
                          )}
                        </div>
                      );
                    })() : null}
                  {order.production_status === 'completed'
                    && massProduct?.familySlug === 'ingredientes-preparados'
                    && overconsumptionCorrectionByItem.has(item.id) ? (() => {
                      const correction = overconsumptionCorrectionByItem.get(item.id)!;
                      return (
                        <div className="mt-3 rounded border border-green-300 bg-green-50 p-3 text-sm">
                          <p className="font-semibold">
                            Consumo corregido: {correction.returned_quantity} {massProduct.unitLabel} no se incorporaron y se devolvieron al lote {correction.original_lot_number}.
                          </p>
                          <p className="mt-1">
                            Incorporado a la orden: {consumed} {massProduct.unitLabel} · Valor devuelto: ${Number(correction.returned_value).toFixed(2)} MXN
                            {correction.original_expiration_date
                              ? ` · Caducidad conservada: ${new Date(`${correction.original_expiration_date}T00:00:00`).toLocaleDateString('es-MX')}`
                              : ' · Sin caducidad registrada'}
                          </p>
                          <p className="mt-1">Corregido {new Date(correction.corrected_at).toLocaleString('es-MX')} · {correction.correction_reason}</p>
                          <p className="mt-1">Evidencia de conservación: {correction.conservation_evidence}</p>
                          <p className="mt-1 text-gray-700">Revisión previa conservada como historial: {correction.original_review_reason}. La corrección deja constancia de que el excedente no se incorporó.</p>
                        </div>
                      );
                    })() : null}
                  {order.production_status === 'completed'
                    && massProduct?.familySlug === 'ingredientes-preparados'
                    && consumed > required
                    && overconsumptionReviewByItem.has(item.id)
                    && !overconsumptionCorrectionByItem.has(item.id)
                    && !currentCost
                    && massOutput?.quality_status !== 'released' ? (() => {
                      const excess = Number((consumed - required).toFixed(4));
                      const eligibleReturnLots = (orderMassReservations ?? []).flatMap((reservation) => {
                        if (reservation.production_order_item_id !== item.id
                          || reservation.consumed_quantity === null
                          || Number(reservation.consumed_quantity) < excess
                          || Number(reservation.surplus_quantity ?? 0) !== 0
                          || reservation.surplus_disposition !== null
                          || reservation.reserved_value === null) return [];
                        const lot = orderLotById.get(reservation.product_lot_id);
                        return lot?.lot_number ? [{ reservationId: reservation.id, lotNumber: lot.lot_number, expirationDate: lot.expiration_date }] : [];
                      });
                      if (eligibleReturnLots.length === 0) return null;
                      return (
                        <form action={correctApprovedIntermediateOverconsumptionAsReturnedSurplus.bind(null, item.id)} className="mt-3 grid gap-2 rounded border border-blue-300 bg-blue-50 p-3 text-sm">
                          <p>Si el excedente no se incorporó, corrige el consumo y devuélvelo al lote de origen. La devolución conserva su valor y caducidad.</p>
                          <label>
                            Lote de origen del sobrante
                            <select name="reservation_id" required className="mt-1 block w-full rounded border px-3 py-2">
                              <option value="">Selecciona el lote retirado</option>
                              {eligibleReturnLots.map((lot) => <option key={lot.reservationId} value={lot.reservationId}>
                                {lot.lotNumber} · caduca {lot.expirationDate ? new Date(`${lot.expirationDate}T00:00:00`).toLocaleDateString('es-MX') : 'sin fecha registrada'}
                              </option>)}
                            </select>
                          </label>
                          <label>
                            Motivo de la corrección
                            <textarea name="correction_reason" required maxLength={500} rows={2} className="mt-1 block w-full rounded border px-3 py-2" defaultValue={`Corrección: ${excess} ${massProduct.unitLabel} se pesaron pero no se incorporaron a esta orden.`} />
                          </label>
                          <label>
                            Evidencia positiva de conservación del sobrante
                            <textarea name="conservation_evidence" required maxLength={500} rows={2} className="mt-1 block w-full rounded border px-3 py-2" placeholder="Registra evidencia real de tiempo, temperatura y condición del producto." />
                          </label>
                          <input name="idempotency_key" type="hidden" value={overconsumptionCorrectionIdempotencyKey} />
                          <button type="submit" className="justify-self-start rounded border border-blue-700 px-3 py-2 text-blue-900">
                            Corregir consumo y devolver al lote
                          </button>
                        </form>
                      );
                    })() : null}
                </div>
              );
            })}
          </div>
        ) : (
          <p className="text-gray-500">
            Esta receta no tiene ingredientes.
          </p>
        )}
      </div>

      <div className="flex flex-wrap gap-3">
        {order.production_status === 'draft' && (
          <form
            action={releaseProductionOrder.bind(null, order.id)}
          >
            <input
              name="idempotency_key"
              type="hidden"
              value={crypto.randomUUID()}
            />

            <button
              type="submit"
              disabled={massProductIds.length > 0 && massLots.length === 0}
              className="rounded border px-4 py-2"
            >
              Liberar Orden
            </button>
          </form>
        )}

        {order.production_status === 'released' && (
          <form
            action={startProductionOrder.bind(null, order.id)}
            className="grid gap-3 rounded-xl border p-4"
          >
            {massProductIds.length > 0 && (
              <fieldset className="grid gap-3">
                <legend className="font-semibold">Pesaje y reserva FEFO de producto intermedio</legend>
                <p className="text-sm text-gray-600">
                  Captura la cantidad neta retirada, sin recipiente. El sistema reserva esa cantidad por FEFO: primero la caducidad más próxima y, si coincide, el lote con menor saldo. La asignación es una estimación; al reservar, el servidor recalcula y valida el saldo disponible.
                </p>
                {massLots.length === 0 ? (
                  <p className="text-sm text-amber-700">
                    No hay lotes liberados y disponibles de los productos intermedios requeridos.
                  </p>
                ) : massProductIds.map((productId) => {
                  const product = massProducts.find((row) => row.id === productId);
                  const item = ingredients.find((row) => row.product_id === productId);
                  const unitLabel = product?.unitLabel ?? 'unidad base no disponible';
                  const pendingQuantity = Math.max(
                    Number(item?.planned_quantity ?? 0) - Number(item?.consumed_quantity ?? 0),
                    0,
                  );
                  const allocations = intermediateLotAllocations.filter((row) => row.productId === productId);
                  const allocatedQuantity = allocations.reduce((sum, row) => sum + row.quantity, 0);
                  const unvaluedLots = massLots.filter((lot) =>
                    lot.product_id === productId && lot.remaining_value === null,
                  );
                  return (
                    <div key={productId} className="space-y-1 rounded border p-3 text-sm">
                      <p className="font-semibold">{product?.name ?? 'Producto intermedio'} · requerido {pendingQuantity} {unitLabel}</p>
                      <label className="block">
                        Cantidad neta retirada ({unitLabel})
                        <input
                          name={`product_withdrawal_${productId}`}
                          type="number"
                          min={pendingQuantity}
                          step="0.0001"
                          inputMode="decimal"
                          defaultValue={pendingQuantity}
                          required
                          className="mt-1 block w-full rounded border px-3 py-2"
                        />
                      </label>
                      <p className="text-gray-600">Si la cantidad retirada supera lo incorporado, registra el sobrante pesado al cerrar y elige su destino. No regresa automáticamente al lote.</p>
                      {allocations.length ? allocations.map((allocation) => {
                        const lot = massLots.find((candidate) => candidate.id === allocation.productLotId);
                        return (
                          <p key={allocation.productLotId}>
                            Lote {allocation.lotNumber}: asignará {allocation.quantity} {unitLabel} de {lot?.quantity ?? allocation.quantity} disponibles
                            {lot?.location_name ? ` · ${lot.location_name}` : ''}
                          </p>
                        );
                      }) : <p className="text-amber-700">No hay saldo costeado elegible para asignar.</p>}
                      {allocatedQuantity < pendingQuantity ? (
                        <p className="font-medium text-red-700">Faltan {Number((pendingQuantity - allocatedQuantity).toFixed(4))} {unitLabel} de saldo costeado.</p>
                      ) : null}
                      {unvaluedLots.map((lot) => (
                        <p key={lot.id} className="text-amber-700">
                          Lote {lot.lot_number}: {lot.quantity} {unitLabel} físicos, bloqueados hasta recuperar el costo de origen.
                        </p>
                      ))}
                    </div>
                  );
                })}
              </fieldset>
            )}
            {isMassOutput && pendingMassSurpluses.length > 0 && (
              <fieldset className="grid gap-2 rounded border p-3">
                <legend className="font-semibold">Sobrantes disponibles para incorporar</legend>
                <p className="text-sm text-gray-600">
                  Se agregan al lote nuevo; las cantidades habituales de la receta no cambian.
                </p>
                {pendingMassSurpluses.map((surplus) => (
                  <label key={surplus.reservationId} className="flex items-center gap-2 text-sm">
                    <input
                      type="checkbox"
                      name={`reuse_mass_surplus_${surplus.reservationId}`}
                    />
                    Lote {surplus.lotNumber}: {surplus.quantity.toFixed(4)} kg
                  </label>
                ))}
              </fieldset>
            )}
            <input
              name="idempotency_key"
              type="hidden"
              value={crypto.randomUUID()}
            />

            <button
              type="submit"
              disabled={!canProduce}
              className="rounded border px-4 py-2"
            >
              {massProductIds.length > 0 ? 'Pesar y apartar producto intermedio e iniciar' : 'Iniciar Producción'}
            </button>
          </form>
        )}

        {pendingPhysicalWithdrawals.length > 0 && (
          <form
            action={confirmProductionOrderProductLotWithdrawalsAction.bind(null, order.id)}
            className="grid gap-3 rounded-xl border border-blue-200 bg-blue-50 p-4"
          >
            <h2 className="font-semibold">Confirmar retiro físico por lote</h2>
            <p className="text-sm text-gray-700">
              La reserva ya redujo la disponibilidad. Confirma cada lote y cantidad que retiraste físicamente; esta confirmación descuenta el saldo del lote una sola vez.
            </p>
            {pendingPhysicalWithdrawals.map((withdrawal) => {
              const product = massProducts.find((row) => row.id === withdrawal.productId);
              const lot = massLots.find((row) => row.id === withdrawal.productLotId);
              return (
                <label key={withdrawal.reservationId} className="flex items-start gap-2 rounded border bg-white p-3 text-sm">
                  <input
                    type="checkbox"
                    name="physical_withdrawal_reservation_id"
                    value={withdrawal.reservationId}
                    required
                    className="mt-1"
                  />
                  <span>
                    Confirmo el retiro de <strong>{product?.name ?? 'Producto intermedio'}</strong>, lote <strong>{withdrawal.lotNumber}</strong>:
                    {' '}{withdrawal.quantity.toFixed(4)} {product?.unitLabel ?? 'unidad base'}
                    {lot?.location_name ? ` · ${lot.location_name}` : ''}
                  </span>
                </label>
              );
            })}
            <input name="idempotency_key" type="hidden" value={crypto.randomUUID()} />
            <button type="submit" className="rounded border bg-white px-4 py-2">
              Confirmar retiro físico de los lotes seleccionados
            </button>
          </form>
        )}

        {order.production_status === 'in_progress' && pendingPhysicalWithdrawals.length === 0 && (
          <form
            action={completeProductionOrder.bind(
              null,
              order.id,
            )}
            className="grid gap-4 rounded-xl border p-4 md:grid-cols-2"
          >
            {isMassOutput ? (
              <label className="text-sm">
                Peso real del lote (kg)
                <input
                  name="actual_mass_quantity"
                  type="number"
                  min="0.0001"
                  step="0.0001"
                  inputMode="decimal"
                  required
                  className="mt-1 block w-full rounded border px-3 py-2"
                />
              </label>
            ) : (
              <label className="text-sm">
                Cantidad realmente producida
                <input
                  name="produced_quantity"
                  type="number"
                  min="1"
                  step="1"
                  defaultValue={Number(order.planned_quantity)}
                  required
                  className="mt-1 block w-full rounded border px-3 py-2"
                />
              </label>
            )}

            {massProductIds.length > 0 && (
              <fieldset className="grid gap-3 rounded border p-3 md:col-span-2">
                <legend className="px-1 font-semibold">
                  Sobrante pesado por lote retirado
                </legend>
                {reservedMassLots.length === 0 ? (
                  <p className="text-sm text-red-700">
                    Esta orden no tiene lotes de producto intermedio apartados para cerrar.
                  </p>
                ) : reservedMassLots.map((lot) => {
                  const unitLabel = massProducts.find((product) => product.id === lot.productId)?.unitLabel
                    ?? 'unidad base no disponible';
                  return (
                    <label key={lot.productLotId} className="text-sm">
                      Lote {lot.lotNumber}: retirado {lot.quantity.toFixed(4)} {unitLabel}
                      <input
                        name={`mass_surplus_${lot.productLotId}`}
                        type="number"
                        min="0"
                        max={lot.quantity}
                        step="0.0001"
                        defaultValue="0"
                        required
                        className="mt-1 block w-full rounded border px-3 py-2"
                      />
                    </label>
                  );
                })}
                <p className="text-xs text-gray-600">
                  El consumo neto es el peso retirado menos lo que se incorporó. Registra aquí el sobrante pesado; queda fuera del inventario disponible hasta que elijas un destino explícito. No se devuelve automáticamente al lote refrigerado.
                </p>
              </fieldset>
            )}

            {!isMassOutput && <label className="text-sm">
              Cantidad de merma
              <input
                name="waste_quantity"
                type="number"
                min="0"
                step="1"
                defaultValue={0}
                required
                className="mt-1 block w-full rounded border px-3 py-2"
              />
            </label>}

            {!isMassOutput && <label className="text-sm md:col-span-2">
              Motivo de la variación
              <textarea
                name="variance_reason"
                rows={3}
                maxLength={500}
                placeholder="Obligatorio cuando exista merma o sobreproducción"
                className="mt-1 block w-full rounded border px-3 py-2"
              />
              <span className="mt-1 block text-xs text-gray-500">
                Déjalo vacío únicamente cuando la producción coincida con el rendimiento planeado.
              </span>
            </label>}

            <input
              name="idempotency_key"
              type="hidden"
              value={completionIdempotencyKey}
            />

            <button
              type="submit"
              disabled={massProductIds.length > 0 && reservedMassLots.length === 0}
              className="rounded border px-4 py-2 md:col-span-2"
            >
              {isMassOutput ? 'Registrar peso y enviar a Calidad' : 'Conciliar y completar producción'}
            </button>
          </form>
        )}

        {sourceMassSurpluses.length > 0 && (
          <section className="grid gap-3 rounded-xl border border-amber-300 bg-amber-50 p-4 md:col-span-2">
            <h2 className="font-semibold">Destino de sobrantes de producto intermedio</h2>
            {sourceMassSurpluses.map((surplus) => (
              <div key={surplus.reservationId} className="flex flex-wrap items-center justify-between gap-3 border-t border-amber-200 pt-3">
                <span>
                  Lote {surplus.lotNumber}: {surplus.quantity.toFixed(4)} {massProducts.find((product) => product.id === surplus.productId)?.unitLabel ?? 'unidad base no disponible'} · {getSurplusDispositionLabel(surplus.disposition)}
                  {surplus.expirationDate ? ` · caducidad original ${new Date(`${surplus.expirationDate}T00:00:00`).toLocaleDateString('es-MX')}` : ''}
                  {surplus.dispositionReason ? <span className="block text-sm text-gray-700">Registro: {surplus.dispositionReason}</span> : null}
                </span>
                {massProducts.find((product) => product.id === surplus.productId)?.familySlug === 'ingredientes-preparados'
                  && (surplus.disposition === null || surplus.disposition === 'unresolved') && (
                  <div className="grid w-full gap-3 rounded border border-amber-200 bg-white p-3 md:max-w-xl">
                    <p className="text-sm text-amber-900">El destino sigue pendiente. Calidad no puede liberar mientras no se resuelva.</p>
                    <form action={returnIntermediateSurplusToSourceLot.bind(null, surplus.reservationId)} className="grid gap-2">
                      <label className="text-sm">
                        Evidencia positiva de conservación
                        <textarea name="conservation_evidence" required maxLength={500} rows={2} placeholder="Folio, fecha/hora, lectura y comparación con la especificación aprobada" className="mt-1 block w-full rounded border px-3 py-2" />
                      </label>
                      <button type="submit" className="justify-self-start rounded border border-green-700 px-3 py-2 text-green-800">
                        Devolver al lote original conservando su caducidad
                      </button>
                    </form>
                    <form action={disposeMassSurplusAsWaste.bind(null, surplus.reservationId)} className="flex flex-wrap gap-2">
                      <input name="reason" required maxLength={500} placeholder="Motivo del descarte" className="rounded border px-2 py-1" />
                      <button type="submit" className="rounded border border-amber-700 px-3 py-1 text-amber-900">Registrar descarte como merma</button>
                    </form>
                    {surplus.disposition === null && (
                      <form action={recordIntermediateSurplusUnresolved.bind(null, surplus.reservationId)} className="grid gap-2">
                        <input name="reason" required maxLength={500} placeholder="Qué falta investigar" className="rounded border px-2 py-1" />
                        <button type="submit" className="justify-self-start rounded border border-red-700 px-3 py-1 text-red-800">Registrar diferencia sin resolver</button>
                      </form>
                    )}
                  </div>
                )}
                {!surplus.disposition
                  && massProducts.find((product) => product.id === surplus.productId)?.familySlug !== 'ingredientes-preparados' && (
                  <form action={disposeMassSurplusAsWaste.bind(null, surplus.reservationId)} className="flex flex-wrap gap-2">
                    <input name="reason" required maxLength={500} placeholder="Motivo de merma" className="rounded border px-2 py-1" />
                    <button type="submit" className="rounded border border-amber-700 px-3 py-1 text-amber-900">
                      Registrar como merma
                    </button>
                  </form>
                )}
              </div>
            ))}
          </section>
        )}

        {order.production_status !== 'completed' &&
          order.production_status !== 'cancelled' && (
            <form
              action={cancelProductionOrder.bind(null, order.id)}
              className="grid gap-3 rounded-xl border border-red-200 p-4"
            >
              <label className="text-sm">
                Motivo de cancelación
                <textarea
                  name="reason"
                  rows={3}
                  maxLength={500}
                  required
                  className="mt-1 block w-full rounded border px-3 py-2"
                  placeholder="Describe por qué se cancela la orden"
                />
              </label>

              <input
                name="idempotency_key"
                type="hidden"
                value={crypto.randomUUID()}
              />

              <button
                type="submit"
                className="rounded border border-red-300 px-4 py-2 text-red-700"
              >
                Cancelar
              </button>
            </form>
          )}

        <Link
          href={`/recipes/${order.recipe_id}/ingredients`}
          className="rounded border px-4 py-2"
        >
          Ver Ingredientes
        </Link>

        <Link
         href={`/production-orders/${order.id}/consumptions`}
         className="rounded border px-4 py-2"
        >
          Ver Consumos
       </Link>

        <Link
  href={`/lots/production/${order.id}`}
  className="rounded border px-4 py-2"
>
  Ver Trazabilidad
</Link>

        {canShowCostSettlementForm && (
          <ProductionCostForm
            productionOrderId={order.id}
            idempotencyKey={costSettlementIdempotencyKey}
            laborCost={Number(currentCost?.labor_cost ?? 0)}
            overheadCost={Number(currentCost?.overhead_cost ?? 0)}
          />
        )}

        {currentCost && (
          <Link href={`/production-costs/${order.id}`} className="rounded border px-4 py-2">
            Ver Costos
          </Link>
        )}

        {order.production_status === 'completed' && (
          <Link
            href={`/qa/create?production_order_id=${order.id}`}
            className="rounded border px-4 py-2"
          >
            Inspeccionar calidad
          </Link>
        )}
      </div>
    </main>
  );
}
