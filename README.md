# Gravid Recipe Master

A resumable Swedish pregnancy-aware recipe data pipeline with a Godot 4 meal-planner front end. The household profile defaults to two adults in Solna, lactose-free dairy, warm fully cooked meals, and practical high-protein/high-iron choices.

This repository is under active construction. The current milestone provides the schema, versioned safety rules, 113 Chinese–English–Swedish ingredient mappings, 27 honest household recipe reconstruction records, exports, reports, and a Godot UI skeleton. It does **not** yet claim that any ICA coverage is complete or that the household recipe shells are ready to cook.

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
```

The main database is `data/pregnancy_recipe_database.sqlite`. Generated, reviewable interchange files are in `exports/`; operational reports are in `reports/`.

## Safety boundary

This project is a recipe curation aid, not medical advice. `REVIEW_REQUIRED` is never presented as safe. Official Livsmedelsverket guidance has priority over recipe wording and generic advice. Rules seeded by automation remain `MACHINE_SEEDED` until a human verifies the full official source and records that review.

## Project status

- Phase 1 repository/schema: working baseline.
- Phase 2 household library: 27 reconstruction records created; exact recipes still pending.
- Phase 3 ICA crawler: not started.
- Phase 4 safety/scoring: baseline rule engine and scoring formula implemented.
- Phase 5 menu/shopping: schema only.
- Phase 6 Godot: importable UI/data-access skeleton; runtime not tested locally because Godot is not installed.

See [TODO.md](TODO.md), [RULES.md](RULES.md), and [reports/progress.txt](reports/progress.txt).

