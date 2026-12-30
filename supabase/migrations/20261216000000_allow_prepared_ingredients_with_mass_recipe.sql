BEGIN;

DROP INDEX IF EXISTS public.recipe_items_one_product_ingredient_per_recipe;

CREATE UNIQUE INDEX recipe_items_one_product_ingredient_per_recipe
  ON public.recipe_items(recipe_id, product_id)
  WHERE product_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.guard_recipe_mass_variety()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  candidate_family_slug text;
  excluded_item_id uuid;
BEGIN
  IF NEW.product_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    excluded_item_id := OLD.id;
  END IF;

  -- Serialize recipe-item changes so concurrent writes cannot add two mass
  -- varieties after each transaction checks the same empty slot.
  PERFORM recipe.id
  FROM public.recipes AS recipe
  WHERE recipe.id IN (NEW.recipe_id, CASE WHEN TG_OP = 'UPDATE' THEN OLD.recipe_id END)
  ORDER BY recipe.id
  FOR UPDATE;

  SELECT family.slug
  INTO candidate_family_slug
  FROM public.products AS product
  LEFT JOIN public.product_families AS family
    ON family.id = product.family_id
  WHERE product.id = NEW.product_id;

  IF candidate_family_slug = 'ingredientes-preparados' THEN
    RETURN NEW;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.recipe_items AS item
    JOIN public.products AS product
      ON product.id = item.product_id
    LEFT JOIN public.product_families AS family
      ON family.id = product.family_id
    WHERE item.recipe_id = NEW.recipe_id
      AND item.product_id IS NOT NULL
      AND item.id IS DISTINCT FROM excluded_item_id
      AND family.slug IS DISTINCT FROM 'ingredientes-preparados'
  ) THEN
    RAISE EXCEPTION 'Cada receta puede usar una sola variedad de masa.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS recipe_mass_variety_guard ON public.recipe_items;
CREATE TRIGGER recipe_mass_variety_guard
BEFORE INSERT OR UPDATE
ON public.recipe_items
FOR EACH ROW
EXECUTE FUNCTION public.guard_recipe_mass_variety();

REVOKE ALL ON FUNCTION public.guard_recipe_mass_variety()
  FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
