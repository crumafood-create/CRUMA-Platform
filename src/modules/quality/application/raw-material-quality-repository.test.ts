import { describe, expect, it } from 'vitest';

import type {
  TypedSupabaseClient,
} from '@/infrastructure/integrations/supabase/database.types';

import {
  decideRawMaterialQualityRelease,
  recordPreparedIngredientQualityInspection,
  releasePreparedIngredientQualityLot,
  retainPreparedIngredientForStorageCorrection,
  recordRawMaterialQualityInspection,
  recordProductLotStorageObservation,
} from './quality-control-repository';

describe('repositorio de calidad de materia prima', () => {
  it('inspecciona y libera una preparación con condición de almacén y caducidad interna', async () => {
    const calls: unknown[] = [];
    const client = {
      rpc: async (...args: unknown[]) => {
        calls.push(args);
        return { data: 'inspection-or-decision-1', error: null };
      },
    } as unknown as TypedSupabaseClient;
    const request = {
      rawMaterialLotId: 'prepared-lot-1',
      sampledQuantity: 0.05,
      notes: 'Inspección de lote preparado',
      criteria: [{ criterion: 'Apariencia', expectedValue: 'Apto', actualValue: 'Apto', passed: true }],
      defects: [],
    };

    await expect(recordPreparedIngredientQualityInspection(client, request)).resolves.toBe('inspection-or-decision-1');
    await expect(releasePreparedIngredientQualityLot(client, {
      inspectionId: 'inspection-1',
      storageCondition: 'refrigerated',
      locationId: 'location-1',
      expirationDate: '2026-11-30',
      reason: 'Vida interna definida por Calidad',
    })).resolves.toBe('inspection-or-decision-1');

    expect(calls).toEqual([
      ['record_prepared_ingredient_quality_inspection', {
        p_lot_id: 'prepared-lot-1',
        p_sampled_quantity: 0.05,
        p_notes: 'Inspección de lote preparado',
        p_criteria: [{ criterion: 'Apariencia', expected_value: 'Apto', actual_value: 'Apto', passed: true }],
        p_defects: [],
      }],
      ['release_prepared_ingredient_quality_lot', {
        p_inspection_id: 'inspection-1',
        p_storage_condition: 'refrigerated',
        p_inventory_location_id: 'location-1',
        p_expiration_date: '2026-11-30',
        p_reason: 'Vida interna definida por Calidad',
      }],
    ]);
  });

  it('registra la inspección mediante una RPC', async () => {
    const calls: unknown[] = [];

    const client = {
      rpc: async (...args: unknown[]) => {
        calls.push(args);

        return {
          data: 'inspection-1',
          error: null,
        };
      },
    } as unknown as TypedSupabaseClient;

    await expect(
      recordRawMaterialQualityInspection(
        client,
        {
          rawMaterialLotId: 'lot-1',
          sampledQuantity: 0.125,
          notes: 'Muestra de recepción',
          criteria: [
            {
              criterion: 'Apariencia',
              expectedValue: 'Uniforme',
              actualValue: 'Uniforme',
              passed: true,
            },
          ],
          defects: [
            {
              defectType: 'Partícula extraña',
              severity: 'minor',
              quantity: 0.025,
              description: null,
            },
          ],
        },
      ),
    ).resolves.toBe('inspection-1');

    expect(calls).toEqual([
      [
        'record_raw_material_quality_inspection',
        {
          p_criteria: [
            {
              criterion: 'Apariencia',
              expected_value: 'Uniforme',
              actual_value: 'Uniforme',
              passed: true,
            },
          ],
          p_defects: [
            {
              defect_type: 'Partícula extraña',
              severity: 'minor',
              quantity: 0.025,
              description: null,
            },
          ],
          p_lot_id: 'lot-1',
          p_notes: 'Muestra de recepción',
          p_sampled_quantity: 0.125,
        },
      ],
    ]);
  });

  it('registra la disposición del lote y propaga errores', async () => {
    const calls: unknown[] = [];

    const client = {
      rpc: async (...args: unknown[]) => {
        calls.push(args);

        return {
          data: 'decision-1',
          error: null,
        };
      },
    } as unknown as TypedSupabaseClient;

    await expect(
      decideRawMaterialQualityRelease(
        client,
        'inspection-1',
        'release',
        'Cumple especificación',
      ),
    ).resolves.toBe('decision-1');

    expect(calls).toEqual([
      [
        'decide_raw_material_quality_release',
        {
          p_decision: 'release',
          p_inspection_id: 'inspection-1',
          p_reason: 'Cumple especificación',
        },
      ],
    ]);

    const failing = {
      rpc: async () => ({
        data: null,
        error: {
          message:
            'Raw material inspection cannot be released.',
        },
      }),
    } as unknown as TypedSupabaseClient;

    await expect(
      decideRawMaterialQualityRelease(
        failing,
        'inspection-1',
        'release',
        null,
      ),
    ).rejects.toThrow(
      'Raw material inspection cannot be released.',
    );
  });

  it('retains a prepared lot for an administrator-approved storage correction', async () => {
    const calls: unknown[] = [];
    const client = {
      rpc: async (...args: unknown[]) => {
        calls.push(args);
        return { data: 'correction-movement-1', error: null };
      },
    } as unknown as TypedSupabaseClient;

    await expect(retainPreparedIngredientForStorageCorrection(client, {
      inspectionId: 'inspection-1',
      reason: 'Legacy prepared lot was stored dry',
    })).resolves.toBe('correction-movement-1');
    expect(calls).toEqual([[
      'retain_prepared_ingredient_for_storage_correction',
      {
        p_inspection_id: 'inspection-1',
        p_reason: 'Legacy prepared lot was stored dry',
      },
    ]]);
  });
});

describe('observación de almacenamiento de lote preparado', () => {
  it('persiste estados desconocidos y lecturas medidas por separado', async () => {
    const calls: unknown[] = [];
    const client = {
      rpc: async (...args: unknown[]) => {
        calls.push(args);
        return { data: 'storage-observation-1', error: null };
      },
    } as unknown as TypedSupabaseClient;
    const request = {
      productLotId: 'product-lot-1',
      referenceStatus: 'unknown',
      reference: null,
      observedAtStatus: 'not_observed',
      observedAtLocal: null,
      lotNumberStatus: 'observed',
      observedLotNumber: 'HAM-GRATED-TEST-01',
      expirationStatus: 'unknown',
      observedExpirationDate: null,
      locationStatus: 'observed',
      observedLocationId: 'location-1',
      conditionStatus: 'observed',
      observedCondition: 'refrigerated',
      packageIntegrity: 'intact',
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
      notes: null,
    } as const;

    await expect(
      recordProductLotStorageObservation(client, request),
    ).resolves.toBe('storage-observation-1');
    expect(calls).toEqual([[
      'record_product_lot_storage_observation', {
        p_product_lot_id: 'product-lot-1',
        p_reference_status: 'unknown',
        p_reference: null,
        p_observed_at_status: 'not_observed',
        p_observed_at_local: null,
        p_lot_number_status: 'observed',
        p_observed_lot_number: 'HAM-GRATED-TEST-01',
        p_expiration_status: 'unknown',
        p_observed_expiration_date: null,
        p_location_status: 'observed',
        p_observed_location_id: 'location-1',
        p_condition_status: 'observed',
        p_observed_condition: 'refrigerated',
        p_package_integrity: 'intact',
        p_product_temperature_status: 'not_measured',
        p_product_temperature_c: null,
        p_product_temperature_measured: null,
        p_product_temperature_instrument: null,
        p_refrigerator_temperature_status: 'measured',
        p_refrigerator_temperature_c: 3.5,
        p_refrigerator_temperature_measured: 'aire del refrigerador',
        p_refrigerator_temperature_instrument: 'TERM-01',
        p_notes: null,
      },
    ]]);
  });
});
