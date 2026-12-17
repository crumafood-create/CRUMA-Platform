-- Permit the configured prepared-ingredient family to complete in kilograms
-- before a downstream recipe has been created.
BEGIN;

CREATE OR REPLACE FUNCTION public.complete_production_order_with_mass_output(
  p_production_order_id uuid,
  p_actual_mass_quantity numeric,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  order_row public.production_orders%ROWTYPE;
  existing_output public.production_outputs%ROWTYPE;
  existing_completion public.production_mass_output_completion_operations%ROWTYPE;
  output_id uuid;
  v_product_id uuid;
BEGIN
  IF NOT public.is_admin(auth.uid()) THEN
    RAISE insufficient_privilege
      USING MESSAGE = 'Production completion requires an administrator.';
  END IF;
  IF p_production_order_id IS NULL OR p_idempotency_key IS NULL
    OR p_actual_mass_quantity IS NULL OR p_actual_mass_quantity <= 0
    OR p_actual_mass_quantity::text IN ('NaN', 'Infinity', '-Infinity')
    OR p_actual_mass_quantity <> round(p_actual_mass_quantity, 4) THEN
    RAISE EXCEPTION 'El peso real debe ser positivo en kg con hasta cuatro decimales.'
      USING ERRCODE = '22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_idempotency_key::text, 0)
  );
  SELECT * INTO order_row FROM public.production_orders
  WHERE id = p_production_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Production order was not found.' USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO existing_output FROM public.production_outputs
  WHERE production_order_id = order_row.id
    AND mass_quantity_produced IS NOT NULL;
  IF FOUND THEN
    SELECT * INTO existing_completion
    FROM public.production_mass_output_completion_operations
    WHERE production_order_id = order_row.id;
    IF existing_output.mass_quantity_produced IS DISTINCT FROM p_actual_mass_quantity
      OR NOT FOUND
      OR existing_completion.idempotency_key IS DISTINCT FROM p_idempotency_key THEN
      RAISE unique_violation USING MESSAGE = 'Mass output was already completed with different data.';
    END IF;
    RETURN existing_output.id;
  END IF;
  IF order_row.production_status IS DISTINCT FROM 'in_progress' THEN
    RAISE EXCEPTION 'Production order must be in progress.' USING ERRCODE = '23514';
  END IF;
  SELECT recipe.product_id INTO v_product_id
  FROM public.recipes AS recipe WHERE recipe.id = order_row.recipe_id;
  IF v_product_id IS NULL OR NOT (
    EXISTS (
      SELECT 1 FROM public.recipe_items AS ingredient
      WHERE ingredient.product_id = v_product_id
    )
    OR EXISTS (
      SELECT 1
      FROM public.products AS product
      JOIN public.product_families AS family
        ON family.id = product.family_id
      JOIN public.units_of_measure AS unit
        ON unit.id = product.unit_of_measure_id
      WHERE product.id = v_product_id
        AND family.slug = 'ingredientes-preparados'
        AND family.is_active IS TRUE
        AND family.deleted_at IS NULL
        AND unit.code = 'kg'
        AND unit.is_active IS TRUE
    )
  ) THEN
    RAISE EXCEPTION 'Production order does not produce an intermediate kg product.'
      USING ERRCODE = '23514';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_row.id
  ) OR EXISTS (
    SELECT 1 FROM public.production_order_items
    WHERE production_order_id = order_row.id
      AND status IS DISTINCT FROM 'completed'
  ) THEN
    RAISE EXCEPTION 'Todos los ingredientes de la preparación deben estar consumidos.'
      USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.production_outputs (
    production_order_id, product_id, quantity_produced,
    mass_quantity_produced, quality_status
  ) VALUES (order_row.id, v_product_id, 1, p_actual_mass_quantity, 'pending')
  RETURNING id INTO output_id;

  UPDATE public.production_order_product_lot_reservations
  SET surplus_destination_output_id = output_id
  WHERE surplus_disposition = 'reuse'
    AND surplus_destination_production_order_id = order_row.id;

  UPDATE public.production_orders
  SET production_status = 'completed', completed_at = now(), updated_at = now()
  WHERE id = order_row.id;

  INSERT INTO public.production_mass_output_completion_operations (
    idempotency_key, production_order_id, production_output_id,
    actual_mass_quantity, completed_by
  ) VALUES (
    p_idempotency_key, order_row.id, output_id,
    p_actual_mass_quantity, auth.uid()
  );
  RETURN output_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.complete_production_order_with_mass_output(uuid, numeric, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.complete_production_order_with_mass_output(uuid, numeric, uuid)
  TO authenticated;

COMMIT;
