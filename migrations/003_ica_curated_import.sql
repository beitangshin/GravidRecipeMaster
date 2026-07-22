CREATE TABLE import_batches (
    id INTEGER PRIMARY KEY,
    source_id INTEGER NOT NULL REFERENCES recipe_sources(id),
    input_path TEXT NOT NULL,
    content_sha256 TEXT NOT NULL,
    input_size_bytes INTEGER NOT NULL,
    source_generated_at TEXT,
    declared_recipe_count INTEGER,
    parsed_recipe_count INTEGER NOT NULL DEFAULT 0,
    imported_recipe_count INTEGER NOT NULL DEFAULT 0,
    status TEXT NOT NULL CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED')),
    checkpoint_json TEXT NOT NULL DEFAULT '{}',
    warnings_json TEXT NOT NULL DEFAULT '[]',
    started_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    finished_at TEXT,
    UNIQUE(source_id, content_sha256)
);

ALTER TABLE recipes ADD COLUMN import_batch_id INTEGER REFERENCES import_batches(id);

CREATE TABLE source_recipe_assessments (
    id INTEGER PRIMARY KEY,
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    import_batch_id INTEGER NOT NULL REFERENCES import_batches(id),
    assessor TEXT NOT NULL,
    assessment_version TEXT NOT NULL,
    raw_status TEXT NOT NULL,
    normalized_status TEXT NOT NULL
        CHECK (normalized_status IN ('SAFE', 'SAFE_WITH_MODIFICATION', 'AVOID', 'REVIEW_REQUIRED')),
    confidence TEXT NOT NULL CHECK (confidence IN ('HIGH', 'MEDIUM', 'LOW')),
    modification_notes TEXT,
    evidence_scope TEXT NOT NULL,
    details_json TEXT NOT NULL DEFAULT '{}',
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(recipe_id, import_batch_id, assessor)
);

CREATE TABLE ranked_lists (
    id INTEGER PRIMARY KEY,
    list_code TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    expected_count INTEGER,
    source_version TEXT NOT NULL
);

CREATE TABLE recipe_ranked_lists (
    recipe_id INTEGER NOT NULL REFERENCES recipes(id) ON DELETE CASCADE,
    ranked_list_id INTEGER NOT NULL REFERENCES ranked_lists(id) ON DELETE CASCADE,
    rank_position INTEGER,
    PRIMARY KEY (recipe_id, ranked_list_id)
);

CREATE INDEX idx_import_batches_source_status ON import_batches(source_id, status);
CREATE INDEX idx_recipes_import_batch ON recipes(import_batch_id);
CREATE INDEX idx_source_assessments_status ON source_recipe_assessments(raw_status, confidence);
CREATE INDEX idx_ranked_list_items_rank ON recipe_ranked_lists(ranked_list_id, rank_position);
