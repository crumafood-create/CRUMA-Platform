export type CheeseGratingSourceType = 'trim' | 'raw_cheddar';

function addCalendarDays(date: string, days: number): string {
  const result = new Date(`${date}T00:00:00.000Z`);
  result.setUTCDate(result.getUTCDate() + days);
  return result.toISOString().slice(0, 10);
}

export function getCheeseGratingExpirationDate(
  sourceType: CheeseGratingSourceType,
  sourceExpirationDate: string | null,
  preparationDate: string,
): string | null {
  if (sourceType === 'trim') return sourceExpirationDate;
  if (!sourceExpirationDate) return null;
  const internalExpirationDate = addCalendarDays(preparationDate, 7);
  return sourceExpirationDate < internalExpirationDate
    ? sourceExpirationDate
    : internalExpirationDate;
}
