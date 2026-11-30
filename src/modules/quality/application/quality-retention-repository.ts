import type { TypedSupabaseClient } from '@/infrastructure/integrations/supabase/database.types';

export type QualityRetentionDailyClose = {
  id: string;
  close_date: string;
  closed_at: string;
  retained_sample_count: number;
  retained_quantity: number;
  items: QualityRetentionDailyCloseItem[];
};

export type QualityRetentionDailyCloseItem = {
  id: string;
  product_name: string;
  lot_number: string;
  quantity: number;
};

export type QualityRetentionMonthlyIndicator = {
  product_id: string;
  product_name: string;
  preparation_type_id: string | null;
  preparation_name: string | null;
  retained_quantity: number;
  gross_production_quantity: number;
  retention_percentage: number | null;
  direct_quality_waste_quantity: number;
  month_closed: boolean;
};

type QualityRetentionRpcClient = {
  rpc: (name: string, args?: Record<string, string | number>) => Promise<{
    data: unknown;
    error: { message: string } | null;
  }>;
};

function retentionClient(supabase: TypedSupabaseClient): QualityRetentionRpcClient {
  return supabase as unknown as QualityRetentionRpcClient;
}

export async function closeQualityRetentionDay(
  supabase: TypedSupabaseClient,
  closeDate: string,
): Promise<string> {
  const { data, error } = await retentionClient(supabase).rpc(
    'close_quality_retention_day',
    { p_close_date: closeDate },
  );
  if (error) throw new Error(error.message);
  if (typeof data !== 'string') throw new Error('El cierre de Calidad no devolvió un identificador.');
  return data;
}

export async function getQualityRetentionDailyCloses(
  supabase: TypedSupabaseClient,
): Promise<QualityRetentionDailyClose[]> {
  const { data, error } = await supabase
    .from('quality_retention_daily_closes')
    .select(`
      id,
      close_date,
      closed_at,
      items:quality_retention_daily_close_items!quality_retention_daily_close_items_daily_close_id_fkey (
        id,
        quantity,
        sample:product_lot_quality_samples!quality_retention_daily_close_items_sample_id_fkey (
          lot:product_lots!product_lot_quality_samples_product_lot_id_fkey (
            lot_number,
            product:products!product_lots_product_id_fkey (name)
          )
        )
      )
    `)
    .order('close_date', { ascending: false })
    .limit(31);
  if (error) throw new Error(error.message);
  return (data ?? []).map((close) => {
    const items = (close.items ?? []).map((item) => {
      const lot = item.sample?.lot;
      const productName = lot?.product?.name;
      if (!lot?.lot_number || !productName) {
        throw new Error(`No se pudo resolver el producto y lote de la muestra del cierre ${close.close_date}.`);
      }
      return {
        id: item.id,
        product_name: productName,
        lot_number: lot.lot_number,
        quantity: item.quantity,
      };
    }).sort((left, right) =>
      left.product_name.localeCompare(right.product_name, 'es')
      || left.lot_number.localeCompare(right.lot_number, 'es'),
    );
    return {
      id: close.id,
      close_date: close.close_date,
      closed_at: close.closed_at,
      retained_sample_count: items.length,
      retained_quantity: items.reduce((total, item) => total + item.quantity, 0),
      items,
    };
  });
}

export async function getQualityRetentionMonthlyIndicator(
  supabase: TypedSupabaseClient,
  month: string,
): Promise<QualityRetentionMonthlyIndicator[]> {
  const { data, error } = await retentionClient(supabase).rpc(
    'get_quality_retention_monthly_indicator',
    { p_month: month },
  );
  if (error) throw new Error(error.message);
  return (data ?? []) as QualityRetentionMonthlyIndicator[];
}
