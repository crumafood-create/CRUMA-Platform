export type CheeseStickPresentation = 'party' | 'traditional';

export interface CheeseCutRequest {
  sourceLotId: string;
  presentation: CheeseStickPresentation;
  stickMaterialId: string;
  trimMaterialId: string;
  sourceQuantityKg: number;
  pieceCount: number;
  stickWeightKg: number;
  trimWeightKg: number;
  wasteWeightKg: number;
  expirationDate: string;
  idempotencyKey: string;
  reason: string;
}

export interface CheeseGratingRequest {
  sourceType: 'trim' | 'raw_cheddar';
  sourceLotId: string;
  gratedMaterialId: string;
  sourceQuantityKg: number;
  gratedWeightKg: number;
  wasteWeightKg: number;
  idempotencyKey: string;
  reason: string;
}

export interface HamGratingRequest {
  sourceLotId: string;
  gratedMaterialId: string;
  sourceQuantityKg: number;
  gratedWeightKg: number;
  wasteWeightKg: number;
  expirationDate: string;
  idempotencyKey: string;
  reason: string;
}

const KG_UNITS_PER_KG = 10_000;

function text(form: FormData, field: string): string {
  const value = form.get(field)?.toString().trim() ?? '';
  if (!value) throw new Error(`El campo ${field} es obligatorio.`);
  return value;
}

function decimalUnits(form: FormData, field: string, allowZero = false): number {
  const raw = form.get(field)?.toString().trim() ?? '';
  const match = /^(\d+)(?:\.(\d{1,4}))?$/.exec(raw);
  if (!match) {
    throw new Error(`El campo ${field} admite hasta cuatro decimales.`);
  }
  const units = Number(match[1]) * KG_UNITS_PER_KG
    + Number((match[2] ?? '').padEnd(4, '0'));
  if (!Number.isSafeInteger(units) || units < 0 || (!allowZero && units === 0)) {
    throw new Error(`El campo ${field} debe ser ${allowZero ? 'no negativo' : 'mayor que cero'}.`);
  }
  return units;
}

function decimal(form: FormData, field: string, allowZero = false): number {
  return decimalUnits(form, field, allowZero) / KG_UNITS_PER_KG;
}

function uuid(form: FormData, field: string): string {
  return uuidValue(text(form, field), field);
}

function uuidValue(value: string, field: string): string {
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
    throw new Error(`El campo ${field} no es válido.`);
  }
  return value;
}

function expirationDate(form: FormData, field: string): string {
  const value = text(form, field);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)
    || Number.isNaN(Date.parse(`${value}T00:00:00.000Z`))
    || new Date(`${value}T00:00:00.000Z`).toISOString().slice(0, 10) !== value) {
    throw new Error('Captura una fecha de caducidad válida.');
  }
  return value;
}

export function buildCheeseCutRequest(form: FormData): CheeseCutRequest {
  const presentation = text(form, 'presentation');
  if (presentation !== 'party' && presentation !== 'traditional') {
    throw new Error('Selecciona Party o tradicional.');
  }
  const request: CheeseCutRequest = {
    sourceLotId: uuid(form, 'source_lot_id'),
    presentation,
    stickMaterialId: uuid(form, 'stick_material_id'),
    trimMaterialId: uuid(form, 'trim_material_id'),
    sourceQuantityKg: decimal(form, 'source_quantity_kg'),
    pieceCount: Number(text(form, 'piece_count')),
    stickWeightKg: decimal(form, 'stick_weight_kg'),
    trimWeightKg: decimal(form, 'trim_weight_kg', true),
    wasteWeightKg: decimal(form, 'waste_weight_kg', true),
    expirationDate: expirationDate(form, 'expiration_date'),
    idempotencyKey: uuid(form, 'idempotency_key'),
    reason: text(form, 'reason'),
  };
  if (!Number.isSafeInteger(request.pieceCount) || request.pieceCount <= 0) {
    throw new Error('El conteo de palitos debe ser un entero mayor que cero.');
  }
  if (request.stickMaterialId === request.trimMaterialId) {
    throw new Error('Los palitos y el recorte deben usar existencias distintas.');
  }
  if (decimalUnits(form, 'stick_weight_kg')
    + decimalUnits(form, 'trim_weight_kg', true)
    + decimalUnits(form, 'waste_weight_kg', true)
    > decimalUnits(form, 'source_quantity_kg')) {
    throw new Error('Las salidas y la merma exceden el peso de queso retirado.');
  }
  return request;
}

export function buildCheeseGratingRequest(form: FormData): CheeseGratingRequest {
  const sourceSelection = text(form, 'source_lot_selection');
  const [sourceType, sourceLotValue, ...extraParts] = sourceSelection.split(':');
  if ((sourceType !== 'trim' && sourceType !== 'raw_cheddar') || !sourceLotValue || extraParts.length > 0) {
    throw new Error('Selecciona un origen válido para el rallado de queso.');
  }
  const request: CheeseGratingRequest = {
    sourceType,
    sourceLotId: uuidValue(sourceLotValue, 'source_lot_id'),
    gratedMaterialId: uuid(form, 'grated_material_id'),
    sourceQuantityKg: decimal(form, 'source_quantity_kg'),
    gratedWeightKg: decimal(form, 'grated_weight_kg'),
    wasteWeightKg: decimal(form, 'waste_weight_kg', true),
    idempotencyKey: uuid(form, 'idempotency_key'),
    reason: text(form, 'reason'),
  };
  if (decimalUnits(form, 'grated_weight_kg')
    + decimalUnits(form, 'waste_weight_kg', true)
    > decimalUnits(form, 'source_quantity_kg')) {
    throw new Error('El queso rallado y la merma exceden el peso de entrada.');
  }
  return request;
}

export function buildHamGratingRequest(form: FormData): HamGratingRequest {
  const request: HamGratingRequest = {
    sourceLotId: uuid(form, 'ham_source_lot_id'),
    gratedMaterialId: uuid(form, 'ham_grated_material_id'),
    sourceQuantityKg: decimal(form, 'ham_source_quantity_kg'),
    gratedWeightKg: decimal(form, 'ham_grated_weight_kg'),
    wasteWeightKg: decimal(form, 'ham_waste_weight_kg', true),
    expirationDate: expirationDate(form, 'ham_expiration_date'),
    idempotencyKey: uuid(form, 'ham_idempotency_key'),
    reason: text(form, 'ham_reason'),
  };
  if (decimalUnits(form, 'ham_grated_weight_kg')
    + decimalUnits(form, 'ham_waste_weight_kg', true)
    > decimalUnits(form, 'ham_source_quantity_kg')) {
    throw new Error('El jamón rallado y la merma exceden el peso de entrada.');
  }
  return request;
}
