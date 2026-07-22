# Changelog

## 0.2.1 — 2026-07-22

- Made the repository root the single Godot project root.
- Configured `godot/scenes/Main.tscn` as the main scene.
- Added a lightweight app summary so startup does not parse the full recipe export.
- Excluded backend/data directories from Godot resource importing.
- Verified editor import and main-scene startup with Godot 4.7.

## 0.2.0 — 2026-07-22

- Added a streaming, checkpointed and idempotent importer for the curated ICA TXT format.
- Imported and verified 23,399 unique ICA recipes and 254,755 original ingredient rows.
- Preserved 23,399 low-confidence automatic safety assessments without marking them human-reviewed.
- Normalized all imported 1–5 component scores to the database 0–100 scale.
- Added 23,399 FTS5 rows covering Swedish titles, original ingredients and tags.
- Imported all 20 ranked lists with 92,084 ranked memberships and no count mismatches.
- Added parameterized CLI search by text, safety status, protein, time and ranked list.
- Expanded JSON/CSV exports with ingredients, scores, nutrition provenance and list rankings.
- Added ICA parser/import/search regression tests.

## 0.1.0 — 2026-07-22

- Created Python 3.11+ package and repeatable CLI.
- Added two checksum-protected SQLite migrations covering the required core model, indexes and FTS5.
- Added 13 structured, source-linked pregnancy-safety rules and regression tests.
- Seeded 113 Chinese–English–Swedish ingredient mappings with Swedish supermarket search labels.
- Added 27 household recipe reconstruction records without inventing missing quantities.
- Added JSON/CSV/Markdown/TXT exports and data/source/crawl reports.
- Added Godot 4 project, repository-layer skeleton and required screen placeholders.
