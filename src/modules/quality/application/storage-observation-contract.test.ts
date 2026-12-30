import { describe, expect, it } from 'vitest';

import {
  buildProductLotStorageObservationRequest,
} from './storage-observation-contract';

function observationForm(values: Record<string, string> = {}) {
  const form = new FormData();
  form.set('product_lot_id', '00000000-0000-4000-8000-000000000001');
  form.set('reference_status', 'unknown');
  form.set('observed_at_status', 'not_observed');
  form.set('lot_number_status', 'observed');
  form.set('observed_lot_number', 'HAM-GRATED-TEST-01');
  form.set('expiration_status', 'unknown');
  form.set('location_status', 'observed');
  form.set('observed_location_id', '00000000-0000-4000-8000-000000000002');
  form.set('condition_status', 'observed');
  form.set('observed_condition', 'refrigerated');
  form.set('package_integrity', 'intact');
  form.set('product_temperature_status', 'not_measured');
  form.set('refrigerator_temperature_status', 'measured');
  form.set('refrigerator_temperature_c', '3.5');
  form.set('refrigerator_temperature_measured', 'aire del refrigerador');
  form.set('refrigerator_temperature_instrument', 'TERM-01');
  for (const [key, value] of Object.entries(values)) form.set(key, value);
  return form;
}

describe('buildProductLotStorageObservationRequest', () => {
  it('preserves unknown and not-measured evidence without filling values', () => {
    expect(buildProductLotStorageObservationRequest(observationForm())).toMatchObject({
      productLotId: '00000000-0000-4000-8000-000000000001',
      referenceStatus: 'unknown',
      reference: null,
      observedAtStatus: 'not_observed',
      observedAtLocal: null,
      expirationStatus: 'unknown',
      observedExpirationDate: null,
      productTemperature: {
        status: 'not_measured',
        celsius: null,
        measured: null,
        instrument: null,
      },
      refrigeratorTemperature: {
        status: 'measured',
        celsius: 3.5,
        measured: 'aire del refrigerador',
        instrument: 'TERM-01',
      },
    });
  });

  it('requires the reading target and instrument when a temperature was measured', () => {
    expect(() => buildProductLotStorageObservationRequest(observationForm({
      product_temperature_status: 'measured',
      product_temperature_c: '3.2',
    }))).toThrow('Para registrar una temperatura medida, indica qué se midió y el instrumento.');
  });

  it('rejects invented readings attached to an unknown or unmeasured status', () => {
    expect(() => buildProductLotStorageObservationRequest(observationForm({
      product_temperature_status: 'unknown',
      product_temperature_c: '2.0',
    }))).toThrow('Una temperatura desconocida o no medida no puede incluir una lectura.');
  });

  it('does not accept a condition value marked unknown', () => {
    expect(() => buildProductLotStorageObservationRequest(observationForm({
      condition_status: 'unknown',
      observed_condition: 'refrigerated',
    }))).toThrow('Un dato desconocido o no observado no puede incluir un valor.');
  });

  it('requires an explicit package-integrity state', () => {
    expect(() => buildProductLotStorageObservationRequest(observationForm({
      package_integrity: '',
    }))).toThrow('Indica el estado observado del empaque o recipiente.');
  });
});
