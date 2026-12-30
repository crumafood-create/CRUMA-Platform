import { describe, expect, it } from 'vitest';

import { getCheeseGratingExpirationDate } from './cheese-grating-expiration';

describe('cheese grating expiration', () => {
  it('uses seven calendar days for directly grated cheddar when its source lasts longer', () => {
    expect(getCheeseGratingExpirationDate('raw_cheddar', '2026-12-20', '2026-12-10'))
      .toBe('2026-12-17');
  });

  it('caps directly grated cheddar at the source lot expiration', () => {
    expect(getCheeseGratingExpirationDate('raw_cheddar', '2026-12-15', '2026-12-10'))
      .toBe('2026-12-15');
  });

  it('preserves the source expiration for recorte', () => {
    expect(getCheeseGratingExpirationDate('trim', '2026-12-15', '2026-12-10'))
      .toBe('2026-12-15');
  });
});
