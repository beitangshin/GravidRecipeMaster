# Gravid Recipe Master

A resumable Swedish pregnancy-aware recipe data pipeline with a Godot 4 meal-planner front end. The household profile defaults to two adults in Solna, lactose-free dairy, warm fully cooked meals, and practical high-protein/high-iron choices.

This repository is under active construction. The current database contains 23,399 imported ICA recipe records, 113 Chinese–English–Swedish ingredient mappings, 27 honest household recipe reconstruction records, versioned safety rules, exports, reports, and a Godot UI skeleton. The ICA count is verified against the supplied 2026-07-22 curated sitemap export; the application has not independently reproduced that crawl, and household recipe shells are not yet ready to cook.

## Quick start

Python 3.11 or newer is required. No third-party Python packages are needed for the current milestone.

```powershell
$env:PYTHONPATH='src'
python -m gravid_recipe_master init
python -m unittest discover -s tests -v
```

Useful commands:

```powershell
python -m gravid_recipe_master migrate
python -m gravid_recipe_master seed
python -m gravid_recipe_master export
python -m gravid_recipe_master check
python -m gravid_recipe_master search lax --status SAFE --max-minutes 30
python -m gravid_recipe_master search nötfärs --list-code 01 --limit 10
```

The main database is `data/pregnancy_recipe_database.sqlite`. Generated, reviewable interchange files are in `exports/`; operational reports are in `reports/`.

To run the Godot UI, import/open the repository-root `project.godot` in Godot 4.x and press F6 or F5. The configured main scene is `godot/scenes/Main.tscn`.

## Safety boundary

This project is a recipe curation aid, not medical advice. `REVIEW_REQUIRED` is never presented as safe. Official Livsmedelsverket guidance has priority over recipe wording and generic advice. Rules seeded by automation remain `MACHINE_SEEDED` until a human verifies the full official source and records that review.

## Project status

- Phase 1 repository/schema: working baseline.
- Phase 2 household library: 27 reconstruction records created; exact recipes still pending.
- Phase 3 ICA data: 23,399 supplied curated records imported; an independently runnable crawler is not yet implemented.
- Phase 4 safety/scoring: baseline rule engine and scoring formula implemented.
- Phase 5 menu/shopping: schema only.
- Phase 6 Godot: root project and main scene configured; project import and headless startup verified with Godot 4.7.

See [TODO.md](TODO.md), [RULES.md](RULES.md), and [reports/progress.txt](reports/progress.txt).
