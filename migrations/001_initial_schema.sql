PRAGMA foreign_keys = ON;

CREATE TABLE recipe_sources (
    id INTEGER PRIMARY KEY,
    source_code TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    base_url TEXT,
    source_type TEXT NOT NULL CHECK (source_type IN ('PUBLIC_WEB', 'HOUSEHOLD')),
    terms_url TEXT,
    robots_url TEXT,
    active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
    last_verified TEXT
);

CREATE TABLE recipes (
    id INTEGER PRIMARY KEY,
    source_id INTEGER NOT NULL REFERENCES recipe_sources(id),
    source_recipe_id TEXT,
    canonical_url TEXT,
    title_sv TEXT NOT NULL,
    title_en TEXT,
    title_zh TEXT,
    household_aliases_json TEXT NOT NULL DEFAULT '[]',
    description TEXT,
    servings REAL,
    prep_minutes INTEGER CHECK (prep_minutes IS NULL OR prep_minutes >= 0),
    cook_minutes INTEGER CHECK (cook_minutes IS NULL OR cook_minutes >= 0),
    total_minutes INTEGER CHECK (total_minutes IS NULL OR total_minutes >= 0),
    difficulty TEXT,
    cuisine TEXT,
    meal_type TEXT,
    source_tags_json TEXT NOT NULL DEFAULT '[]',
    main_protein TEXT,
    secondary_proteins_json TEXT NOT NULL DEFAULT '[]',
    seafood_type TEXT,
    carbohydrate_type TEXT,
    vegetable_groups_json TEXT NOT NULL DEFAULT '[]',
    contains_dairy INTEGER NOT NULL DEFAULT 0 CHECK (contains_dairy IN (0, 1)),
    contains_lactose INTEGER NOT NULL DEFAULT 0 CHECK (contains_lactose IN (0, 1)),
    contains_gluten INTEGER NOT NULL DEFAULT 0 CHECK (contains_gluten IN (0, 1)),
    contains_egg INTEGER NOT NULL DEFAULT 0 CHECK (contains_egg IN (0, 1)),
    contains_nuts INTEGER NOT NULL DEFAULT 0 CHECK (contains_nuts IN (0, 1)),
    contains_alcohol INTEGER NOT NULL DEFAULT 0 CHECK (contains_alcohol IN (0, 1)),
    contains_sprouts INTEGER NOT NULL DEFAULT 0 CHECK (contains_sprouts IN (0, 1)),
    contains_raw_animal_food INTEGER NOT NULL DEFAULT 0 CHECK (contains_raw_animal_food IN (0, 1)),
    contains_cold_smoked_fish INTEGER NOT NULL DEFAULT 0 CHECK (contains_cold_smoked_fish IN (0, 1)),
    contains_cured_fish INTEGER NOT NULL DEFAULT 0 CHECK (contains_cured_fish IN (0, 1)),
    contains_unpasteurized_risk INTEGER NOT NULL DEFAULT 0 CHECK (contains_unpasteurized_risk IN (0, 1)),
    contains_liver INTEGER NOT NULL DEFAULT 0 CHECK (contains_liver IN (0, 1)),
    safety_metadata_json TEXT NOT NULL DEFAULT '{}',
    pregnancy_status TEXT NOT NULL DEFAULT 'REVIEW_REQUIRED'
        CHECK (pregnancy_status IN ('SAFE', 'SAFE_WITH_MODIFICATION', 'AVOID', 'REVIEW_REQUIRED')),
    pregnancy_reasons_json TEXT NOT NULL DEFAULT '[]',
    required_modifications_json TEXT NOT NULL DEFAULT '[]',
    official_rule_ids_json TEXT NOT NULL DEFAULT '[]',
    safety_confidence TEXT NOT NULL DEFAULT 'LOW'
        CHECK (safety_confidence IN ('HIGH', 'MEDIUM', 'LOW')),
    safety_evidence_complete INTEGER NOT NULL DEFAULT 0 CHECK (safety_evidence_complete IN (0, 1)),
    human_reviewed INTEGER NOT NULL DEFAULT 0 CHECK (human_reviewed IN (0, 1)),
    reviewed_at TEXT,
    storage_notes TEXT,
    freezing_notes TEXT,
    reheating_notes TEXT,
    reconstruction_status TEXT NOT NULL DEFAULT 'COMPLETE'
        CHECK (reconstruction_status IN ('COMPLETE', 'NEEDS_RECONSTRUCTION')),
    image_url TEXT,
    published_at TEXT,
    source_updated_at TEXT,
    crawled_at TEXT,
    content_hash TEXT,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(source_id, source_recipe_id),
    UNIQUE(canonical_url)
);

CREATE TABLE ingredients (
    id INTEGER PRIMARY KEY,
    ingredient_id TEXT NOT NULL UNIQUE,
    chinese_simplified TEXT NOT NULL,
    chinese_traditional TEXT,
    english TEXT NOT NULL,
    swedish TEXT NOT NULL,
    supermarket_label_sv TEXT NOT NULL,
    ica_search_term TEXT NOT NULL,
    coop_search_term TEXT,
    willys_search_term TEXT,
    category TEXT NOT NULL,
    common_package_size TEXT,
    storage_type TEXT,
    allergen_flags_json TEXT NOT NULL DEFAULT '[]',
    pregnancy_notes TEXT,
    lactose_free_alternative TEXT,
    substitution_options_json TEXT NOT NULL DEFAULT '[]',
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE ingredient_aliases (
    id INTEGER PRIMARY KEY,
    ingredient_id INTEGER NOT NULL REFERENCES ingredients(id) ON DELETE CASCADE,
    language TEXT NOT NULL CHECK (language IN ('zh-Hans', 'zh-Hant', 'en', 'sv')),
    alias TEXT NOT NULL,
    normalized_alias TEXT NOT NULL,
    UNIQUE(language, normalized_alias)
);

CREATE TABLE recipe_ingredients (
    id INTEGER PRIMARY KEY,
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    ingredient_id INTEGER REFERENCES ingredients(id),
    position INTEGER NOT NULL,
    original_text TEXT NOT NULL,
    quantity REAL,
    unit TEXT,
    optional INTEGER NOT NULL DEFAULT 0 CHECK (optional IN (0, 1)),
    preparation_note TEXT,
    substitute_note TEXT,
    UNIQUE(recipe_id, position)
);

CREATE TABLE recipe_steps (
    id INTEGER PRIMARY KEY,
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    instruction TEXT NOT NULL,
    UNIQUE(recipe_id, position)
);

CREATE TABLE nutrition_estimates (
    recipe_id INTEGER PRIMARY KEY REFERENCES recipes(id) ON DELETE CASCADE,
    energy_kcal REAL,
    protein_g REAL,
    carbohydrate_g REAL,
    fat_g REAL,
    fiber_g REAL,
    iron_mg REAL,
    calcium_mg REAL,
    vitamin_c_mg REAL,
    folate_ug REAL,
    iodine_ug REAL,
    omega3_g REAL,
    sodium_mg REAL,
    estimation_source TEXT,
    estimation_confidence TEXT CHECK (estimation_confidence IN ('HIGH', 'MEDIUM', 'LOW')),
    estimated_at TEXT
);

CREATE TABLE pregnancy_rules (
    id INTEGER PRIMARY KEY,
    rule_id TEXT NOT NULL,
    version INTEGER NOT NULL CHECK (version > 0),
    name TEXT NOT NULL,
    condition_json TEXT NOT NULL,
    outcome TEXT NOT NULL CHECK (outcome IN ('SAFE', 'SAFE_WITH_MODIFICATION', 'AVOID', 'REVIEW_REQUIRED')),
    modification TEXT,
    severity INTEGER NOT NULL CHECK (severity BETWEEN 0 AND 100),
    official_source_url TEXT NOT NULL,
    official_source_summary TEXT NOT NULL,
    valid_from TEXT NOT NULL,
    last_verified TEXT NOT NULL,
    source_last_reviewed TEXT,
    verification_notes TEXT,
    verification_status TEXT NOT NULL DEFAULT 'MACHINE_SEEDED'
        CHECK (verification_status IN ('MACHINE_SEEDED', 'HUMAN_VERIFIED', 'SUPERSEDED')),
    active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
    UNIQUE(rule_id, version)
);

CREATE TABLE recipe_rule_results (
    id INTEGER PRIMARY KEY,
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    pregnancy_rule_id INTEGER NOT NULL REFERENCES pregnancy_rules(id),
    matched INTEGER NOT NULL CHECK (matched IN (0, 1)),
    outcome TEXT NOT NULL,
    explanation TEXT NOT NULL,
    evaluated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(recipe_id, pregnancy_rule_id)
);

CREATE TABLE recipe_scores (
    recipe_id INTEGER PRIMARY KEY REFERENCES recipes(id) ON DELETE CASCADE,
    pregnancy_safety_score REAL CHECK (pregnancy_safety_score BETWEEN 0 AND 100),
    protein_score REAL CHECK (protein_score BETWEEN 0 AND 100),
    iron_score REAL CHECK (iron_score BETWEEN 0 AND 100),
    fiber_score REAL CHECK (fiber_score BETWEEN 0 AND 100),
    constipation_score REAL CHECK (constipation_score BETWEEN 0 AND 100),
    low_bloating_score REAL CHECK (low_bloating_score BETWEEN 0 AND 100),
    omega3_score REAL CHECK (omega3_score BETWEEN 0 AND 100),
    calcium_score REAL CHECK (calcium_score BETWEEN 0 AND 100),
    ease_score REAL CHECK (ease_score BETWEEN 0 AND 100),
    budget_score REAL CHECK (budget_score BETWEEN 0 AND 100),
    meal_prep_score REAL CHECK (meal_prep_score BETWEEN 0 AND 100),
    freezer_score REAL CHECK (freezer_score BETWEEN 0 AND 100),
    household_preference_score REAL CHECK (household_preference_score BETWEEN 0 AND 100),
    overall_score REAL CHECK (overall_score BETWEEN 0 AND 100),
    scoring_version TEXT NOT NULL,
    scored_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE tags (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE recipe_tags (
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (recipe_id, tag_id)
);

CREATE TABLE supermarkets (
    id INTEGER PRIMARY KEY,
    code TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    base_url TEXT
);

CREATE TABLE products (
    id INTEGER PRIMARY KEY,
    supermarket_id INTEGER NOT NULL REFERENCES supermarkets(id),
    external_product_id TEXT,
    product_name TEXT NOT NULL,
    canonical_url TEXT,
    package_quantity REAL,
    package_unit TEXT,
    price_sek REAL,
    store_id TEXT,
    inventory_verified_at TEXT,
    metadata_json TEXT NOT NULL DEFAULT '{}',
    UNIQUE(supermarket_id, external_product_id)
);

CREATE TABLE product_ingredient_matches (
    product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    ingredient_id INTEGER NOT NULL REFERENCES ingredients(id) ON DELETE CASCADE,
    confidence REAL NOT NULL CHECK (confidence BETWEEN 0 AND 1),
    match_type TEXT NOT NULL CHECK (match_type IN ('GENERIC_SEARCH', 'VERIFIED_PRODUCT')),
    PRIMARY KEY (product_id, ingredient_id)
);

CREATE TABLE household_preferences (
    key TEXT PRIMARY KEY,
    value_json TEXT NOT NULL,
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE menu_plans (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    start_date TEXT NOT NULL,
    end_date TEXT NOT NULL,
    adults INTEGER NOT NULL DEFAULT 2 CHECK (adults > 0),
    constraints_json TEXT NOT NULL DEFAULT '{}',
    variety_score REAL,
    estimated_cost_sek REAL,
    generator_version TEXT,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE menu_plan_items (
    id INTEGER PRIMARY KEY,
    menu_plan_id INTEGER NOT NULL REFERENCES menu_plans(id) ON DELETE CASCADE,
    recipe_id INTEGER NOT NULL REFERENCES recipes(id),
    meal_date TEXT NOT NULL,
    meal_slot TEXT NOT NULL,
    servings REAL NOT NULL,
    locked INTEGER NOT NULL DEFAULT 0 CHECK (locked IN (0, 1)),
    leftover_from_item_id INTEGER REFERENCES menu_plan_items(id),
    prep_ahead_note TEXT,
    UNIQUE(menu_plan_id, meal_date, meal_slot)
);

CREATE TABLE shopping_lists (
    id INTEGER PRIMARY KEY,
    menu_plan_id INTEGER REFERENCES menu_plans(id),
    name TEXT NOT NULL,
    store_preference TEXT,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE shopping_list_items (
    id INTEGER PRIMARY KEY,
    shopping_list_id INTEGER NOT NULL REFERENCES shopping_lists(id) ON DELETE CASCADE,
    ingredient_id INTEGER NOT NULL REFERENCES ingredients(id),
    quantity_needed REAL,
    purchase_quantity REAL,
    unit TEXT,
    department TEXT NOT NULL,
    recipe_references_json TEXT NOT NULL DEFAULT '[]',
    search_term TEXT,
    preferred_product_family TEXT,
    lactose_free_required INTEGER NOT NULL DEFAULT 0 CHECK (lactose_free_required IN (0, 1)),
    pregnancy_note TEXT,
    substitution TEXT,
    estimated_price_sek REAL,
    confidence TEXT CHECK (confidence IN ('HIGH', 'MEDIUM', 'LOW')),
    checked INTEGER NOT NULL DEFAULT 0 CHECK (checked IN (0, 1))
);

CREATE TABLE pantry_items (
    ingredient_id INTEGER PRIMARY KEY REFERENCES ingredients(id),
    quantity REAL,
    unit TEXT,
    expires_at TEXT,
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE crawl_jobs (
    id INTEGER PRIMARY KEY,
    source_id INTEGER NOT NULL REFERENCES recipe_sources(id),
    status TEXT NOT NULL CHECK (status IN ('PENDING', 'RUNNING', 'COMPLETED', 'FAILED', 'PAUSED')),
    checkpoint_json TEXT NOT NULL DEFAULT '{}',
    started_at TEXT,
    finished_at TEXT,
    error_count INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE crawl_pages (
    id INTEGER PRIMARY KEY,
    crawl_job_id INTEGER NOT NULL REFERENCES crawl_jobs(id) ON DELETE CASCADE,
    requested_url TEXT NOT NULL,
    canonical_url TEXT,
    http_status INTEGER,
    crawled_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    content_hash TEXT,
    cache_path TEXT,
    error TEXT,
    UNIQUE(crawl_job_id, requested_url)
);

CREATE TABLE review_queue (
    id INTEGER PRIMARY KEY,
    recipe_id INTEGER REFERENCES recipes(id) ON DELETE CASCADE,
    review_type TEXT NOT NULL,
    reason TEXT NOT NULL,
    priority INTEGER NOT NULL DEFAULT 50 CHECK (priority BETWEEN 0 AND 100),
    status TEXT NOT NULL DEFAULT 'OPEN' CHECK (status IN ('OPEN', 'IN_REVIEW', 'RESOLVED')),
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at TEXT
);

CREATE INDEX idx_recipes_titles ON recipes(title_sv, title_en, title_zh);
CREATE INDEX idx_recipes_pregnancy_status ON recipes(pregnancy_status);
CREATE INDEX idx_recipes_main_protein ON recipes(main_protein);
CREATE INDEX idx_recipes_cuisine ON recipes(cuisine);
CREATE INDEX idx_recipes_total_minutes ON recipes(total_minutes);
CREATE INDEX idx_recipes_source_id ON recipes(source_id, source_recipe_id);
CREATE INDEX idx_scores_overall ON recipe_scores(overall_score DESC);
CREATE INDEX idx_scores_iron ON recipe_scores(iron_score DESC);
CREATE INDEX idx_scores_constipation ON recipe_scores(constipation_score DESC);
CREATE INDEX idx_aliases_ingredient ON ingredient_aliases(ingredient_id);
CREATE INDEX idx_recipe_ingredients_ingredient ON recipe_ingredients(ingredient_id);
CREATE INDEX idx_review_queue_status_priority ON review_queue(status, priority DESC);

CREATE VIRTUAL TABLE recipe_search_fts USING fts5(
    recipe_id UNINDEXED,
    title_zh,
    title_en,
    title_sv,
    description,
    ingredient_aliases,
    tags,
    tokenize = 'unicode61 remove_diacritics 2'
);
