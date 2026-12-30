import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';

import { ProductLotStorageObservationForm } from './product-lot-storage-observation-form';

describe('ProductLotStorageObservationForm', () => {
  it('keeps food and refrigerator readings separate and allows explicit unknown states', () => {
    const { container } = render(
      <ProductLotStorageObservationForm
        action={async () => undefined}
        lots={[]}
        locations={[]}
      />,
    );

    expect(screen.getByRole('group', { name: 'Temperatura del alimento' })).toBeInTheDocument();
    expect(screen.getByRole('group', { name: 'Lectura del refrigerador' })).toBeInTheDocument();
    expect(container.querySelector('select[name="reference_status"]')).toHaveValue('unknown');
    expect(container.querySelector('select[name="observed_at_status"]')).toHaveValue('unknown');
    expect(container.querySelector('select[name="product_temperature_status"]')).toHaveValue('unknown');
    expect(container.querySelector('select[name="refrigerator_temperature_status"]')).toHaveValue('unknown');
    expect(screen.getByText(/no libera el lote/i)).toBeInTheDocument();
  });
});
