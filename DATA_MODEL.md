# Data model

SQLite foreign keys and WAL mode are enabled by the connection layer. Ordered migrations live in `migrations/`; an applied migration checksum may not change.

The schema groups data into:

- recipe identity/content: `recipe_sources`, `recipes`, `recipe_ingredients`, `recipe_steps`, `tags`, `recipe_tags`;
- normalization: `ingredients`, `ingredient_aliases`;
- safety and nutrition: `pregnancy_rules`, `recipe_rule_results`, `nutrition_estimates`, `recipe_scores`, `review_queue`;
- store matching: `supermarkets`, `products`, `product_ingredient_matches`;
- planning: `household_preferences`, `menu_plans`, `menu_plan_items`, `shopping_lists`, `shopping_list_items`, `pantry_items`;
- crawling: `crawl_jobs`, `crawl_pages`;
- operations: `schema_migrations`.

`recipe_search_fts` is an FTS5 projection for Chinese, English and Swedish titles, descriptions, ingredient aliases and tags. A later normalization milestone will implement a deterministic refresh process after recipe ingredient/tag changes.

JSON text columns preserve ordered reasons, modifications, multilingual aliases and source-specific metadata without weakening the relational keys around recipes and ingredients.

All application queries use parameters. Dynamic pantry placeholders are generated only from a counted list; user values remain bound parameters.

