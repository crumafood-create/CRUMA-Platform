BEGIN;

CREATE TABLE public.quality_storage_specifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  specification_code text NOT NULL,
  version integer NOT NULL CHECK (version > 0),
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'approved', 'retired')),
  storage_condition text NOT NULL
    CHECK (storage_condition IN ('dry', 'refrigerated', 'frozen')),
  proposed_min_temperature_c numeric(6,2),
  proposed_max_temperature_c numeric(6,2),
  required_controls jsonb NOT NULL,
  approved_at timestamptz,
  approved_by uuid REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (product_id, version),
  UNIQUE (specification_code, version),
  CHECK (
    (proposed_min_temperature_c IS NULL AND proposed_max_temperature_c IS NULL)
    OR (
      proposed_min_temperature_c IS NOT NULL
      AND proposed_max_temperature_c IS NOT NULL
      AND proposed_min_temperature_c <= proposed_max_temperature_c
    )
  ),
  CHECK (
    (status = 'approved' AND approved_at IS NOT NULL AND approved_by IS NOT NULL)
    OR (status <> 'approved' AND approved_at IS NULL AND approved_by IS NULL)
  ),
  CHECK (jsonb_typeof(required_controls) = 'object')
);

COMMENT ON TABLE public.quality_storage_specifications IS
  'Versioned storage criteria. Draft versions document proposals but do not authorize lot release or use.';

INSERT INTO public.quality_storage_specifications (
  product_id, specification_code, version, status, storage_condition,
  proposed_min_temperature_c, proposed_max_temperature_c, required_controls
)
SELECT product.id, specification.specification_code, 1, 'draft', 'refrigerated', 0, 4,
  '{
    "lot_identity": true,
    "expiration_date": true,
    "physical_location": true,
    "package_integrity": true,
    "observed_condition": true,
    "food_temperature_c": {"required": true, "instrument": true},
    "refrigerator_temperature_c": {"required": true, "instrument": true}
  }'::jsonb
FROM (VALUES
  ('PRD-JAM-RALLADO', 'HAM-GRATED-REF'),
  ('PRD-QSO-RALLADO', 'CHEESE-GRATED-REF')
) AS specification(internal_code, specification_code)
JOIN public.products AS product ON product.internal_code = specification.internal_code
ON CONFLICT (product_id, version) DO NOTHING;

ALTER TABLE public.quality_storage_specifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY quality_storage_specifications_admin_read
  ON public.quality_storage_specifications FOR SELECT TO authenticated
  USING (public.is_admin(auth.uid()));
REVOKE ALL ON TABLE public.quality_storage_specifications
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.quality_storage_specifications TO authenticated;

CREATE TABLE public.quality_storage_observations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  product_lot_id uuid NOT NULL REFERENCES public.product_lots(id) ON DELETE RESTRICT,
  specification_id uuid REFERENCES public.quality_storage_specifications(id) ON DELETE RESTRICT,
  reference_status text NOT NULL CHECK (reference_status IN ('observed', 'unknown', 'not_observed')),
  reference text,
  observed_at_status text NOT NULL CHECK (observed_at_status IN ('observed', 'unknown', 'not_observed')),
  observed_at_local timestamp without time zone,
  observed_at_timezone text NOT NULL DEFAULT 'America/Mexico_City',
  lot_number_status text NOT NULL CHECK (lot_number_status IN ('observed', 'unknown', 'not_observed')),
  observed_lot_number text,
  expiration_status text NOT NULL CHECK (expiration_status IN ('observed', 'unknown', 'not_observed')),
  observed_expiration_date date,
  location_status text NOT NULL CHECK (location_status IN ('observed', 'unknown', 'not_observed')),
  observed_location_id uuid REFERENCES public.inventory_locations(id) ON DELETE RESTRICT,
  observed_location_name text,
  condition_status text NOT NULL CHECK (condition_status IN ('observed', 'unknown', 'not_observed')),
  observed_condition text CHECK (observed_condition IN ('dry', 'refrigerated', 'frozen')),
  package_integrity text NOT NULL CHECK (package_integrity IN ('intact', 'damaged', 'not_inspected', 'unknown')),
  product_temperature_status text NOT NULL CHECK (product_temperature_status IN ('measured', 'not_measured', 'unknown')),
  product_temperature_c numeric(7,3),
  product_temperature_measured text,
  product_temperature_instrument text,
  refrigerator_temperature_status text NOT NULL CHECK (refrigerator_temperature_status IN ('measured', 'not_measured', 'unknown')),
  refrigerator_temperature_c numeric(7,3),
  refrigerator_temperature_measured text,
  refrigerator_temperature_instrument text,
  notes text,
  decision_status text NOT NULL DEFAULT 'pending_quality_decision'
    CHECK (decision_status = 'pending_quality_decision'),
  recorded_at timestamptz NOT NULL DEFAULT now(),
  recorded_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  CHECK ((reference_status = 'observed') = (reference IS NOT NULL)),
  CHECK ((observed_at_status = 'observed') = (observed_at_local IS NOT NULL)),
  CHECK ((lot_number_status = 'observed') = (observed_lot_number IS NOT NULL)),
  CHECK ((expiration_status = 'observed') = (observed_expiration_date IS NOT NULL)),
  CHECK ((location_status = 'observed') = (observed_location_id IS NOT NULL)),
  CHECK ((location_status = 'observed') = (observed_location_name IS NOT NULL)),
  CHECK ((condition_status = 'observed') = (observed_condition IS NOT NULL)),
  CHECK (
    (product_temperature_status = 'measured'
      AND product_temperature_c IS NOT NULL
      AND product_temperature_measured IS NOT NULL
      AND product_temperature_instrument IS NOT NULL)
    OR (product_temperature_status <> 'measured'
      AND product_temperature_c IS NULL
      AND product_temperature_measured IS NULL
      AND product_temperature_instrument IS NULL)
  ),
  CHECK (
    (refrigerator_temperature_status = 'measured'
      AND refrigerator_temperature_c IS NOT NULL
      AND refrigerator_temperature_measured IS NOT NULL
      AND refrigerator_temperature_instrument IS NOT NULL)
    OR (refrigerator_temperature_status <> 'measured'
      AND refrigerator_temperature_c IS NULL
      AND refrigerator_temperature_measured IS NULL
      AND refrigerator_temperature_instrument IS NULL)
  ),
  CHECK (reference IS NULL OR length(btrim(reference)) BETWEEN 1 AND 250),
  CHECK (observed_lot_number IS NULL OR length(btrim(observed_lot_number)) BETWEEN 1 AND 100),
  CHECK (notes IS NULL OR length(notes) <= 1000)
);

CREATE INDEX quality_storage_observations_lot_idx
  ON public.quality_storage_observations(product_lot_id, recorded_at DESC);

ALTER TABLE public.quality_storage_observations ENABLE ROW LEVEL SECURITY;
CREATE POLICY quality_storage_observations_admin_read
  ON public.quality_storage_observations FOR SELECT TO authenticated
  USING (public.is_admin(auth.uid()));
REVOKE ALL ON TABLE public.quality_storage_observations
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.quality_storage_observations TO authenticated;

CREATE FUNCTION public.record_product_lot_storage_observation(
  p_product_lot_id uuid,
  p_reference_status text,
  p_reference text,
  p_observed_at_status text,
  p_observed_at_local timestamp without time zone,
  p_lot_number_status text,
  p_observed_lot_number text,
  p_expiration_status text,
  p_observed_expiration_date date,
  p_location_status text,
  p_observed_location_id uuid,
  p_condition_status text,
  p_observed_condition text,
  p_package_integrity text,
  p_product_temperature_status text,
  p_product_temperature_c numeric,
  p_product_temperature_measured text,
  p_product_temperature_instrument text,
  p_refrigerator_temperature_status text,
  p_refrigerator_temperature_c numeric,
  p_refrigerator_temperature_measured text,
  p_refrigerator_temperature_instrument text,
  p_notes text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  lot public.product_lots%ROWTYPE;
  observed_location_name text;
  latest_specification_id uuid;
  observation_id uuid;
BEGIN
  IF NOT coalesce(public.is_admin(auth.uid()), false) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Storage observation requires an administrator.';
  END IF;
  IF p_product_lot_id IS NULL THEN
    RAISE EXCEPTION 'Selecciona un lote de producto.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO lot
  FROM public.product_lots
  WHERE id = p_product_lot_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El lote de producto no existe.' USING ERRCODE = 'P0002';
  END IF;

  IF p_location_status = 'observed' THEN
    SELECT location.name INTO observed_location_name
    FROM public.inventory_locations AS location
    WHERE location.id = p_observed_location_id
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'La ubicación observada no existe.' USING ERRCODE = '23503';
    END IF;
  END IF;

  SELECT specification.id INTO latest_specification_id
  FROM public.quality_storage_specifications AS specification
  WHERE specification.product_id = lot.product_id
  ORDER BY specification.version DESC
  LIMIT 1;

  INSERT INTO public.quality_storage_observations (
    product_lot_id, specification_id,
    reference_status, reference,
    observed_at_status, observed_at_local,
    lot_number_status, observed_lot_number,
    expiration_status, observed_expiration_date,
    location_status, observed_location_id, observed_location_name,
    condition_status, observed_condition, package_integrity,
    product_temperature_status, product_temperature_c,
    product_temperature_measured, product_temperature_instrument,
    refrigerator_temperature_status, refrigerator_temperature_c,
    refrigerator_temperature_measured, refrigerator_temperature_instrument,
    notes, recorded_by
  ) VALUES (
    lot.id, latest_specification_id,
    p_reference_status, nullif(btrim(p_reference), ''),
    p_observed_at_status, p_observed_at_local,
    p_lot_number_status, nullif(btrim(p_observed_lot_number), ''),
    p_expiration_status, p_observed_expiration_date,
    p_location_status, p_observed_location_id, observed_location_name,
    p_condition_status, p_observed_condition, p_package_integrity,
    p_product_temperature_status, p_product_temperature_c,
    nullif(btrim(p_product_temperature_measured), ''),
    nullif(btrim(p_product_temperature_instrument), ''),
    p_refrigerator_temperature_status, p_refrigerator_temperature_c,
    nullif(btrim(p_refrigerator_temperature_measured), ''),
    nullif(btrim(p_refrigerator_temperature_instrument), ''),
    nullif(btrim(p_notes), ''), auth.uid()
  ) RETURNING id INTO observation_id;

  RETURN observation_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.record_product_lot_storage_observation(
  uuid, text, text, text, timestamp without time zone, text, text, text, date,
  text, uuid, text, text, text, text, numeric, text, text, text, numeric, text, text, text
) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_product_lot_storage_observation(
  uuid, text, text, text, timestamp without time zone, text, text, text, date,
  text, uuid, text, text, text, text, numeric, text, text, text, numeric, text, text, text
) TO authenticated;

-- Preserve the existing authorization rule and extend the same function OID so
-- dependent SQL functions and views cannot keep calling an older helper.
CREATE OR REPLACE FUNCTION public.prepared_product_lot_has_quality_release(
  p_product_lot_id uuid,
  p_product_id uuid
) RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT (
    EXISTS (
      SELECT 1 FROM public.production_outputs AS output
      WHERE output.id = (
        SELECT lot.production_output_id FROM public.product_lots AS lot
        WHERE lot.id = p_product_lot_id AND lot.product_id = p_product_id
      ) AND output.product_id = p_product_id AND output.quality_status = 'released'
    ) OR EXISTS (
      SELECT 1
      FROM public.prepared_ingredient_product_lot_migrations AS transfer
      JOIN public.raw_material_lots AS raw_lot ON raw_lot.id = transfer.raw_material_lot_id
      JOIN public.raw_materials AS material ON material.id = raw_lot.raw_material_id
      JOIN public.product_lots AS product_lot ON product_lot.id = transfer.product_lot_id
      LEFT JOIN public.quality_release_decisions AS decision
        ON decision.id = transfer.quality_release_decision_id
      LEFT JOIN public.quality_inspections AS inspection ON inspection.id = decision.inspection_id
      WHERE transfer.product_lot_id = p_product_lot_id
        AND product_lot.product_id = p_product_id
        AND material.prepared_product_id = p_product_id
        AND (
          (transfer.transfer_type = 'direct_preparation'
            AND material.internal_code IN (
              'MP-PAL-QUESO-PARTY', 'MP-PAL-QUESO-TRAD', 'MP-QSO-RECORTE',
              'MP-JAM-RALLADO', 'MP-QSO-RALLADO'
            ))
          OR (transfer.transfer_type IN ('backfill', 'quality_release')
            AND decision.subject_type = 'raw_material_lot'
            AND decision.raw_material_lot_id = raw_lot.id
            AND decision.decision = 'release' AND inspection.status = 'passed')
        )
    )
  )
    AND NOT EXISTS (
      SELECT 1
      FROM public.quality_storage_specifications AS specification
      WHERE specification.product_id = p_product_id
        AND specification.version = (
          SELECT max(latest.version)
          FROM public.quality_storage_specifications AS latest
          WHERE latest.product_id = p_product_id
        )
        AND specification.status <> 'approved'
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.quality_storage_observations AS observation
      WHERE observation.product_lot_id = p_product_lot_id
        AND observation.decision_status = 'pending_quality_decision'
    );
$function$;
REVOKE ALL ON FUNCTION public.prepared_product_lot_has_quality_release(uuid, uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.prepared_product_lot_has_quality_release(uuid, uuid)
  TO authenticated, service_role;

CREATE FUNCTION public.prevent_pending_storage_quality_product_withdrawal()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  reserved_product_id uuid;
BEGIN
  IF (OLD.withdrawal_status = 'reserved' AND NEW.withdrawal_status = 'withdrawn')
    OR (OLD.consumed_quantity IS DISTINCT FROM NEW.consumed_quantity
      AND NEW.consumed_quantity IS NOT NULL) THEN
    SELECT item.product_id INTO reserved_product_id
    FROM public.production_order_items AS item
    WHERE item.id = NEW.production_order_item_id;
    IF reserved_product_id IS NOT NULL
      AND NOT public.prepared_product_lot_has_quality_release(
        NEW.product_lot_id, reserved_product_id
      ) THEN
      RAISE EXCEPTION 'El lote tiene una observación pendiente o carece de ficha de conservación aprobada.'
        USING ERRCODE = '23514';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.prevent_pending_storage_quality_product_withdrawal()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER production_order_product_lot_requires_storage_quality_clearance
  BEFORE UPDATE OF withdrawal_status, consumed_quantity
  ON public.production_order_product_lot_reservations
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_pending_storage_quality_product_withdrawal();

NOTIFY pgrst, 'reload schema';
COMMIT;
