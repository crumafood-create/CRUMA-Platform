'use client';

import { useState } from 'react';

import {
  getCheeseGratingExpirationDate,
  type CheeseGratingSourceType,
} from '@/modules/production/application/cheese-grating-expiration';

interface CheeseGratingSource {
  id: string;
  sourceType: CheeseGratingSourceType;
  lotNumber: string;
  quantity: number;
  expirationDate: string | null;
  unitCost: number;
}

interface CheeseGratingSourceFieldsProps {
  sources: CheeseGratingSource[];
  preparationDate: string;
}

export function CheeseGratingSourceFields({
  sources,
  preparationDate,
}: CheeseGratingSourceFieldsProps) {
  const [selection, setSelection] = useState('');
  const selectedSource = sources.find((source) => `${source.sourceType}:${source.id}` === selection);
  const expirationDate = selectedSource
    ? getCheeseGratingExpirationDate(selectedSource.sourceType, selectedSource.expirationDate, preparationDate)
    : null;

  return (
    <>
      <label className="block space-y-1 text-sm font-medium md:col-span-2">
        Lote de origen · kg
        <select
          name="source_lot_selection"
          required
          value={selection}
          onChange={(event) => setSelection(event.target.value)}
          className="w-full rounded border p-3"
        >
          <option value="">Seleccionar recorte o cheddar refrigerado</option>
          {sources.map((source) => (
            <option key={`${source.sourceType}:${source.id}`} value={`${source.sourceType}:${source.id}`}>
              {source.sourceType === 'trim' ? 'Recorte de queso' : 'Queso cheddar'} · {source.lotNumber}
              {' · '}{source.quantity.toFixed(4)} kg · caduca {source.expirationDate ?? 'sin fecha'}
              {' · $'}{source.unitCost.toFixed(4)}/kg
            </option>
          ))}
        </select>
      </label>
      <label className="block space-y-1 text-sm font-medium">
        Caducidad interna (calculada automáticamente)
        <input
          type="date"
          value={expirationDate ?? ''}
          readOnly
          aria-readonly="true"
          className="w-full rounded border bg-gray-50 p-3"
        />
        <span className="block text-xs font-normal text-brand-gray-75">
          El recorte conserva su fecha; el cheddar rallado vence a los siete días o al caducar el cheddar,
          lo que ocurra primero. El servidor valida la fecha al registrar.
        </span>
      </label>
    </>
  );
}
