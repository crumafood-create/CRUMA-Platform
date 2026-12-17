'use server';

import { revalidatePath } from 'next/cache';
import { redirect } from 'next/navigation';

import { requireTypedAuthorizedAction } from '@/modules/identity/guards/action.guard';
import { PERMISSIONS } from '@/modules/identity/permissions/permissions.constants';
import {
  buildCheeseCutRequest,
  buildCheeseGratingRequest,
  buildHamGratingRequest,
} from '@/modules/production/application/cheese-preparation-contract';
import {
  recordCheeseCut,
  recordCheeseGrating,
  recordHamGrating,
} from '@/modules/production/application/cheese-preparation-repository';

function redirectWithPreparationError(error: unknown): never {
  const message = error instanceof Error
    ? error.message.slice(0, 300)
    : 'No fue posible registrar la preparación. Revisa los datos e inténtalo de nuevo.';
  redirect(`/ingredient-preparation?error=${encodeURIComponent(message)}`);
}

export async function recordCheeseCutAction(formData: FormData) {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.INVENTORY_ADJUSTMENT_CREATE,
  );
  try {
    await recordCheeseCut(supabase, buildCheeseCutRequest(formData));
  } catch (error) {
    redirectWithPreparationError(error);
  }
  revalidatePath('/ingredient-preparation');
  revalidatePath('/raw-materials');
  revalidatePath('/inventory-stock');
  revalidatePath('/inventory');
  redirect('/ingredient-preparation?cut=recorded');
}

export async function recordCheeseGratingAction(formData: FormData) {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.INVENTORY_ADJUSTMENT_CREATE,
  );
  try {
    await recordCheeseGrating(supabase, buildCheeseGratingRequest(formData));
  } catch (error) {
    redirectWithPreparationError(error);
  }
  revalidatePath('/ingredient-preparation');
  revalidatePath('/raw-materials');
  revalidatePath('/inventory-stock');
  revalidatePath('/inventory');
  redirect('/ingredient-preparation?grate=recorded');
}

export async function recordHamGratingAction(formData: FormData) {
  const { supabase } = await requireTypedAuthorizedAction(
    PERMISSIONS.INVENTORY_ADJUSTMENT_CREATE,
  );
  try {
    await recordHamGrating(supabase, buildHamGratingRequest(formData));
  } catch (error) {
    redirectWithPreparationError(error);
  }
  revalidatePath('/ingredient-preparation');
  revalidatePath('/raw-materials');
  revalidatePath('/inventory-stock');
  revalidatePath('/inventory');
  redirect('/ingredient-preparation?ham=recorded');
}
