import type { PublicTableRow } from '@/infrastructure/integrations/supabase/database.types';

import {
  PRODUCTION_STATUS,
  type ProductionStatus,
} from '../domain/constants';

type ProductionOrderRow = PublicTableRow<'production_orders'>;
type RawMaterialLotRow = PublicTableRow<'raw_material_lots'>;
type StockQuantity = {
  quantity: RawMaterialLotRow['quantity'] | null;
};

export type IntermediateLotForAllocation = Readonly<{
  id: string;
  product_id: string;
  lot_number: string;
  quantity: number;
  expiration_date: string | null;
  remaining_value: number | null;
}>;

export type IntermediateLotAllocationPreview = Readonly<{
  productLotId: string;
  productId: string;
  lotNumber: string;
  quantity: number;
}>;
type ProductionOrderSelection = Pick<
  ProductionOrderRow,
  | 'id'
  | 'recipe_id'
  | 'planned_quantity'
  | 'produced_quantity'
  | 'production_status'
  | 'notes'
>;

export type ProductionOrderState = Omit<
  ProductionOrderSelection,
  'production_status'
> & { production_status: ProductionStatus };

function isProductionStatus(value: unknown): value is ProductionStatus {
  return (
    value === PRODUCTION_STATUS.DRAFT ||
    value === PRODUCTION_STATUS.RELEASED ||
    value === PRODUCTION_STATUS.IN_PROGRESS ||
    value === PRODUCTION_STATUS.COMPLETED ||
    value === PRODUCTION_STATUS.CANCELLED
  );
}

export function assertProductionStatus(value: unknown): ProductionStatus {
  if (!isProductionStatus(value)) {
    throw new Error('Estado de producción fuera del contrato.');
  }

  return value;
}

export function canCancelProductionOrder(status: ProductionStatus): boolean {
  return (
    status === PRODUCTION_STATUS.DRAFT ||
    status === PRODUCTION_STATUS.RELEASED
  );
}

export function toProductionOrderState(
  order: ProductionOrderSelection,
): ProductionOrderState {
  return {
    ...order,
    production_status: assertProductionStatus(order.production_status),
  };
}

export function calculateRequiredQuantity(
  quantityPerRecipeYield: number,
  plannedQuantity: number,
  recipeYieldQuantity = 1,
): number {
  if (recipeYieldQuantity <= 0) {
    throw new Error('El rendimiento de la receta debe ser mayor que cero.');
  }

  return quantityPerRecipeYield * plannedQuantity / recipeYieldQuantity;
}

export function getPendingIngredientStockStatus(
  requiredQuantity: number,
  consumedQuantity: number,
  availableQuantity: number,
): { pendingQuantity: number; shortageQuantity: number; sufficient: boolean } {
  const pendingQuantity = Math.max(requiredQuantity - consumedQuantity, 0);
  const shortageQuantity = Math.max(pendingQuantity - availableQuantity, 0);
  return {
    pendingQuantity,
    shortageQuantity,
    sufficient: shortageQuantity === 0,
  };
}

export function getIntermediateProductStockStatus(
  requiredQuantity: number,
  consumedQuantity: number,
  lots: readonly { quantity: number; remaining_value: number | null }[],
  reservedQuantity = 0,
) {
  const roundQuantity = (quantity: number) => Math.round(quantity * 10_000) / 10_000;
  const physicalQuantity = roundQuantity(lots.reduce((total, lot) => total + lot.quantity, 0));
  const availableValuedQuantity = roundQuantity(lots.reduce(
    (total, lot) => total + (lot.remaining_value === null ? 0 : lot.quantity),
    0,
  ));
  const valuedQuantity = roundQuantity(
    availableValuedQuantity + Math.max(reservedQuantity, 0),
  );
  const pendingResult = getPendingIngredientStockStatus(
    requiredQuantity,
    consumedQuantity,
    valuedQuantity,
  );
  const pending = {
    ...pendingResult,
    pendingQuantity: roundQuantity(pendingResult.pendingQuantity),
    shortageQuantity: roundQuantity(pendingResult.shortageQuantity),
  };

  return {
    ...pending,
    physicalQuantity,
    valuedQuantity,
    unvaluedQuantity: roundQuantity(physicalQuantity - availableValuedQuantity),
  };
}

export function allocateIntermediateLotsFefo(
  requirements: readonly { productId: string; quantity: number }[],
  lots: readonly IntermediateLotForAllocation[],
): IntermediateLotAllocationPreview[] {
  const round = (quantity: number) => Math.round(quantity * 10_000) / 10_000;
  const compareLots = (left: IntermediateLotForAllocation, right: IntermediateLotForAllocation) => {
    if (left.expiration_date !== right.expiration_date) {
      if (left.expiration_date === null) return 1;
      if (right.expiration_date === null) return -1;
      return left.expiration_date.localeCompare(right.expiration_date);
    }
    return left.quantity - right.quantity
      || left.lot_number.localeCompare(right.lot_number)
      || left.id.localeCompare(right.id);
  };

  const allocations: IntermediateLotAllocationPreview[] = [];
  for (const requirement of requirements) {
    let pending = round(Math.max(requirement.quantity, 0));
    const eligibleLots = lots
      .filter((lot) => lot.product_id === requirement.productId
        && lot.quantity > 0
        && lot.remaining_value !== null)
      .sort(compareLots);

    for (const lot of eligibleLots) {
      if (pending <= 0) break;
      const allocated = round(Math.min(lot.quantity, pending));
      if (allocated <= 0) continue;
      allocations.push({
        productLotId: lot.id,
        productId: lot.product_id,
        lotNumber: lot.lot_number,
        quantity: allocated,
      });
      pending = round(pending - allocated);
    }
  }
  return allocations;
}

export function sumAvailableStock(
  lots: readonly StockQuantity[],
): number {
  return lots.reduce((total, lot) => total + Number(lot.quantity ?? 0), 0);
}
