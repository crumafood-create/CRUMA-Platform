const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type ProductionOrderCreationInput = {
  recipeId: unknown;
  plannedQuantity: unknown;
  notes: unknown;
  idempotencyKey: unknown;
};

export type ProductionOrderCreationRequest =
  Readonly<{
    recipeId: string;
    plannedQuantity: number;
    notes: string | null;
    idempotencyKey: string;
  }>;

export type ProductionOrderTransition =
  | 'release'
  | 'start'
  | 'cancel';

export type ProductionOrderTransitionInput = {
  productionOrderId: unknown;
  transition: unknown;
  reason: unknown;
  idempotencyKey: unknown;
};

export type ProductionOrderTransitionRequest =
  Readonly<{
    productionOrderId: string;
    transition: ProductionOrderTransition;
    reason: string | null;
    idempotencyKey: string;
  }>;

export type ProductionOrderMassLotReservation = Readonly<{
  productLotId: string;
  quantity: number;
}>;

export type ProductionOrderMassStartRequest = Readonly<{
  productionOrderId: string;
  lotReservations: readonly ProductionOrderMassLotReservation[];
  idempotencyKey: string;
}>;

export type ProductionOrderProductWithdrawal = Readonly<{
  productId: string;
  quantity: number;
}>;

export type ProductionOrderMeasuredStartRequest = Readonly<{
  productionOrderId: string;
  productWithdrawals: readonly ProductionOrderProductWithdrawal[];
  idempotencyKey: string;
}>;

export type ProductionOrderPhysicalWithdrawalRequest = Readonly<{
  productionOrderId: string;
  reservationIds: readonly string[];
  idempotencyKey: string;
}>;

export function buildProductionOrderPhysicalWithdrawalRequest(input: {
  productionOrderId: unknown;
  reservationIds: unknown;
  idempotencyKey: unknown;
}): ProductionOrderPhysicalWithdrawalRequest {
  const productionOrderId = requiredUuid(input.productionOrderId, 'La orden no es válida.');
  const idempotencyKey = requiredUuid(input.idempotencyKey, 'La clave de idempotencia no es válida.');
  if (!Array.isArray(input.reservationIds) || input.reservationIds.length === 0) {
    throw new Error('Confirma los lotes reservados que retiraste físicamente.');
  }
  const reservationIds = input.reservationIds.map((value) =>
    requiredUuid(value, 'Un lote reservado no es válido.'),
  );
  if (new Set(reservationIds).size !== reservationIds.length) {
    throw new Error('Confirma cada lote reservado una sola vez.');
  }
  return Object.freeze({
    productionOrderId,
    reservationIds: Object.freeze(reservationIds),
    idempotencyKey,
  });
}

export function buildProductionOrderMeasuredStartRequest(input: {
  productionOrderId: unknown;
  productWithdrawals: unknown;
  idempotencyKey: unknown;
}): ProductionOrderMeasuredStartRequest {
  const productionOrderId = requiredUuid(
    input.productionOrderId,
    'La orden de producción no es válida.',
  );
  const idempotencyKey = requiredUuid(
    input.idempotencyKey,
    'La clave de idempotencia no es válida.',
  );
  if (!Array.isArray(input.productWithdrawals) || input.productWithdrawals.length === 0) {
    throw new Error('Registra el peso retirado de cada producto intermedio.');
  }

  const seenProductIds = new Set<string>();
  const productWithdrawals = input.productWithdrawals.map((candidate) => {
    if (candidate === null || typeof candidate !== 'object') {
      throw new Error('El retiro de producto intermedio no es válido.');
    }
    const withdrawal = candidate as Record<string, unknown>;
    const productId = requiredUuid(
      withdrawal.productId,
      'El producto intermedio seleccionado no es válido.',
    );
    const quantity = withdrawal.quantity;
    if (
      typeof quantity !== 'number' ||
      !Number.isFinite(quantity) ||
      quantity <= 0 ||
      Math.round(quantity * 10_000) / 10_000 !== quantity
    ) {
      throw new Error('El retiro debe ser positivo y tener como máximo cuatro decimales.');
    }
    if (seenProductIds.has(productId)) {
      throw new Error('Registra una sola cantidad retirada por producto intermedio.');
    }
    seenProductIds.add(productId);
    return Object.freeze({ productId, quantity });
  });

  return Object.freeze({
    productionOrderId,
    productWithdrawals: Object.freeze(productWithdrawals),
    idempotencyKey,
  });
}

export function buildProductionOrderMassStartRequest(input: {
  productionOrderId: unknown;
  lotReservations: unknown;
  idempotencyKey: unknown;
}): ProductionOrderMassStartRequest {
  const productionOrderId = requiredUuid(
    input.productionOrderId,
    'La orden de producción no es válida.',
  );
  const idempotencyKey = requiredUuid(
    input.idempotencyKey,
    'La clave de idempotencia no es válida.',
  );

  if (!Array.isArray(input.lotReservations)) {
    throw new Error('La asignaciÃ³n de lotes debe ser una lista.');
  }

  const seenLotIds = new Set<string>();
  const lotReservations = input.lotReservations.map((candidate) => {
    if (candidate === null || typeof candidate !== 'object') {
      throw new Error('La selección de lotes de masa no es válida.');
    }

    const lot = candidate as Record<string, unknown>;
    const productLotId = requiredUuid(
      lot.productLotId,
      'El lote de masa seleccionado no es válido.',
    );
    const quantity = lot.quantity;

    if (
      typeof quantity !== 'number' ||
      !Number.isFinite(quantity) ||
      quantity <= 0 ||
      Math.round(quantity * 10_000) / 10_000 !== quantity
    ) {
      throw new Error(
        'La cantidad retirada debe ser positiva y tener como máximo cuatro decimales en kg.',
      );
    }
    if (seenLotIds.has(productLotId)) {
      throw new Error('No repitas el mismo lote de masa.');
    }

    seenLotIds.add(productLotId);
    return Object.freeze({ productLotId, quantity });
  });

  return Object.freeze({
    productionOrderId,
    lotReservations: Object.freeze(lotReservations),
    idempotencyKey,
  });
}

function requiredUuid(
  value: unknown,
  message: string,
): string {
  if (typeof value !== 'string') {
    throw new Error(message);
  }

  const normalized = value
    .trim()
    .toLowerCase();

  if (!UUID_PATTERN.test(normalized)) {
    throw new Error(message);
  }

  return normalized;
}

function positiveQuantity(
  value: unknown,
): number {
  if (
    typeof value !== 'number' ||
    !Number.isFinite(value) ||
    value <= 0
    || Math.round(value * 10_000) / 10_000 !== value
  ) {
    throw new Error(
      'La cantidad planeada debe ser positiva y tener como máximo cuatro decimales.',
    );
  }

  return value;
}

function normalizeNotes(
  value: unknown,
): string | null {
  if (
    value === null ||
    value === undefined
  ) {
    return null;
  }

  if (typeof value !== 'string') {
    throw new Error(
      'Las notas no son válidas.',
    );
  }

  const normalized = value.trim();

  if (normalized.length > 500) {
    throw new Error(
      'Las notas no pueden exceder 500 caracteres.',
    );
  }

  return normalized || null;
}

function normalizeTransition(
  value: unknown,
): ProductionOrderTransition {
  if (typeof value !== 'string') {
    throw new Error(
      'La transición debe ser liberar, iniciar o cancelar.',
    );
  }

  const normalized = value
    .trim()
    .toLowerCase();

  if (
    normalized !== 'release' &&
    normalized !== 'start' &&
    normalized !== 'cancel'
  ) {
    throw new Error(
      'La transición debe ser liberar, iniciar o cancelar.',
    );
  }

  return normalized;
}

function normalizeReason(
  value: unknown,
  transition: ProductionOrderTransition,
): string | null {
  if (
    value === null ||
    value === undefined
  ) {
    if (transition === 'cancel') {
      throw new Error(
        'El motivo de cancelación es obligatorio.',
      );
    }

    return null;
  }

  if (typeof value !== 'string') {
    throw new Error(
      'El motivo de la transición no es válido.',
    );
  }

  const normalized = value.trim();

  if (
    normalized.length === 0 &&
    transition === 'cancel'
  ) {
    throw new Error(
      'El motivo de cancelación es obligatorio.',
    );
  }

  if (normalized.length > 500) {
    throw new Error(
      'El motivo de la transición no puede exceder 500 caracteres.',
    );
  }

  return normalized || null;
}

export function buildProductionOrderCreationRequest(
  input: ProductionOrderCreationInput,
): ProductionOrderCreationRequest {
  const recipeId = requiredUuid(
    input.recipeId,
    'La receta no es válida.',
  );

  const plannedQuantity = positiveQuantity(
    input.plannedQuantity,
  );

  const notes = normalizeNotes(
    input.notes,
  );

  const idempotencyKey = requiredUuid(
    input.idempotencyKey,
    'La clave de idempotencia no es válida.',
  );

  return Object.freeze({
    recipeId,
    plannedQuantity,
    notes,
    idempotencyKey,
  });
}

export function buildProductionOrderTransitionRequest(
  input: ProductionOrderTransitionInput,
): ProductionOrderTransitionRequest {
  const productionOrderId = requiredUuid(
    input.productionOrderId,
    'La orden de producción no es válida.',
  );

  const transition = normalizeTransition(
    input.transition,
  );

  const reason = normalizeReason(
    input.reason,
    transition,
  );

  const idempotencyKey = requiredUuid(
    input.idempotencyKey,
    'La clave de idempotencia no es válida.',
  );

  return Object.freeze({
    productionOrderId,
    transition,
    reason,
    idempotencyKey,
  });
}
