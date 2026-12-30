export type ProductionOutputUnit = {
  code: string;
  name: string;
};

export function formatProductionOutputUnitLabel(
  unit: ProductionOutputUnit | null | undefined,
): string {
  if (!unit) return 'Unidad base no disponible';

  const code = unit.code.trim();
  const normalizedCode = code.toLowerCase();

  if (normalizedCode === 'kg') return 'kg';
  if (normalizedCode === 'pza' || normalizedCode === 'pieza') return 'piezas';
  return unit.name ? `${code} - ${unit.name}` : code;
}
