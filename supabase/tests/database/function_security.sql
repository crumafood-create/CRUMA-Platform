-- Run after a local reset:
-- docker exec -i supabase_db_cruma-platform \
--   psql -U postgres -d postgres -v ON_ERROR_STOP=1 \
--   < supabase/tests/database/function_security.sql

BEGIN;

DO $test$
DECLARE
  signature text;
  function_oid oid;
  search_path_setting text;
  hardened_functions constant text[] := ARRAY[
    'public.create_production_order_items(uuid)',
    'public.create_production_order_draft(uuid,numeric,text,uuid)',
    'public.start_production_order_with_mass_lot_reservations(uuid,jsonb,uuid)',
    'public.start_production_order_with_measured_product_withdrawals(uuid,jsonb,uuid)',
    'public.confirm_production_order_product_lot_withdrawals(uuid,uuid[],uuid)',
    'public.complete_production_order_with_measured_intermediate_output(uuid,numeric,jsonb,uuid)',
    'public.transition_production_order_lifecycle(uuid,text,text,uuid)',
    'public.settle_production_cost(uuid,numeric,numeric,uuid)',
    'public.decrease_product_lot_quantity(uuid,numeric)',
    'public.handle_new_user()',
    'public.is_admin(uuid)',
    'public.add_sales_order_item(uuid,uuid,numeric,numeric)',
    'public.confirm_sales_order(uuid)',
    'public.start_product_lot_freezing(uuid,integer,text,uuid)',
    'public.resolve_product_lot_freezing(uuid,integer,text,boolean,text,uuid)',
    'public.get_product_lot_storage_pick_suggestion(uuid,text)',
    'public.get_product_lot_storage_balances(uuid)',
    'public.get_pending_product_lot_freezing_operations()',
    'public.transition_sales_order(uuid,text,text)',
    'public.confirm_picking_item(uuid,text)',
    'public.confirm_picking_item_with_condition(uuid,text,text,integer)',
    'public.release_production_output_to_inventory(uuid,text,date,uuid,uuid)',
    'public.deliver_sales_order(uuid)',
    'public.add_purchase_order_item(uuid,uuid,numeric,numeric)',
    'public.add_purchase_order_item_with_presentation(uuid,uuid,text,numeric,numeric,numeric)',
    'public.update_purchase_order_item_presentation(uuid,text,numeric,numeric,numeric)',
    'public.delete_purchase_order_item(uuid)',
    'public.update_purchase_order_freight(uuid,numeric)',
    'public.calculate_purchase_order_line(text,numeric,numeric,numeric)',
    'public.set_purchase_order_presentation_defaults()',
    'public.sync_purchase_order_totals()',
    'public.sync_purchase_order_amounts()',
    'public.guard_purchase_order_package_receipt()',
    'public.release_finished_product_quality_to_inventory(uuid,text,date,uuid,uuid,uuid,text)',
    'public.dispose_finished_product_nonconformance(uuid,text,text,uuid)',
    'public.receive_purchase_order(uuid)',
    'public.register_receivable_payment(uuid,date,numeric,text,text,text)',
    'public.receive_purchase_order_item(uuid,numeric)',
    'public.receive_purchase_order_lot(uuid,numeric,text,date,uuid,uuid)',
    'public.record_quality_inspection(uuid,integer,text,jsonb,jsonb)',
    'public.decide_quality_release(uuid,text,text)',
    'public.record_raw_material_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.decide_raw_material_quality_release(uuid,text,text)',
    'public.record_prepared_ingredient_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.release_prepared_ingredient_quality_lot(uuid,text,uuid,date,text)',
    'public.retain_prepared_ingredient_for_storage_correction(uuid,text)',
    'public.require_new_quality_release_after_storage_correction()',
    'public.consume_production_material_fefo(uuid,text,uuid)',
    'public.complete_production_yield_to_quarantine(uuid,integer,integer,text,uuid)',
    'public.guard_recipe_item_output_product()',
    'public.guard_production_order_recipe_ingredients()',
    'public.dispose_production_mass_surplus_as_waste(uuid,text)',
    'public.approve_production_intermediate_overconsumption(uuid,text,uuid)',
    'public.return_production_intermediate_surplus_to_source_lot(uuid,text)',
    'public.record_production_intermediate_surplus_unresolved(uuid,text)',
    'public.start_production_order_with_mass_surplus_reuse(uuid,uuid[],uuid)',
    'public.complete_production_order_with_mass_output(uuid,numeric,uuid)',
    'public.apply_mass_output_quantity_to_product_lot()',
    'public.apply_mass_output_quantity_to_inventory_movement()',
    'public.link_reused_mass_surplus_to_product_lot()',
    'public.record_cheese_cut(uuid,text,uuid,uuid,numeric,integer,numeric,numeric,numeric,date,uuid,text)',
    'public.record_cheese_grating(uuid,uuid,numeric,numeric,numeric,date,uuid,text)',
    'public.record_cheese_grating_from_raw_material(uuid,uuid,numeric,numeric,numeric,uuid,text)',
    'public.record_ham_grating(uuid,uuid,numeric,numeric,numeric,date,uuid,text)'
  ];
BEGIN
  FOREACH signature IN ARRAY hardened_functions LOOP
    function_oid := to_regprocedure(signature);

    IF function_oid IS NULL THEN
      RAISE EXCEPTION 'Missing function: %', signature;
    END IF;

    SELECT setting
    INTO search_path_setting
    FROM pg_proc AS procedure
    CROSS JOIN LATERAL unnest(
      coalesce(procedure.proconfig, ARRAY[]::text[])
    ) AS setting
    WHERE procedure.oid = function_oid
      AND setting LIKE 'search_path=%';

    IF search_path_setting IS NULL
      OR split_part(search_path_setting, '=', 2) NOT IN ('', '""')
    THEN
      RAISE EXCEPTION
        'Function % must have an empty search_path; found %',
        signature,
        coalesce(search_path_setting, '<unset>');
    END IF;
  END LOOP;
END;
$test$;

DO $test$
DECLARE
  signature text;
  function_oid oid;
  public_can_execute boolean;
  authenticated_should_execute boolean;
  all_functions constant text[] := ARRAY[
    'public.create_production_order_items(uuid)',
    'public.create_production_order_draft(uuid,numeric,text,uuid)',
    'public.start_production_order_with_mass_lot_reservations(uuid,jsonb,uuid)',
    'public.start_production_order_with_measured_product_withdrawals(uuid,jsonb,uuid)',
    'public.confirm_production_order_product_lot_withdrawals(uuid,uuid[],uuid)',
    'public.complete_production_order_with_measured_intermediate_output(uuid,numeric,jsonb,uuid)',
    'public.transition_production_order_lifecycle(uuid,text,text,uuid)',
    'public.settle_production_cost(uuid,numeric,numeric,uuid)',
    'public.decrease_product_lot_quantity(uuid,numeric)',
    'public.generate_invoice_number()',
    'public.generate_purchase_requisition_number()',
    'public.handle_new_user()',
    'public.is_admin(uuid)',
    'public.log_order_status_change()',
    'public.add_sales_order_item(uuid,uuid,numeric,numeric)',
    'public.confirm_sales_order(uuid)',
    'public.start_product_lot_freezing(uuid,integer,text,uuid)',
    'public.resolve_product_lot_freezing(uuid,integer,text,boolean,text,uuid)',
    'public.get_product_lot_storage_pick_suggestion(uuid,text)',
    'public.get_product_lot_storage_balances(uuid)',
    'public.get_pending_product_lot_freezing_operations()',
    'public.transition_sales_order(uuid,text,text)',
    'public.confirm_picking_item(uuid,text)',
    'public.confirm_picking_item_with_condition(uuid,text,text,integer)',
    'public.release_production_output_to_inventory(uuid,text,date,uuid,uuid)',
    'public.release_finished_product_quality_to_inventory(uuid,text,date,uuid,uuid,uuid,text)',
    'public.dispose_finished_product_nonconformance(uuid,text,text,uuid)',
    'public.deliver_sales_order(uuid)',
    'public.add_purchase_order_item(uuid,uuid,numeric,numeric)',
    'public.add_purchase_order_item_with_presentation(uuid,uuid,text,numeric,numeric,numeric)',
    'public.update_purchase_order_item_presentation(uuid,text,numeric,numeric,numeric)',
    'public.delete_purchase_order_item(uuid)',
    'public.update_purchase_order_freight(uuid,numeric)',
    'public.calculate_purchase_order_line(text,numeric,numeric,numeric)',
    'public.set_purchase_order_presentation_defaults()',
    'public.sync_purchase_order_totals()',
    'public.sync_purchase_order_amounts()',
    'public.guard_purchase_order_package_receipt()',
    'public.receive_purchase_order(uuid)',
    'public.register_receivable_payment(uuid,date,numeric,text,text,text)',
    'public.receive_purchase_order_item(uuid,numeric)',
    'public.receive_purchase_order_lot(uuid,numeric,text,date,uuid,uuid)',
    'public.record_quality_inspection(uuid,integer,text,jsonb,jsonb)',
    'public.decide_quality_release(uuid,text,text)',
    'public.record_raw_material_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.decide_raw_material_quality_release(uuid,text,text)',
    'public.record_prepared_ingredient_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.record_cheese_cut(uuid,text,uuid,uuid,numeric,integer,numeric,numeric,numeric,uuid,text)',
    'public.record_cheese_cut(uuid,text,uuid,uuid,numeric,integer,numeric,numeric,numeric,date,uuid,text)',
    'public.record_cheese_grating(uuid,uuid,numeric,numeric,numeric,uuid,text)',
    'public.record_cheese_grating(uuid,uuid,numeric,numeric,numeric,date,uuid,text)',
    'public.record_cheese_grating_from_raw_material(uuid,uuid,numeric,numeric,numeric,uuid,text)',
    'public.record_ham_grating(uuid,uuid,numeric,numeric,numeric,uuid,text)',
    'public.record_ham_grating(uuid,uuid,numeric,numeric,numeric,date,uuid,text)',
    'public.release_prepared_ingredient_quality_lot(uuid,text,uuid,date,text)',
    'public.retain_prepared_ingredient_for_storage_correction(uuid,text)',
    'public.require_new_quality_release_after_storage_correction()',
    'public.recalculate_cart_totals()',
    'public.set_updated_at()',
    'public.sync_order_payment_status()',
    'public.update_order_timestamp()',
    'public.consume_production_material_fefo(uuid,text,uuid)',
    'public.complete_production_yield_to_quarantine(uuid,integer,integer,text,uuid)',
    'public.guard_recipe_item_output_product()',
    'public.guard_production_order_recipe_ingredients()',
    'public.dispose_production_mass_surplus_as_waste(uuid,text)',
    'public.approve_production_intermediate_overconsumption(uuid,text,uuid)',
    'public.return_production_intermediate_surplus_to_source_lot(uuid,text)',
    'public.record_production_intermediate_surplus_unresolved(uuid,text)',
    'public.start_production_order_with_mass_surplus_reuse(uuid,uuid[],uuid)',
    'public.complete_production_order_with_mass_output(uuid,numeric,uuid)',
    'public.apply_mass_output_quantity_to_product_lot()',
    'public.apply_mass_output_quantity_to_inventory_movement()',
    'public.link_reused_mass_surplus_to_product_lot()'
  ];
   authenticated_functions constant text[] := ARRAY[
    'public.create_production_order_draft(uuid,numeric,text,uuid)',
    'public.start_production_order_with_mass_lot_reservations(uuid,jsonb,uuid)',
    'public.start_production_order_with_measured_product_withdrawals(uuid,jsonb,uuid)',
    'public.confirm_production_order_product_lot_withdrawals(uuid,uuid[],uuid)',
    'public.complete_production_order_with_measured_intermediate_output(uuid,numeric,jsonb,uuid)',
    'public.transition_production_order_lifecycle(uuid,text,text,uuid)',
    'public.settle_production_cost(uuid,numeric,numeric,uuid)',
    'public.decrease_product_lot_quantity(uuid,numeric)',
    'public.is_admin(uuid)',
    'public.add_sales_order_item(uuid,uuid,numeric,numeric)',
    'public.confirm_sales_order(uuid)',
    'public.start_product_lot_freezing(uuid,integer,text,uuid)',
    'public.resolve_product_lot_freezing(uuid,integer,text,boolean,text,uuid)',
    'public.get_product_lot_storage_pick_suggestion(uuid,text)',
    'public.get_product_lot_storage_balances(uuid)',
    'public.get_pending_product_lot_freezing_operations()',
    'public.transition_sales_order(uuid,text,text)',
    'public.confirm_picking_item(uuid,text)',
    'public.confirm_picking_item_with_condition(uuid,text,text,integer)',
    'public.release_finished_product_quality_to_inventory(uuid,text,date,uuid,uuid,uuid,text)',
    'public.dispose_finished_product_nonconformance(uuid,text,text,uuid)',
    'public.deliver_sales_order(uuid)',
    'public.add_purchase_order_item(uuid,uuid,numeric,numeric)',
    'public.add_purchase_order_item_with_presentation(uuid,uuid,text,numeric,numeric,numeric)',
    'public.update_purchase_order_item_presentation(uuid,text,numeric,numeric,numeric)',
    'public.delete_purchase_order_item(uuid)',
    'public.update_purchase_order_freight(uuid,numeric)',
    'public.register_receivable_payment(uuid,date,numeric,text,text,text)',
    'public.receive_purchase_order_lot(uuid,numeric,text,date,uuid,uuid)',
    'public.record_quality_inspection(uuid,integer,text,jsonb,jsonb)',
    'public.decide_quality_release(uuid,text,text)',
    'public.record_raw_material_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.decide_raw_material_quality_release(uuid,text,text)',
    'public.record_prepared_ingredient_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.release_prepared_ingredient_quality_lot(uuid,text,uuid,date,text)',
    'public.retain_prepared_ingredient_for_storage_correction(uuid,text)',
    'public.consume_production_material_fefo(uuid,text,uuid)',
    'public.complete_production_yield_to_quarantine(uuid,integer,integer,text,uuid)',
    'public.dispose_production_mass_surplus_as_waste(uuid,text)',
    'public.approve_production_intermediate_overconsumption(uuid,text,uuid)',
    'public.return_production_intermediate_surplus_to_source_lot(uuid,text)',
    'public.record_production_intermediate_surplus_unresolved(uuid,text)',
    'public.start_production_order_with_mass_surplus_reuse(uuid,uuid[],uuid)',
    'public.complete_production_order_with_mass_output(uuid,numeric,uuid)',
    'public.record_cheese_cut(uuid,text,uuid,uuid,numeric,integer,numeric,numeric,numeric,date,uuid,text)',
    'public.record_cheese_grating(uuid,uuid,numeric,numeric,numeric,date,uuid,text)',
    'public.record_cheese_grating_from_raw_material(uuid,uuid,numeric,numeric,numeric,uuid,text)',
    'public.record_ham_grating(uuid,uuid,numeric,numeric,numeric,date,uuid,text)'
  ];
BEGIN
  FOREACH signature IN ARRAY all_functions LOOP
    function_oid := to_regprocedure(signature);

    IF function_oid IS NULL THEN
      RAISE EXCEPTION 'Missing function: %', signature;
    END IF;

    SELECT EXISTS (
      SELECT 1
      FROM pg_proc AS procedure
      CROSS JOIN LATERAL aclexplode(
        coalesce(
          procedure.proacl,
          acldefault('f', procedure.proowner)
        )
      ) AS privilege
      WHERE procedure.oid = function_oid
        AND privilege.grantee = 0
        AND privilege.privilege_type = 'EXECUTE'
    )
    INTO public_can_execute;

    IF public_can_execute THEN
      RAISE EXCEPTION 'PUBLIC must not execute %', signature;
    END IF;

    IF has_function_privilege('anon', signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'anon must not execute %', signature;
    END IF;

    IF has_function_privilege('service_role', signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'service_role must not execute %', signature;
    END IF;

    authenticated_should_execute :=
      signature = ANY(authenticated_functions);

    IF has_function_privilege(
      'authenticated',
      signature,
      'EXECUTE'
    ) IS DISTINCT FROM authenticated_should_execute
    THEN
      RAISE EXCEPTION
        'Unexpected authenticated EXECUTE privilege for %',
        signature;
    END IF;
  END LOOP;
END;
$test$;

DO $test$
BEGIN
  IF (
    SELECT procedure.prosecdef
    FROM pg_proc AS procedure
    WHERE procedure.oid =
      to_regprocedure('public.create_production_order_items(uuid)')
  ) THEN
    RAISE EXCEPTION
      'create_production_order_items must remain SECURITY INVOKER';
  END IF;

  IF (
    SELECT procedure.prosecdef
    FROM pg_proc AS procedure
    WHERE procedure.oid =
      to_regprocedure(
        'public.decrease_product_lot_quantity(uuid,numeric)'
      )
  ) THEN
    RAISE EXCEPTION
      'decrease_product_lot_quantity must remain SECURITY INVOKER';
  END IF;

  IF NOT (
    SELECT procedure.prosecdef
    FROM pg_proc AS procedure
    WHERE procedure.oid =
      to_regprocedure('public.handle_new_user()')
  ) THEN
    RAISE EXCEPTION 'handle_new_user must remain SECURITY DEFINER';
  END IF;

  IF NOT (
    SELECT procedure.prosecdef
    FROM pg_proc AS procedure
    WHERE procedure.oid =
      to_regprocedure('public.is_admin(uuid)')
  ) THEN
    RAISE EXCEPTION 'is_admin must remain SECURITY DEFINER';
  END IF;
END;
$test$;

DO $test$
DECLARE
  signature text;
  secured_functions constant text[] := ARRAY[
    'public.create_production_order_draft(uuid,numeric,text,uuid)',
    'public.transition_production_order_lifecycle(uuid,text,text,uuid)',
    'public.settle_production_cost(uuid,numeric,numeric,uuid)',
    'public.add_sales_order_item(uuid,uuid,numeric,numeric)',
    'public.confirm_sales_order(uuid)',
    'public.transition_sales_order(uuid,text,text)',
    'public.confirm_picking_item(uuid,text)',
    'public.release_production_output_to_inventory(uuid,text,date,uuid,uuid)',
    'public.release_finished_product_quality_to_inventory(uuid,text,date,uuid,uuid,uuid,text)',
    'public.dispose_finished_product_nonconformance(uuid,text,text,uuid)',
    'public.deliver_sales_order(uuid)',
    'public.add_purchase_order_item(uuid,uuid,numeric,numeric)',
    'public.add_purchase_order_item_with_presentation(uuid,uuid,text,numeric,numeric,numeric)',
    'public.update_purchase_order_item_presentation(uuid,text,numeric,numeric,numeric)',
    'public.delete_purchase_order_item(uuid)',
    'public.update_purchase_order_freight(uuid,numeric)',
    'public.sync_purchase_order_totals()',
    'public.sync_purchase_order_amounts()',
    'public.guard_purchase_order_package_receipt()',
    'public.receive_purchase_order(uuid)',
    'public.register_receivable_payment(uuid,date,numeric,text,text,text)',
    'public.receive_purchase_order_item(uuid,numeric)',
    'public.receive_purchase_order_lot(uuid,numeric,text,date,uuid,uuid)',
    'public.record_quality_inspection(uuid,integer,text,jsonb,jsonb)',
    'public.decide_quality_release(uuid,text,text)',
    'public.record_raw_material_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.decide_raw_material_quality_release(uuid,text,text)',
    'public.record_prepared_ingredient_quality_inspection(uuid,numeric,text,jsonb,jsonb)',
    'public.release_prepared_ingredient_quality_lot(uuid,text,uuid,date,text)',
    'public.retain_prepared_ingredient_for_storage_correction(uuid,text)',
    'public.require_new_quality_release_after_storage_correction()',
    'public.consume_production_material_fefo(uuid,text,uuid)',
    'public.complete_production_yield_to_quarantine(uuid,integer,integer,text,uuid)',
    'public.dispose_production_mass_surplus_as_waste(uuid,text)',
    'public.approve_production_intermediate_overconsumption(uuid,text,uuid)',
    'public.return_production_intermediate_surplus_to_source_lot(uuid,text)',
    'public.record_production_intermediate_surplus_unresolved(uuid,text)',
    'public.start_production_order_with_mass_surplus_reuse(uuid,uuid[],uuid)',
    'public.complete_production_order_with_mass_output(uuid,numeric,uuid)',
    'public.apply_mass_output_quantity_to_product_lot()',
    'public.apply_mass_output_quantity_to_inventory_movement()',
    'public.link_reused_mass_surplus_to_product_lot()'
  ];
BEGIN
  FOREACH signature IN ARRAY secured_functions LOOP
    IF NOT (
      SELECT procedure.prosecdef
      FROM pg_proc AS procedure
      WHERE procedure.oid = to_regprocedure(signature)
    ) THEN
      RAISE EXCEPTION '% must remain SECURITY DEFINER', signature;
    END IF;
  END LOOP;
END;
$test$;

ROLLBACK;
