# Data model

SQLite foreign keys and WAL mode are enabled by the connection layer. Ordered migrations live in `migrations/`; an applied migration checksum may not change.

The schema groups data into:

- recipe identity/content: `recipe_sources`, `recipes`, `recipe_ingredients`, `recipe_steps`, `tags`, `recipe_tags`;
- normalization: `ingredients`, `ingredient_aliases`;
- safety and nutrition: `pregnancy_rules`, `recipe_rule_results`, `nutrition_estimates`, `recipe_scores`, `review_queue`;
- store matching: `supermarkets`, `products`, `product_ingredient_matches`;
- planning: core schema placeholders `household_preferences`, `menu_plans`, `menu_plan_items`, `shopping_lists`, `shopping_list_items`, `pantry_items`; the running Godot app persists personal plan/list state in a separate `user://` SQLite database so packaged core data remains immutable;
- crawling: `crawl_jobs`, `crawl_pages`, `recipe_detail_crawls`;
- curated imports and rankings: `import_batches`, `source_recipe_assessments`, `ranked_lists`, `recipe_ranked_lists`;
- operations: `schema_migrations`.

`recipe_search_fts` is an FTS5 projection for Chinese, English and Swedish titles, descriptions, ingredient aliases and tags. A later normalization milestone will implement a deterministic refresh process after recipe ingredient/tag changes.

JSON text columns preserve ordered reasons, modifications, multilingual aliases and source-specific metadata without weakening the relational keys around recipes and ingredients.

All application queries use parameters. Dynamic pantry placeholders are generated only from a counted list; user values remain bound parameters. Basic FTS/filter queries are exposed through the `search` CLI command.

The imported ICA safety badge is deliberately split across two layers: `recipes.pregnancy_status` is the normalized status used for filtering, while `source_recipe_assessments` retains the original automatic `YES`, `YES_WITH_MODIFICATION`, or `NO`, its evidence scope and `LOW` confidence. These records are not marked human-reviewed.

`recipe_detail_crawls` is the authoritative per-recipe detail coverage table. A row
is `COMPLETED` only when the public ICA `Recipe` JSON-LD supplied non-empty
ingredients and instructions. `recipe_steps` stores the ordered source steps;
`recipes.servings`, description, dates and image metadata are updated from that
same structured source. The original curated ingredient lines remain intact so
section labels and preparation wording are not lost.
