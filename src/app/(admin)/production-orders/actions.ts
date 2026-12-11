'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';

import type { TypedSupabaseClient } from '@/infrastructure/integrations/supabase/database.types';
import { requireTypedAuthorizedAction } from '@/modules/identity/guards/action.guard';
import { PERMISSIONS } from '@/modules/identity/permissions/permissions.constants';
import {
  buildMeasuredIntermediateOutputCompletionRequest,
  buildProductionMassLotSurplusRequest,
  buildProductionOutputCompletionRequest,
} from '@/modules/production/application/production-output-completion-contract';
import {
  completeProductionOutputToQuarantine,
  completeProductionOutputWithMassLotYield,
  completeProductionOrderWithMassOutput,
  completeProductionOrderWithMeasuredIntermediateOutput,
} from '@/modules/production/application/production-output-completion-repository';
import {
  buildProductionOrderMeasuredStartRequest,
  buildProductionOrderPhysicalWithdrawalRequest,
  buildProductionOrderCreationRequest,
  buildProductionOrderTransitionRequest,
} from '@/modules/production/application/production-order-lifecycle-contract';
import {
  createProductionOrderDraft,
  confirmProductionOrderProductLotWithdrawals,
  disposeProductionMassSurplusAsWaste,
  startProductionOrderWithMassSurplusReuse,
  startProductionOrderWithMeasuredProductWithdrawals,
  transitionProductionOrderLifecycle,
} from '@/modules/production/application/production-order-lifecycle-repository';
import {
  calculateRequiredQuantity,
  sumAvailableStock,
} from '@/modules/production/application/production-order-contract';
import { isIntermediateProductionOutput } from '@/modules/production/application/intermediate-production-output';

/**
 * Valida que hay suficiente stock para los ingredientes de una receta
 * usando raw_material_lots como fuente de verdad.
 */
async function validateRecipeStockAvailability(
  supabase: TypedSupabaseClient,
  recipeId: string,
  plannedQuantity: number,
) {
  const { data: recipe, error: recipeError } = await supabase
    .from('recipes')
    .select('id, yield_quantity')
    .eq('id', recipeId)
    .single();

  if (recipeError || !recipe) {
    throw new Error(recipeError?.message ?? 'Receta no encontrada');
  }

  const { data: recipeItems, error: itemsError } = await supabase
    .from('recipe_items')
    .select('raw_material_id, quantity')
    .eq('recipe_id', recipeId);

  if (itemsError) {
    throw new Error(itemsError.message);
  }

  const items = recipeItems ?? [];

  if (items.length === 0) {
    return true;
  }

  for (const item of items) {
    if (!item.raw_material_id) {
      // Product intermediates are weighed and reserved from released lots
      // when the order starts, not while it is planned.
      continue;
    }

    const rawMaterialId = item.raw_material_id;
    const required = calculateRequiredQuantity(
      item.quantity,
      plannedQuantity,
      recipe.yield_quantity,
    );

    const { data: lots, error: lotsError } =
  await supabase
    .from('raw_material_lots')
    .select('quantity')
    .eq(
      'raw_material_id',
      rawMaterialId,
    )
    .eq('status', 'available')
    .gt('quantity', 0);

    if (lotsError) {
      throw new Error(
        `No se puede verificar stock para ingrediente ${rawMaterialId}: ${lotsError.message}`,
      );
    }

    const available = sumAvailableStock(lots ?? []);

    if (available < required) {
      throw new Error(
        `Stock insuficiente para el ingrediente ${item.raw_material_id}. Disponible: ${available}, Requerido: ${required}`,
      );
    }
  }

  return true;
}

/**
 * Revalida las rutas relacionadas con producción e inventario
 */
function revalidateProductionRoutes(orderId: string): void {
  revalidatePath('/production-orders');
  revalidatePath(`/production-orders/${orderId}`);
  revalidatePath('/inventory-stock');
  revalidatePath('/inventory');
  revalidatePath('/inventory-atp');
}

// ============================================================================
// ACCIONES PRINCIPALES
// ============================================================================

/**
 * Crea atómicamente una orden en borrador y su plan
 * de materiales.
 */
export async function createProductionOrder(
  _previousState: { error: string | null },
  formData: FormData,
): Promise<{ error: string | null }> {
  const { supabase } =
    await requireTypedAuthorizedAction(
      PERMISSIONS.PRODUCTION_ORDER_CREATE,
    );

  const request =
    buildProductionOrderCreationRequest({
      recipeId:
        formData.get('recipe_id'),
      plannedQuantity: Number(
        formData.get('planned_quantity'),
      ),
      notes:
        formData.get('notes'),
      idempotencyKey:
        formData.get('idempotency_key'),
    });

  await validateRecipeStockAvailability(
    supabase,
    request.recipeId,
    request.plannedQuantity,
  );

  await createProductionOrderDraft(
    supabase,
    request,
  );

  revalidatePath('/production-orders');
  redirect('/production-orders');
}

/**
 * Libera atómicamente una orden:
 * draft → released.
 */
export async function releaseProductionOrder(
  orderId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } =
    await requireTypedAuthorizedAction(
      PERMISSIONS.PRODUCTION_ORDER_RELEASE,
    );

  const request =
    buildProductionOrderTransitionRequest({
      productionOrderId: orderId,
      transition: 'release',
      reason:
        formData.get('reason'),
      idempotencyKey:
        formData.get('idempotency_key'),
    });

  const transitionedOrderId =
    await transitionProductionOrderLifecycle(
      supabase,
      request,
    );

  revalidatePath('/production-orders');
  revalidatePath(
    `/production-orders/${transitionedOrderId}`,
  );
  redirect(`/production-orders/${transitionedOrderId}`);
}

/**
 * Inicia atómicamente una orden:
 * released → in_progress.
 */
export async function startProductionOrder(
  orderId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } =
    await requireTypedAuthorizedAction(
      PERMISSIONS.PRODUCTION_ORDER_START,
    );

  const request =
    buildProductionOrderTransitionRequest({
      productionOrderId: orderId,
      transition: 'start',
      reason:
        formData.get('reason'),
      idempotencyKey:
        formData.get('idempotency_key'),
    });

  let transitionedOrderId: string;

  if (request.transition === 'start') {
    const { data: massItems, error } = await supabase
      .from('production_order_items')
      .select('*')
      .eq('production_order_id', orderId);

    if (error) throw new Error(error.message);

    const hasMassIngredient = (massItems ?? []).some(
      (item) => item.product_id !== null,
    );
    const surplusReservations = [...formData.entries()]
      .flatMap(([name, value]) => {
        const prefix = 'reuse_mass_surplus_';
        return name.startsWith(prefix) && value === 'on'
          ? [name.slice(prefix.length)]
          : [];
      });

    if (hasMassIngredient) {
      const productWithdrawals = [...formData.entries()]
        .flatMap(([name, value]) => {
          const prefix = 'product_withdrawal_';
          return name.startsWith(prefix)
            ? [{
                productId: name.slice(prefix.length),
                quantity: typeof value === 'string' ? Number(value) : Number.NaN,
              }]
            : [];
        });
      transitionedOrderId = await startProductionOrderWithMeasuredProductWithdrawals(
        supabase,
        buildProductionOrderMeasuredStartRequest({
          productionOrderId: orderId,
          productWithdrawals,
          idempotencyKey: request.idempotencyKey,
        }),
      );
    } else if (surplusReservations.length > 0) {
      transitionedOrderId = await startProductionOrderWithMassSurplusReuse(
        supabase,
        {
          productionOrderId: orderId,
          reservationIds: surplusReservations,
          idempotencyKey: request.idempotencyKey,
        },
      );
    } else {
      transitionedOrderId = await transitionProductionOrderLifecycle(
        supabase,
        request,
      );
    }
  } else {
    transitionedOrderId = await transitionProductionOrderLifecycle(
      supabase,
      request,
    );
  }

  revalidatePath('/production-orders');
  revalidatePath(
    `/production-orders/${transitionedOrderId}`,
  );
}

export async function confirmProductionOrderProductLotWithdrawalsAction(
  orderId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } = await requireTypedAuthorizedAction(PERMISSIONS.PRODUCTION_ORDER_START);
  const reservationIds = [...formData.entries()].flatMap(([name, value]) =>
    name === 'physical_withdrawal_reservation_id' && typeof value === 'string'
      ? [value]
      : [],
  );
  await confirmProductionOrderProductLotWithdrawals(
    supabase,
    buildProductionOrderPhysicalWithdrawalRequest({
      productionOrderId: orderId,
      reservationIds,
      idempotencyKey: formData.get('idempotency_key'),
    }),
  );
  revalidatePath(`/production-orders/${orderId}`);
  revalidatePath('/production-orders');
}

/**
 * Cancela atómicamente una orden desde draft o
 * released y conserva el motivo en auditoría.
 */
export async function cancelProductionOrder(
  orderId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } =
    await requireTypedAuthorizedAction(
      PERMISSIONS.PRODUCTION_ORDER_CANCEL,
    );

  const request =
    buildProductionOrderTransitionRequest({
      productionOrderId: orderId,
      transition: 'cancel',
      reason:
        formData.get('reason'),
      idempotencyKey:
        formData.get('idempotency_key'),
    });

  const transitionedOrderId =
    await transitionProductionOrderLifecycle(
      supabase,
      request,
    );

  revalidatePath('/production-orders');
  revalidatePath(
    `/production-orders/${transitionedOrderId}`,
  );
}

/**
 * Completa una orden de producción (in_progress → completed)
 *
 * 1. Valida el estado de la orden.
 * 2. Exige que todos los materiales hayan sido consumidos físicamente.
 * 3. Registra la entrada del producto terminado.
 * 4. Marca la orden como completada.
 */
export async function completeProductionOrder(
  orderId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } =
    await requireTypedAuthorizedAction(
      PERMISSIONS.PRODUCTION_ORDER_COMPLETE,
    );

  const wasteQuantity =
    formData.get('waste_quantity');

  const completionInput = {
      productionOrderId: orderId,
      producedQuantity: Number(
        formData.get('produced_quantity'),
      ),
      wasteQuantity:
        typeof wasteQuantity === 'string' &&
        wasteQuantity.trim() !== ''
          ? Number(wasteQuantity)
          : wasteQuantity,
      varianceReason:
        formData.get('variance_reason'),
      idempotencyKey:
        formData.get('idempotency_key'),
    };

  const { data: orderItems, error: orderItemsError } = await supabase
    .from('production_order_items')
    .select('product_id, raw_material_id')
    .eq('production_order_id', orderId);

  if (orderItemsError) {
    throw new Error('No fue posible comprobar los ingredientes de la orden.');
  }
  const { data: orderHeader, error: orderHeaderError } = await supabase
    .from('production_orders')
    .select('recipe_id')
    .eq('id', orderId)
    .single();
  if (orderHeaderError || !orderHeader) {
    throw new Error('No fue posible identificar la receta de la orden.');
  }

  const usesIntermediateProduct = (orderItems ?? []).some(
    (item) => item.product_id !== null && item.raw_material_id === null,
  );
  const { data: outputRecipe, error: outputRecipeError } = await supabase
    .from('recipes')
    .select('product_id')
    .eq('id', orderHeader.recipe_id)
    .single();
  if (outputRecipeError || !outputRecipe) {
    throw new Error('No fue posible identificar el producto de la receta.');
  }
  const [
    { count: intermediateUseCount, error: intermediateUseError },
    { data: outputProduct, error: outputProductError },
  ] = await Promise.all([
    supabase
      .from('recipe_items')
      .select('id', { count: 'exact', head: true })
      .eq('product_id', outputRecipe.product_id),
    supabase
      .from('products')
      .select('family_id, unit_of_measure_id')
      .eq('id', outputRecipe.product_id)
      .single(),
  ]);
  if (intermediateUseError) {
    throw new Error('No fue posible identificar si la salida es una masa intermedia.');
  }
  if (outputProductError || !outputProduct) {
    throw new Error('No fue posible identificar la clasificación del producto de salida.');
  }
  const [
    { data: outputFamily, error: outputFamilyError },
    { data: outputUnit, error: outputUnitError },
  ] = await Promise.all([
    outputProduct.family_id
      ? supabase.from('product_families').select('slug').eq('id', outputProduct.family_id).eq('is_active', true).is('deleted_at', null).maybeSingle()
      : Promise.resolve({ data: null, error: null }),
    outputProduct.unit_of_measure_id
      ? supabase.from('units_of_measure').select('code').eq('id', outputProduct.unit_of_measure_id).maybeSingle()
      : Promise.resolve({ data: null, error: null }),
  ]);
  if (outputFamilyError || outputUnitError) {
    throw new Error('No fue posible consultar la familia o unidad del producto de salida.');
  }
  const isIntermediateOutput = isIntermediateProductionOutput({
    usedByAnotherRecipe: (intermediateUseCount ?? 0) > 0,
    productFamilySlug: outputFamily?.slug ?? null,
    unitCode: outputUnit?.code ?? null,
  });

  if (isIntermediateOutput && usesIntermediateProduct) {
    const lotSurpluses = [...formData.entries()]
      .flatMap(([name, value]) => {
        const prefix = 'mass_surplus_';
        return name.startsWith(prefix)
          ? [{ productLotId: name.slice(prefix.length), surplusQuantity: value }]
          : [];
      });
    await completeProductionOrderWithMeasuredIntermediateOutput(
      supabase,
      buildMeasuredIntermediateOutputCompletionRequest({
        productionOrderId: orderId,
        actualMassQuantity: Number(formData.get('actual_mass_quantity')),
        lotSurpluses,
        idempotencyKey: String(formData.get('idempotency_key') ?? ''),
      }),
    );
  } else if (usesIntermediateProduct) {
    const lotSurpluses = [...formData.entries()]
      .flatMap(([name, value]) => {
        const prefix = 'mass_surplus_';
        return name.startsWith(prefix)
          ? [{
              productLotId: name.slice(prefix.length),
              surplusQuantity: value,
            }]
          : [];
      });

    const request = buildProductionMassLotSurplusRequest({
      ...completionInput,
      lotSurpluses,
    });

    await completeProductionOutputWithMassLotYield(
      supabase,
      request,
    );
  } else if (isIntermediateOutput) {
    await completeProductionOrderWithMassOutput(supabase, {
      productionOrderId: orderId,
      actualMassQuantity: Number(formData.get('actual_mass_quantity')),
      idempotencyKey: String(formData.get('idempotency_key') ?? ''),
    });
  } else {
    const request = buildProductionOutputCompletionRequest(completionInput);

    await completeProductionOutputToQuarantine(
      supabase,
      request,
    );
  }

  revalidateProductionRoutes(orderId);
  revalidatePath('/qa');
}

export async function disposeMassSurplusAsWaste(
  reservationId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.PRODUCTION_ORDER_COMPLETE,
  );
  const reason = formData.get('reason');
  if (typeof reason !== 'string' || !reason.trim()) {
    throw new Error('Indica por qué el sobrante se registra como merma.');
  }
  await disposeProductionMassSurplusAsWaste(
    supabase,
    reservationId,
    reason,
  );
  revalidatePath('/production-orders');
}

export async function returnIntermediateSurplusToSourceLot(
  reservationId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.PRODUCTION_ORDER_COMPLETE,
  );
  const evidence = formData.get('conservation_evidence');
  if (typeof evidence !== 'string' || !evidence.trim()) {
    throw new Error('Registra evidencia positiva de conservación para devolver el sobrante.');
  }
  const { error } = await supabase.rpc(
    'return_production_intermediate_surplus_to_source_lot',
    { p_reservation_id: reservationId, p_conservation_evidence: evidence.trim() },
  );
  if (error) throw new Error(error.message);
  revalidatePath('/production-orders');
  revalidatePath('/qa');
}

export async function recordIntermediateSurplusUnresolved(
  reservationId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.PRODUCTION_ORDER_COMPLETE,
  );
  const reason = formData.get('reason');
  if (typeof reason !== 'string' || !reason.trim()) {
    throw new Error('Registra el motivo de la diferencia pendiente.');
  }
  const { error } = await supabase.rpc(
    'record_production_intermediate_surplus_unresolved',
    { p_reservation_id: reservationId, p_reason: reason.trim() },
  );
  if (error) throw new Error(error.message);
  revalidatePath('/production-orders');
  revalidatePath('/qa');
}

export async function approveIntermediateOverconsumption(
  productionOrderItemId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.PRODUCTION_ORDER_COMPLETE,
  );
  const reason = formData.get('reason');
  const idempotencyKey = formData.get('idempotency_key');
  if (typeof reason !== 'string' || !reason.trim()) {
    throw new Error('El Jefe de Producción debe documentar el motivo de la aprobación.');
  }
  if (typeof idempotencyKey !== 'string' || !idempotencyKey.trim()) {
    throw new Error('La clave de la revisión no es válida.');
  }
  const { error } = await supabase.rpc(
    'approve_production_intermediate_overconsumption',
    {
      p_production_order_item_id: productionOrderItemId,
      p_reason: reason.trim(),
      p_idempotency_key: idempotencyKey,
    },
  );
  if (error) throw new Error(error.message);
  revalidatePath('/production-orders');
  revalidatePath('/qa');
}

export async function correctApprovedIntermediateOverconsumptionAsReturnedSurplus(
  productionOrderItemId: string,
  formData: FormData,
): Promise<void> {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.PRODUCTION_ORDER_COMPLETE,
  );
  const reservationId = formData.get('reservation_id');
  const correctionReason = formData.get('correction_reason');
  const conservationEvidence = formData.get('conservation_evidence');
  const idempotencyKey = formData.get('idempotency_key');
  if (typeof reservationId !== 'string' || !reservationId.trim()) {
    throw new Error('Selecciona el lote al que se devolverán los 20 g.');
  }
  if (typeof correctionReason !== 'string' || !correctionReason.trim()) {
    throw new Error('Describe por qué se corrige el consumo registrado.');
  }
  if (typeof conservationEvidence !== 'string' || !conservationEvidence.trim()) {
    throw new Error('Registra evidencia positiva de que el sobrante se conservó correctamente.');
  }
  if (typeof idempotencyKey !== 'string' || !idempotencyKey.trim()) {
    throw new Error('La clave de corrección no es válida.');
  }
  const { error } = await supabase.rpc(
    'correct_approved_production_intermediate_overconsumption_as_returned_surplus',
    {
      p_production_order_item_id: productionOrderItemId,
      p_reservation_id: reservationId,
      p_correction_reason: correctionReason.trim(),
      p_conservation_evidence: conservationEvidence.trim(),
      p_idempotency_key: idempotencyKey,
    },
  );
  if (error) throw new Error(error.message);
  revalidatePath('/production-orders');
  revalidatePath('/qa');
}
