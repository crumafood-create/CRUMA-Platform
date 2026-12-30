import { describe, expect, it } from 'vitest';

import { isIntermediateProductionOutput } from './intermediate-production-output';

describe('clasificacion de salidas intermedias', () => {
  it('reconoce un ingrediente preparado en kg antes de que una receta lo consuma', () => {
    expect(isIntermediateProductionOutput({
      usedByAnotherRecipe: false,
      productFamilySlug: 'ingredientes-preparados',
      unitCode: 'kg',
    })).toBe(true);
  });

  it('conserva las piezas enteras para presentaciones en piezas de esa familia', () => {
    expect(isIntermediateProductionOutput({
      usedByAnotherRecipe: false,
      productFamilySlug: 'ingredientes-preparados',
      unitCode: 'pza',
    })).toBe(false);
  });

  it('reconoce como intermedia una salida ya usada por otra receta', () => {
    expect(isIntermediateProductionOutput({
      usedByAnotherRecipe: true,
      productFamilySlug: null,
      unitCode: 'kg',
    })).toBe(true);
  });

  it('mantiene los productos terminados no referenciados como piezas enteras', () => {
    expect(isIntermediateProductionOutput({
      usedByAnotherRecipe: false,
      productFamilySlug: 'tequenos',
      unitCode: 'pza',
    })).toBe(false);
  });
});
