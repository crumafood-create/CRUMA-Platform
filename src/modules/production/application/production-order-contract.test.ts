import { describe, expect, it } from 'vitest';

import {
  allocateIntermediateLotsFefo,
  assertProductionStatus,
  canCancelProductionOrder,
  calculateRequiredQuantity,
  getIntermediateProductStockStatus,
  getPendingIngredientStockStatus,
  sumAvailableStock,
  toProductionOrderState,
} from './production-order-contract';

describe('contrato tipado de órdenes de producción', () => {
  it.each(['draft', 'released', 'in_progress', 'completed', 'cancelled'])(
    'acepta estado canónico: %s',
    (status) => {
      expect(assertProductionStatus(status)).toBe(status);
    },
  );

  it.each(['', 'pending', null, 1])(
    'rechaza estado fuera del contrato: %j',
    (status) => {
      expect(() => assertProductionStatus(status)).toThrow(
        'Estado de producción fuera del contrato.',
      );
    },
  );

  it('permite cancelar únicamente órdenes draft o released', () => {
    expect(canCancelProductionOrder('draft')).toBe(true);
    expect(canCancelProductionOrder('released')).toBe(true);
    expect(canCancelProductionOrder('in_progress')).toBe(false);
  });

  it('calcula cantidades requeridas con valores exactos', () => {
    expect(calculateRequiredQuantity(2.5, 4)).toBe(10);
  });

  it('escala la cantidad planeada según el rendimiento esperado de la receta', () => {
    expect(calculateRequiredQuantity(2, 50, 100)).toBe(1);
  });

  it('suma stock disponible y normaliza nulos', () => {
    expect(sumAvailableStock([{ quantity: 4 }, { quantity: null }])).toBe(4);
  });

  it('no marca faltante cuando una orden completada ya consumió todo lo requerido', () => {
    expect(getPendingIngredientStockStatus(6, 6, 3)).toEqual({
      pendingQuantity: 0,
      shortageQuantity: 0,
      sufficient: true,
    });
  });

  it('calcula el faltante sobre lo que queda por consumir en una orden parcial', () => {
    expect(getPendingIngredientStockStatus(50, 30, 5)).toEqual({
      pendingQuantity: 20,
      shortageQuantity: 15,
      sufficient: false,
    });
  });

  it('distingue la existencia física del saldo costeado consumible', () => {
    expect(getIntermediateProductStockStatus(0.05, 0.05, [
      { quantity: 0.2, remaining_value: 20 },
      { quantity: 0.1, remaining_value: null },
    ])).toEqual({
      pendingQuantity: 0,
      shortageQuantity: 0,
      sufficient: true,
      physicalQuantity: 0.3,
      valuedQuantity: 0.2,
      unvaluedQuantity: 0.1,
    });
  });

  it('calcula el faltante costeado aunque haya saldo físico sin valor conocido', () => {
    expect(getIntermediateProductStockStatus(0.05, 0, [
      { quantity: 0.03, remaining_value: 3 },
      { quantity: 0.04, remaining_value: null },
    ])).toEqual({
      pendingQuantity: 0.05,
      shortageQuantity: 0.02,
      sufficient: false,
      physicalQuantity: 0.07,
      valuedQuantity: 0.03,
      unvaluedQuantity: 0.04,
    });
  });

  it('asigna primero la caducidad mas proxima y desempata por menor saldo, omitiendo lotes sin costo', () => {
    expect(allocateIntermediateLotsFefo([{ productId: 'mass', quantity: 1 }], [
      { id: 'later', product_id: 'mass', lot_number: 'L-03', quantity: 0.1, expiration_date: '2026-12-05', remaining_value: 10 },
      { id: 'larger', product_id: 'mass', lot_number: 'L-02', quantity: 0.7, expiration_date: '2026-11-30', remaining_value: 70 },
      { id: 'smaller', product_id: 'mass', lot_number: 'L-01', quantity: 0.4, expiration_date: '2026-11-30', remaining_value: 40 },
      { id: 'unvalued', product_id: 'mass', lot_number: 'L-00', quantity: 0.2, expiration_date: '2026-11-29', remaining_value: null },
    ])).toEqual([
      { productLotId: 'smaller', productId: 'mass', lotNumber: 'L-01', quantity: 0.4 },
      { productLotId: 'larger', productId: 'mass', lotNumber: 'L-02', quantity: 0.6 },
    ]);
  });

  it('reparte la cantidad requerida entre lotes consecutivos del mismo producto', () => {
    expect(allocateIntermediateLotsFefo([{ productId: 'cheese', quantity: 0.5 }], [
      { id: 'first', product_id: 'cheese', lot_number: 'C-01', quantity: 0.2, expiration_date: '2026-11-30', remaining_value: 4 },
      { id: 'second', product_id: 'cheese', lot_number: 'C-02', quantity: 0.4, expiration_date: '2026-12-01', remaining_value: 8 },
      { id: 'other-product', product_id: 'ham', lot_number: 'H-01', quantity: 0.5, expiration_date: '2026-11-29', remaining_value: 10 },
    ])).toEqual([
      { productLotId: 'first', productId: 'cheese', lotNumber: 'C-01', quantity: 0.2 },
      { productLotId: 'second', productId: 'cheese', lotNumber: 'C-02', quantity: 0.3 },
    ]);
  });

  it('valida el estado al construir la vista operativa de una orden', () => {
    const state = toProductionOrderState({
      id: 'order-1',
      recipe_id: 'recipe-1',
      planned_quantity: 5,
      produced_quantity: null,
      production_status: 'released',
      notes: null,
    });

    expect(state.production_status).toBe('released');
  });
});

describe('stock de producto intermedio reservado por la orden', () => {
  it('cuenta como suficiente el saldo costeado apartado para esta orden', () => {
    expect(getIntermediateProductStockStatus(0.275, 0, [], 0.275)).toMatchObject({
      pendingQuantity: 0.275,
      shortageQuantity: 0,
      sufficient: true,
      valuedQuantity: 0.275,
    });
  });
});
