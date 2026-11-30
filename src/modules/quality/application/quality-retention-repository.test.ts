import { describe, expect, it, vi } from 'vitest';

import type { TypedSupabaseClient } from '@/infrastructure/integrations/supabase/database.types';

import {
  closeQualityRetentionDay,
  getQualityRetentionDailyCloses,
  getQualityRetentionMonthlyIndicator,
} from './quality-retention-repository';

function rpcClientReturning(data: unknown) {
  return {
    rpc: vi.fn().mockResolvedValue({ data, error: null }),
  } as unknown as TypedSupabaseClient & { rpc: ReturnType<typeof vi.fn> };
}

function dailyCloseClientReturning(data: unknown) {
  const query = {
    select: vi.fn().mockReturnThis(),
    order: vi.fn().mockReturnThis(),
    limit: vi.fn().mockResolvedValue({ data, error: null }),
  };
  return {
    from: vi.fn().mockReturnValue(query),
    query,
  } as unknown as TypedSupabaseClient & {
    from: ReturnType<typeof vi.fn>;
    query: typeof query;
  };
}

describe('quality retention repository', () => {
  it('closes the selected local day through the guarded RPC', async () => {
    const client = rpcClientReturning('close-1');
    await expect(closeQualityRetentionDay(client, '2026-11-17')).resolves.toBe('close-1');
    expect(client.rpc).toHaveBeenCalledWith('close_quality_retention_day', {
      p_close_date: '2026-11-17',
    });
  });

  it('loads each close with its captured product, lot, and quantity details', async () => {
    const daily = dailyCloseClientReturning([{
      id: 'close-1',
      close_date: '2026-11-17',
      closed_at: '2026-11-17T14:00:00Z',
      items: [
        {
          id: 'item-a',
          quantity: 3,
          sample: {
            status: 'released',
            lot: {
              lot_number: 'LOT-A',
              product: { name: 'Tequeños Party' },
            },
          },
        },
        {
          id: 'item-b',
          quantity: 9,
          sample: {
            status: 'released',
            lot: {
              lot_number: 'LOT-B',
              product: { name: 'Empanadas Mini' },
            },
          },
        },
      ],
    }]);
    await expect(getQualityRetentionDailyCloses(daily)).resolves.toEqual([
      {
        id: 'close-1',
        close_date: '2026-11-17',
        closed_at: '2026-11-17T14:00:00Z',
        retained_sample_count: 2,
        retained_quantity: 12,
        items: [
          { id: 'item-b', product_name: 'Empanadas Mini', lot_number: 'LOT-B', quantity: 9 },
          { id: 'item-a', product_name: 'Tequeños Party', lot_number: 'LOT-A', quantity: 3 },
        ],
      },
    ]);
    expect(daily.from).toHaveBeenCalledWith('quality_retention_daily_closes');
    expect(daily.query.select).toHaveBeenCalledWith(expect.stringContaining('quality_retention_daily_close_items'));
    expect(daily.query.limit).toHaveBeenCalledWith(31);

    const monthly = rpcClientReturning([{ retained_quantity: 3, gross_production_quantity: 48 }]);
    await expect(getQualityRetentionMonthlyIndicator(monthly, '2026-10-01')).resolves.toEqual([
      { retained_quantity: 3, gross_production_quantity: 48 },
    ]);
    expect(monthly.rpc).toHaveBeenCalledWith('get_quality_retention_monthly_indicator', {
      p_month: '2026-10-01',
    });
  });
});
