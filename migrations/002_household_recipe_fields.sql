ALTER TABLE recipes ADD COLUMN household_notes TEXT;
ALTER TABLE recipes ADD COLUMN serving_scaling_json TEXT NOT NULL DEFAULT '{}';

