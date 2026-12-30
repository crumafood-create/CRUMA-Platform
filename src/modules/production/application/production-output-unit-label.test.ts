import { describe, expect, it } from 'vitest';

import { formatProductionOutputUnitLabel } from './production-output-unit-label';

describe('unidad para cantidades de salida de produccion', () => {
  it.each([
    [{ code: 'kg', name: 'Kilogramos' }, 'kg'],
    [{ code: 'pza', name: 'Pieza' }, 'piezas'],
    [{ code: 'pieza', name: 'Pieza' }, 'piezas'],
    [{ code: 'l', name: 'Litros' }, 'l - Litros'],
  ] as const)('formatea %s como %s', (unit, expected) => {
    expect(formatProductionOutputUnitLabel(unit)).toBe(expected);
  });

  it('identifica una unidad configurada que no se pudo consultar', () => {
    expect(formatProductionOutputUnitLabel(null)).toBe('Unidad base no disponible');
  });
});
