CREATE TABLE recipe_detail_crawls (
    recipe_id INTEGER PRIMARY KEY REFERENCES recipes(id) ON DELETE CASCADE,
    status TEXT NOT NULL CHECK (status IN ('PENDING', 'COMPLETED', 'FAILED')),
    http_status INTEGER,
    ingredient_count INTEGER NOT NULL DEFAULT 0,
    step_count INTEGER NOT NULL DEFAULT 0,
    servings REAL,
    content_hash TEXT,
    cache_path TEXT,
    attempt_count INTEGER NOT NULL DEFAULT 0,
    last_error TEXT,
    fetched_at TEXT,
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_recipe_detail_crawls_status
ON recipe_detail_crawls(status, recipe_id);
