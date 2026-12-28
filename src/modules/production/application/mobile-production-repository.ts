import type { TypedSupabaseClient } from '@/infrastructure/integrations/supabase/database.types';

import {
  groupProductionItemStatuses,
  normalizeMobileProductionItem,
  normalizeMobileProductionOrder,
  normalizeMobileProductionSummary,
  uniqueProductionIds,
  type MobileProductionDetail,
  type MobileProductionItemSelection,
  type MobileProductionOrderSummary,
  type MobileProductionUnit,
  type MobileRawMaterial,
} from './mobile-production-contract';

const MOBILE_ORDER_COLUMNS =
  'id, production_number, recipe_id, planned_quantity, produced_quantity, production_status, created_at';

type RecipeDetails = {
  name: string;
  unit: MobileProductionUnit | null;
};

async function loadRecipeDetails(
  supabase: TypedSupabaseClient,
  recipeIds: readonly string[],
): Promise<Map<string, RecipeDetails>> {
  const details = new Map<string, RecipeDetails>();

  if (recipeIds.length === 0) return details;

  const { data, error } = await supabase
    .from('recipes')
    .select('id, name, unit_of_measure_id')
    .in('id', uniqueProductionIds(recipeIds));

  if (error) throw new Error(error.message);

  const recipes = data ?? [];
  const unitIds = uniqueProductionIds(
    recipes.flatMap((recipe) => recipe.unit_of_measure_id ? [recipe.unit_of_measure_id] : []),
  );
  const units = new Map<string, MobileProductionUnit>();

  if (unitIds.length > 0) {
    const { data: unitRows, error: unitsError } = await supabase
      .from('units_of_measure')
      .select('id, code, name')
      .in('id', unitIds);

    if (unitsError) throw new Error(unitsError.message);

    for (const unit of unitRows ?? []) {
      units.set(unit.id, { code: unit.code, name: unit.name });
    }
  }

  for (const recipe of recipes) {
    details.set(recipe.id, {
      name: recipe.name,
      unit: recipe.unit_of_measure_id ? units.get(recipe.unit_of_measure_id) ?? null : null,
    });
  }

  return details;
}

async function loadRawMaterials(
  supabase: TypedSupabaseClient,
  materialIds: readonly string[],
): Promise<Map<string, MobileRawMaterial>> {
  const materials = new Map<string, MobileRawMaterial>();

  if (materialIds.length === 0) return materials;

  const { data, error } = await supabase
    .from('raw_materials')
    .select('id, name')
    .in('id', uniqueProductionIds(materialIds));

  if (error) throw new Error(error.message);

  for (const material of data ?? []) {
    materials.set(material.id, material);
  }

  return materials;
}

async function loadOrderItemStatuses(
  supabase: TypedSupabaseClient,
  orderIds: readonly string[],
) {
  if (orderIds.length === 0) return groupProductionItemStatuses([]);

  const { data, error } = await supabase
    .from('production_order_items')
    .select('production_order_id, status')
    .in('production_order_id', uniqueProductionIds(orderIds));

  if (error) throw new Error(error.message);

  return groupProductionItemStatuses(data ?? []);
}

async function loadOrderItems(
  supabase: TypedSupabaseClient,
  orderId: string,
): Promise<MobileProductionItemSelection[]> {
  const { data, error } = await supabase
    .from('production_order_items')
    .select('id, raw_material_id, planned_quantity, consumed_quantity, status')
    .eq('production_order_id', orderId)
    .order('created_at', { ascending: true });

  if (error) throw new Error(error.message);

  return data ?? [];
}

export async function fetchMobileProductionOrders(
  supabase: TypedSupabaseClient,
): Promise<MobileProductionOrderSummary[]> {
  const { data, error } = await supabase
    .from('production_orders')
    .select(MOBILE_ORDER_COLUMNS)
    .order('created_at', { ascending: false });

  if (error) throw new Error(error.message);

  const orders = data ?? [];

  if (orders.length === 0) return [];

  const [recipes, items] = await Promise.all([
    loadRecipeDetails(supabase, orders.map((order) => order.recipe_id)),
    loadOrderItemStatuses(supabase, orders.map((order) => order.id)),
  ]);

  return orders.map((order) =>
    normalizeMobileProductionSummary(
      order,
      recipes.get(order.recipe_id)?.name,
      items.get(order.id) ?? [],
      recipes.get(order.recipe_id)?.unit,
    ),
  );
}

export async function fetchMobileProductionDetail(
  supabase: TypedSupabaseClient,
  orderId: string,
): Promise<MobileProductionDetail> {
  const { data: order, error } = await supabase
    .from('production_orders')
    .select(MOBILE_ORDER_COLUMNS)
    .eq('id', orderId)
    .single();

  if (error || !order) {
    throw new Error(error?.message ?? 'Orden de producción no encontrada.');
  }

  const [recipes, rows] = await Promise.all([
    loadRecipeDetails(supabase, [order.recipe_id]),
    loadOrderItems(supabase, orderId),
  ]);

  // This mobile flow consumes raw materials by FEFO lot. Intermediate-product
  // ingredients are handled by the mass-lot lifecycle, not this screen.
  const materialRows = rows.filter(
    (row): row is typeof row & { raw_material_id: string } =>
      row.raw_material_id !== null,
  );

  const materials = await loadRawMaterials(
    supabase,
    materialRows.map((row) => row.raw_material_id),
  );

  return {
    order: normalizeMobileProductionOrder(
      order,
      recipes.get(order.recipe_id)?.name,
      recipes.get(order.recipe_id)?.unit,
    ),
    items: materialRows.map((row) =>
      normalizeMobileProductionItem(row, materials.get(row.raw_material_id)),
    ),
  };
}
