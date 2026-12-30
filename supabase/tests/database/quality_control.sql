BEGIN;

INSERT INTO auth.users(id,aud,role,email,created_at,updated_at) VALUES
 ('d1000000-0000-0000-0000-000000000001','authenticated','authenticated','quality-admin@example.test',now(),now()),
 ('d1000000-0000-0000-0000-000000000002','authenticated','authenticated','quality-user@example.test',now(),now());
INSERT INTO public.profiles(id,full_name,email,role) VALUES
 ('d1000000-0000-0000-0000-000000000001','Quality Admin','quality-admin@example.test','admin'),
 ('d1000000-0000-0000-0000-000000000002','Quality User','quality-user@example.test','client');
INSERT INTO public.user_roles(user_id,role)
VALUES ('d1000000-0000-0000-0000-000000000001','admin');
INSERT INTO public.products(id,slug,internal_code,name,status)
VALUES ('d2000000-0000-0000-0000-000000000001','quality-product','QA-P1','Quality Product','active');
INSERT INTO public.recipes(id,product_id,name,is_active)
VALUES ('d3000000-0000-0000-0000-000000000001','d2000000-0000-0000-0000-000000000001','Quality Recipe',true);
INSERT INTO public.production_orders(
 id,production_number,recipe_id,production_status,planned_quantity,produced_quantity,completed_at
) VALUES (
 'd4000000-0000-0000-0000-000000000001','QA-PRD-1','d3000000-0000-0000-0000-000000000001','completed',10,10,now()
);
INSERT INTO public.production_outputs(id,production_order_id,product_id,quantity_produced)
VALUES (
 'd5000000-0000-0000-0000-000000000001','d4000000-0000-0000-0000-000000000001',
 'd2000000-0000-0000-0000-000000000001',10
);

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000002',true);
DO $test$ BEGIN
  IF (SELECT count(*) FROM public.quality_inspections) <> 0 THEN
    RAISE EXCEPTION 'normal user unexpectedly read quality inspections';
  END IF;
  BEGIN
    PERFORM public.record_quality_inspection(
      'd5000000-0000-0000-0000-000000000001',5,NULL,
      '[{"criterion":"Apariencia","passed":true}]'::jsonb,'[]'::jsonb
    );
    RAISE EXCEPTION 'normal user recorded a quality inspection';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$test$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
DO $test$ DECLARE inspection_id uuid; BEGIN
  inspection_id := public.record_quality_inspection(
    'd5000000-0000-0000-0000-000000000001',5,'Liberación inicial',
    '[{"criterion":"Apariencia","expected_value":"Uniforme","actual_value":"Uniforme","passed":true}]'::jsonb,
    '[]'::jsonb
  );

  BEGIN
    PERFORM public.decide_quality_release(
      inspection_id,
      'release',
      'Cumple especificación'
    );
    RAISE EXCEPTION
      'fragmented finished product release unexpectedly succeeded';
  EXCEPTION
    WHEN invalid_parameter_value THEN
      IF SQLERRM IS DISTINCT FROM
        'Finished product release requires lot and inventory data.'
      THEN
        RAISE;
      END IF;
  END;

  PERFORM public.decide_quality_release(
    inspection_id,
    'hold',
    'Retenida para revisión'
  );

  BEGIN
    PERFORM public.decide_quality_release(
      inspection_id,
      'hold',
      'Duplicada'
    );
    RAISE EXCEPTION 'quality decision was recorded twice';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
END;
$test$;

RESET ROLE;
DO $test$ BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.quality_inspections inspection
    JOIN public.quality_release_decisions decision
      ON decision.inspection_id = inspection.id
    JOIN public.production_outputs output
      ON output.id = inspection.production_output_id
    WHERE inspection.status = 'passed'
      AND inspection.result = 'ok'
      AND inspection.sampled_quantity = 5
      AND inspection.accepted_quantity = 5
      AND inspection.rejected_quantity = 0
      AND decision.decision = 'hold'
      AND decision.approved_by =
        'd1000000-0000-0000-0000-000000000001'
      AND output.quality_status = 'hold'
  ) THEN
    RAISE EXCEPTION 'quality hold is inconsistent';
  END IF;
END;
$test$;

-- Draft storage criteria and a current observation do not infer historical
-- condition, alter lot balances, or allow a reserved withdrawal to complete.
INSERT INTO public.quality_storage_specifications (
  id, product_id, specification_code, version, status, storage_condition,
  proposed_min_temperature_c, proposed_max_temperature_c, required_controls
) VALUES (
  'd6000000-0000-4000-8000-000000000001',
  'd2000000-0000-0000-0000-000000000001',
  'QA-P1-DRAFT', 1, 'draft', 'refrigerated', 0, 4,
  '{"food_temperature_c":{"required":true,"instrument":true}}'::jsonb
);
UPDATE public.production_outputs
SET quality_status = 'released'
WHERE id = 'd5000000-0000-0000-0000-000000000001';
INSERT INTO public.product_lots (
  id, product_id, lot_number, production_output_id, expiration_date,
  quantity, initial_quantity, status, remaining_value
) VALUES (
  'd7000000-0000-4000-8000-000000000001',
  'd2000000-0000-0000-0000-000000000001',
  'QA-STORAGE-LOT-1', 'd5000000-0000-0000-0000-000000000001',
  CURRENT_DATE + 7, 1, 1, 'available', 20
);
DO $test$ BEGIN
  IF public.prepared_product_lot_has_quality_release(
    'd7000000-0000-4000-8000-000000000001',
    'd2000000-0000-0000-0000-000000000001'
  ) THEN
    RAISE EXCEPTION 'a lot with only a draft storage specification was eligible';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.inventory_product_lots_available_fefo
    WHERE id = 'd7000000-0000-4000-8000-000000000001'
  ) THEN
    RAISE EXCEPTION 'a draft-specification lot appeared in FEFO availability';
  END IF;
END;
$test$;

INSERT INTO public.production_order_items (
  id, production_order_id, product_id, planned_quantity,
  consumed_quantity, status
) VALUES (
  'd8000000-0000-4000-8000-000000000001',
  'd4000000-0000-0000-0000-000000000001',
  'd2000000-0000-0000-0000-000000000001', 1, 0, 'pending'
);
INSERT INTO public.production_order_product_lot_reservations (
  id, production_order_id, production_order_item_id, product_lot_id,
  reserved_quantity, reserved_value, created_by, withdrawal_status
) VALUES (
  'd9000000-0000-4000-8000-000000000001',
  'd4000000-0000-0000-0000-000000000001',
  'd8000000-0000-4000-8000-000000000001',
  'd7000000-0000-4000-8000-000000000001', 1, 20,
  'd1000000-0000-0000-0000-000000000001', 'reserved'
);
INSERT INTO public.production_order_items (
  id, production_order_id, product_id, planned_quantity,
  consumed_quantity, status
) VALUES (
  'd8000000-0000-4000-8000-000000000002',
  'd4000000-0000-0000-0000-000000000001',
  'd2000000-0000-0000-0000-000000000001', 1, 0, 'pending'
);
INSERT INTO public.production_order_product_lot_reservations (
  id, production_order_id, production_order_item_id, product_lot_id,
  reserved_quantity, reserved_value, created_by, withdrawal_status
) VALUES (
  'd9000000-0000-4000-8000-000000000002',
  'd4000000-0000-0000-0000-000000000001',
  'd8000000-0000-4000-8000-000000000002',
  'd7000000-0000-4000-8000-000000000001', 1, 20,
  'd1000000-0000-0000-0000-000000000001', 'withdrawn'
);

DO $test$
DECLARE
  observation_id uuid;
  lot_before public.product_lots%ROWTYPE;
  lot_after public.product_lots%ROWTYPE;
BEGIN
  SELECT * INTO lot_before FROM public.product_lots
  WHERE id = 'd7000000-0000-4000-8000-000000000001';

  observation_id := public.record_product_lot_storage_observation(
    'd7000000-0000-4000-8000-000000000001',
    'unknown', NULL,
    'not_observed', NULL,
    'observed', 'QA-STORAGE-LOT-1',
    'unknown', NULL,
    'unknown', NULL,
    'unknown', NULL,
    'not_observed', NULL,
    'unknown',
    'not_measured', NULL, NULL, NULL,
    'not_measured', NULL, NULL, NULL,
    'revisiÃ³n fÃ­sica registrada sin inventar la fecha ni las temperaturas.'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.quality_storage_observations
    WHERE id = observation_id
      AND reference_status = 'unknown' AND reference IS NULL
      AND observed_at_status = 'not_observed' AND observed_at_local IS NULL
      AND expiration_status = 'unknown' AND observed_expiration_date IS NULL
      AND condition_status = 'not_observed' AND observed_condition IS NULL
      AND product_temperature_status = 'not_measured'
      AND product_temperature_c IS NULL
      AND refrigerator_temperature_status = 'not_measured'
      AND refrigerator_temperature_c IS NULL
      AND specification_id = 'd6000000-0000-4000-8000-000000000001'
      AND decision_status = 'pending_quality_decision'
      AND recorded_by = 'd1000000-0000-0000-0000-000000000001'
      AND recorded_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'unknown and unmeasured observation values were not retained explicitly';
  END IF;

  SELECT * INTO lot_after FROM public.product_lots
  WHERE id = 'd7000000-0000-4000-8000-000000000001';
  IF lot_after.quantity IS DISTINCT FROM lot_before.quantity
    OR lot_after.remaining_value IS DISTINCT FROM lot_before.remaining_value
    OR lot_after.status IS DISTINCT FROM lot_before.status THEN
    RAISE EXCEPTION 'storage observation modified lot balance, value or status';
  END IF;
  IF public.prepared_product_lot_has_quality_release(
    'd7000000-0000-4000-8000-000000000001',
    'd2000000-0000-0000-0000-000000000001'
  ) THEN
    RAISE EXCEPTION 'a pending storage observation left the lot eligible';
  END IF;
  UPDATE public.quality_storage_specifications
  SET status = 'approved', approved_at = now(),
    approved_by = 'd1000000-0000-0000-0000-000000000001'
  WHERE id = 'd6000000-0000-4000-8000-000000000001';
  IF public.prepared_product_lot_has_quality_release(
    'd7000000-0000-4000-8000-000000000001',
    'd2000000-0000-0000-0000-000000000001'
  ) THEN
    RAISE EXCEPTION 'a pending observation did not block after spec approval';
  END IF;
  UPDATE public.quality_storage_specifications
  SET status = 'draft', approved_at = NULL, approved_by = NULL
  WHERE id = 'd6000000-0000-4000-8000-000000000001';

  BEGIN
    UPDATE public.production_order_product_lot_reservations
    SET withdrawal_status = 'withdrawn'
    WHERE id = 'd9000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'physical withdrawal succeeded while storage evidence was pending';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    UPDATE public.production_order_product_lot_reservations
    SET consumed_quantity = 1, surplus_quantity = 0
    WHERE id = 'd9000000-0000-4000-8000-000000000002';
    RAISE EXCEPTION 'production consumption succeeded while storage evidence was pending';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  IF (SELECT withdrawal_status FROM public.production_order_product_lot_reservations
      WHERE id = 'd9000000-0000-4000-8000-000000000001') <> 'reserved'
    OR (SELECT consumed_quantity FROM public.production_order_product_lot_reservations
      WHERE id = 'd9000000-0000-4000-8000-000000000002') IS NOT NULL
    OR (SELECT quantity FROM public.product_lots
      WHERE id = 'd7000000-0000-4000-8000-000000000001') <> 1 THEN
    RAISE EXCEPTION 'blocked physical withdrawal partially changed reservation or lot';
  END IF;
END;
$test$;

ROLLBACK;
