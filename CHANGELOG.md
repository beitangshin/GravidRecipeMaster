# Changelog

## 0.3.0 — 2026-07-22

- Added real DeepSeek tool-driven web research: Bing live search plus public HTTPS page reading, with no arbitrary URL access.
- Added a hard evidence gate for pregnancy-safety, official-guidance and current-information answers: search, successful page read and an exact cited URL are all required before an answer is shown.
- Added visible per-answer web search/page counts, explicit UI privacy disclosure and deterministic plus live end-to-end web regressions.
- Fixed shopping-list checkbox re-entry that could clear the active Tree root while it was rendering.
- Replaced the fixed dashboard recipe with eight date-seeded, pregnancy-screened daily picks, matching source images, seven-second autoplay and manual previous/next controls.
- Added a rate-limited, retryable and resumable ICA recipe-detail crawler with structured gzip caching and per-recipe coverage.
- Completed and audited all 23,399 ICA details: 254,755 ingredient lines, 126,006 ordered steps and zero failed or incomplete records.
- Added local recipe details with servings, complete ingredient lines, ordered source instructions and safety adjustments.
- Added a persistent personal weekly recipe database with seven days and breakfast/lunch/dinner slots.
- Connected search results, dashboard recipes and DeepSeek recommendations to local details and add-to-week actions.
- Added per-slot search/replace/remove editing and serving counts.
- Added one-click, serving-aware shopping-list aggregation with departments, ICA search terms and persisted check-off state.
- Added Python parser/persistence tests plus Godot planner repository and end-to-end UI tests.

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
