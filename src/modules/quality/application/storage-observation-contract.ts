export const STORAGE_OBSERVATION_KNOWLEDGE_STATES = [
  'observed',
  'unknown',
  'not_observed',
] as const;

export const STORAGE_MEASUREMENT_STATES = [
  'measured',
  'not_measured',
  'unknown',
] as const;

export type StorageObservationKnowledgeState =
  (typeof STORAGE_OBSERVATION_KNOWLEDGE_STATES)[number];
export type StorageMeasurementState =
  (typeof STORAGE_MEASUREMENT_STATES)[number];
export type ObservedStorageCondition = 'dry' | 'refrigerated' | 'frozen';

export type StorageTemperatureObservation = {
  status: StorageMeasurementState;
  celsius: number | null;
  measured: string | null;
  instrument: string | null;
};

export type ProductLotStorageObservationRequest = {
  productLotId: string;
  referenceStatus: StorageObservationKnowledgeState;
  reference: string | null;
  observedAtStatus: StorageObservationKnowledgeState;
  observedAtLocal: string | null;
  lotNumberStatus: StorageObservationKnowledgeState;
  observedLotNumber: string | null;
  expirationStatus: StorageObservationKnowledgeState;
  observedExpirationDate: string | null;
  locationStatus: StorageObservationKnowledgeState;
  observedLocationId: string | null;
  conditionStatus: StorageObservationKnowledgeState;
  observedCondition: ObservedStorageCondition | null;
  packageIntegrity: 'intact' | 'damaged' | 'not_inspected' | 'unknown';
  productTemperature: StorageTemperatureObservation;
  refrigeratorTemperature: StorageTemperatureObservation;
  notes: string | null;
};

function value(formData: FormData, key: string): string {
  return formData.get(key)?.toString().trim() ?? '';
}

function optional(input: string): string | null {
  return input || null;
}

function knowledgeState(
  formData: FormData,
  field: string,
): StorageObservationKnowledgeState {
  const state = value(formData, field);
  if (
    !STORAGE_OBSERVATION_KNOWLEDGE_STATES.includes(
      state as StorageObservationKnowledgeState,
    )
  ) {
    throw new Error('Indica si el dato fue observado, es desconocido o no se observó.');
  }
  return state as StorageObservationKnowledgeState;
}

function observedValue(
  formData: FormData,
  stateField: string,
  valueField: string,
  message: string,
): { state: StorageObservationKnowledgeState; value: string | null } {
  const state = knowledgeState(formData, stateField);
  const rawValue = value(formData, valueField);
  if (state === 'observed' && !rawValue) throw new Error(message);
  if (state !== 'observed' && rawValue) {
    throw new Error('Un dato desconocido o no observado no puede incluir un valor.');
  }
  return { state, value: optional(rawValue) };
}

function temperatureObservation(
  formData: FormData,
  prefix: 'product_temperature' | 'refrigerator_temperature',
): StorageTemperatureObservation {
  const status = value(formData, `${prefix}_status`);
  if (!STORAGE_MEASUREMENT_STATES.includes(status as StorageMeasurementState)) {
    throw new Error('Indica si la temperatura se midió, no se midió o es desconocida.');
  }
  const state = status as StorageMeasurementState;
  const reading = value(formData, `${prefix}_c`);
  const measured = value(formData, `${prefix}_measured`);
  const instrument = value(formData, `${prefix}_instrument`);

  if (state !== 'measured') {
    if (reading || measured || instrument) {
      throw new Error('Una temperatura desconocida o no medida no puede incluir una lectura.');
    }
    return { status: state, celsius: null, measured: null, instrument: null };
  }

  const celsius = Number(reading);
  if (
    !reading || !Number.isFinite(celsius) ||
    !measured || !instrument
  ) {
    throw new Error('Para registrar una temperatura medida, indica qué se midió y el instrumento.');
  }
  return { status: state, celsius, measured, instrument };
}

export function buildProductLotStorageObservationRequest(
  formData: FormData,
): ProductLotStorageObservationRequest {
  const productLotId = value(formData, 'product_lot_id');
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(productLotId)) {
    throw new Error('Selecciona un lote válido.');
  }

  const reference = observedValue(
    formData, 'reference_status', 'reference',
    'Indica la referencia observada o marca que es desconocida.',
  );
  const observedAt = observedValue(
    formData, 'observed_at_status', 'observed_at_local',
    'Indica la fecha y hora observadas o marca que no se observaron.',
  );
  if (observedAt.value && !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(observedAt.value)) {
    throw new Error('La fecha y hora observadas no son válidas.');
  }
  const lotNumber = observedValue(
    formData, 'lot_number_status', 'observed_lot_number',
    'Indica el lote leído o marca que es desconocido.',
  );
  const expiration = observedValue(
    formData, 'expiration_status', 'observed_expiration_date',
    'Indica la caducidad leída o marca que es desconocida.',
  );
  if (expiration.value && !/^\d{4}-\d{2}-\d{2}$/.test(expiration.value)) {
    throw new Error('La caducidad observada no es válida.');
  }
  const location = observedValue(
    formData, 'location_status', 'observed_location_id',
    'Indica la ubicación observada o marca que es desconocida.',
  );
  if (
    location.value &&
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(location.value)
  ) {
    throw new Error('La ubicación observada no es válida.');
  }
  const condition = observedValue(
    formData, 'condition_status', 'observed_condition',
    'Indica la condición observada o marca que es desconocida.',
  );
  if (
    condition.value &&
    !['dry', 'refrigerated', 'frozen'].includes(condition.value)
  ) {
    throw new Error('La condición observada no es válida.');
  }

  const packageIntegrity = value(formData, 'package_integrity');
  if (!['intact', 'damaged', 'not_inspected', 'unknown'].includes(packageIntegrity)) {
    throw new Error('Indica el estado observado del empaque o recipiente.');
  }

  return {
    productLotId,
    referenceStatus: reference.state,
    reference: reference.value,
    observedAtStatus: observedAt.state,
    observedAtLocal: observedAt.value,
    lotNumberStatus: lotNumber.state,
    observedLotNumber: lotNumber.value,
    expirationStatus: expiration.state,
    observedExpirationDate: expiration.value,
    locationStatus: location.state,
    observedLocationId: location.value,
    conditionStatus: condition.state,
    observedCondition: condition.value as ObservedStorageCondition | null,
    packageIntegrity: packageIntegrity as ProductLotStorageObservationRequest['packageIntegrity'],
    productTemperature: temperatureObservation(formData, 'product_temperature'),
    refrigeratorTemperature: temperatureObservation(formData, 'refrigerator_temperature'),
    notes: optional(value(formData, 'notes')),
  };
}
