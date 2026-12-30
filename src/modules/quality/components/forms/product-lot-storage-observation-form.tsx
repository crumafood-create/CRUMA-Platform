export type ProductLotStorageObservationLotOption = {
  id: string;
  productName: string;
  lotNumber: string;
  quantity: number;
  unit: string;
  expirationDate: string | null;
  locationName: string | null;
};

export type ProductLotStorageObservationLocationOption = {
  id: string;
  name: string;
};

type Props = {
  action: (formData: FormData) => Promise<void>;
  lots: ProductLotStorageObservationLotOption[];
  locations: ProductLotStorageObservationLocationOption[];
  initialLotId?: string | undefined;
};

const knowledgeOptions = (
  <>
    <option value="observed">Observado</option>
    <option value="unknown">Desconocido</option>
    <option value="not_observed">No observado</option>
  </>
);

const measurementOptions = (
  <>
    <option value="unknown">Desconocida</option>
    <option value="not_measured">No medida</option>
    <option value="measured">Medida</option>
  </>
);

export function ProductLotStorageObservationForm({
  action,
  lots,
  locations,
  initialLotId,
}: Props) {
  return (
    <form
      action={action}
      className="space-y-5 rounded-xl border p-5"
    >
      <label className="grid gap-1 text-sm font-medium">
        Producto y lote
        <select
          name="product_lot_id"
          required
          defaultValue={initialLotId ?? ''}
          className="rounded border p-2"
        >
          <option value="">Selecciona un lote</option>
          {lots.map((lot) => (
            <option key={lot.id} value={lot.id}>
              {lot.productName} · {lot.lotNumber} · {lot.quantity} {lot.unit}
              {' · caduca '}{lot.expirationDate ?? 'sin fecha'}
              {' · ubicación registrada '}{lot.locationName ?? 'sin ubicación'}
            </option>
          ))}
        </select>
      </label>

      <p className="rounded border border-amber-300 bg-amber-50 p-3 text-sm">
        La revisión documenta lo observado ahora. Las fichas de Jamón rallado y Queso cheddar rallado siguen en borrador; 0–4 °C es una propuesta pendiente de contrastar con las etiquetas. Guardar esta observación no libera el lote.
      </p>

      <div className="grid gap-4 md:grid-cols-2">
        <ObservationField label="Referencia observada" statusName="reference_status" valueName="reference" valueLabel="Referencia" />
        <ObservationField label="Fecha y hora de la revisión" statusName="observed_at_status" valueName="observed_at_local" valueLabel="Fecha y hora local" type="datetime-local" />
        <ObservationField label="Lote leído en etiqueta" statusName="lot_number_status" valueName="observed_lot_number" valueLabel="Número de lote" />
        <ObservationField label="Caducidad leída en etiqueta" statusName="expiration_status" valueName="observed_expiration_date" valueLabel="Caducidad" type="date" />
        <div className="grid gap-1 text-sm">
          <label htmlFor="storage-observed-location-state" className="font-medium">Ubicación física observada</label>
          <select id="storage-observed-location-state" name="location_status" defaultValue="unknown" className="rounded border p-2">
            {knowledgeOptions}
          </select>
          <select name="observed_location_id" aria-label="Ubicación física" defaultValue="" className="rounded border p-2">
            <option value="">Selecciona una ubicación si fue observada</option>
            {locations.map((location) => <option key={location.id} value={location.id}>{location.name}</option>)}
          </select>
        </div>
        <div className="grid gap-1 text-sm">
          <label htmlFor="storage-observed-condition-state" className="font-medium">Conservación observada</label>
          <select id="storage-observed-condition-state" name="condition_status" defaultValue="unknown" className="rounded border p-2">
            {knowledgeOptions}
          </select>
          <select name="observed_condition" aria-label="Conservación" defaultValue="" className="rounded border p-2">
            <option value="">Selecciona una condición si fue observada</option>
            <option value="dry">Seco</option>
            <option value="refrigerated">Refrigerado</option>
            <option value="frozen">Congelado</option>
          </select>
        </div>
      </div>

      <label className="grid gap-1 text-sm font-medium">
        Integridad del empaque o recipiente
        <select name="package_integrity" defaultValue="unknown" className="rounded border p-2">
          <option value="unknown">Desconocida</option>
          <option value="not_inspected">No inspeccionado</option>
          <option value="intact">Íntegro</option>
          <option value="damaged">Dañado</option>
        </select>
      </label>

      <TemperatureObservationFields
        prefix="product_temperature"
        title="Temperatura del alimento"
      />
      <TemperatureObservationFields
        prefix="refrigerator_temperature"
        title="Lectura del refrigerador"
      />

      <label className="grid gap-1 text-sm font-medium">
        Notas de observación
        <textarea name="notes" maxLength={1000} className="rounded border p-2" />
      </label>

      <button type="submit" className="rounded bg-slate-900 px-4 py-2 text-white">
        Guardar observación · dejar pendiente de Calidad
      </button>
    </form>
  );
}

function ObservationField({
  label,
  statusName,
  valueName,
  valueLabel,
  type = 'text',
}: {
  label: string;
  statusName: string;
  valueName: string;
  valueLabel: string;
  type?: 'text' | 'date' | 'datetime-local';
}) {
  return (
    <div className="grid gap-1 text-sm">
      <label htmlFor={`${valueName}-state`} className="font-medium">{label}</label>
      <select id={`${valueName}-state`} name={statusName} defaultValue="unknown" className="rounded border p-2">
        {knowledgeOptions}
      </select>
      <input name={valueName} type={type} aria-label={valueLabel} className="rounded border p-2" />
    </div>
  );
}

function TemperatureObservationFields({
  prefix,
  title,
}: {
  prefix: 'product_temperature' | 'refrigerator_temperature';
  title: string;
}) {
  return (
    <fieldset className="grid gap-3 rounded border p-4 md:grid-cols-2">
      <legend className="px-2 text-sm font-semibold">{title}</legend>
      <label className="grid gap-1 text-sm">
        Estado de medición
        <select name={`${prefix}_status`} defaultValue="unknown" className="rounded border p-2">
          {measurementOptions}
        </select>
      </label>
      <label className="grid gap-1 text-sm">
        Temperatura (°C)
        <input name={`${prefix}_c`} type="number" step="0.001" className="rounded border p-2" />
      </label>
      <label className="grid gap-1 text-sm">
        Qué se midió
        <input name={`${prefix}_measured`} maxLength={200} className="rounded border p-2" />
      </label>
      <label className="grid gap-1 text-sm">
        Instrumento
        <input name={`${prefix}_instrument`} maxLength={120} className="rounded border p-2" />
      </label>
    </fieldset>
  );
}
