export const PREPARED_INGREDIENT_PRODUCT_FAMILY_SLUG =
  'ingredientes-preparados';

export function isIntermediateProductionOutput(input: {
  usedByAnotherRecipe: boolean;
  productFamilySlug: string | null;
  unitCode: string | null;
}): boolean {
  return input.usedByAnotherRecipe || (
    input.productFamilySlug === PREPARED_INGREDIENT_PRODUCT_FAMILY_SLUG
    && input.unitCode === 'kg'
  );
}
