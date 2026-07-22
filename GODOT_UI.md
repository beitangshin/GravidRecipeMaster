# Godot UI

Target: Godot 4.x, GDScript, desktop first. The current project is a data-access and navigation skeleton that reads prepared JSON exports; no scraping code is present.

The UI must always show safety text and an icon, never color alone. `SAFE_WITH_MODIFICATION` shows the modification inline; `AVOID` is excluded from normal recommendations; `REVIEW_REQUIRED` remains visibly uncertain.

The repository root is the Godot project root. `project.godot` launches `godot/scenes/Main.tscn`. The initial data layer is split into `DatabaseService`, `RecipeRepository`, `MenuRepository`, and `ShoppingRepository`. This keeps the JSON baseline replaceable by a SQLite plugin or local API. A maintained Godot 4 SQLite plugin must be selected and its license/export requirements documented before native SQLite packaging.

Required screens are represented by scene skeletons in `godot/scenes/`. Chinese is the intended default UI language while Swedish ingredient and product terms remain visible. Localization resources and mobile-responsive behavior are future milestones.

Godot 4.7 project import and headless main-scene startup pass without parse/runtime errors. Large generated data directories contain `.gdignore`; the dashboard loads `exports/app_summary.json` rather than parsing the 157 MB full recipe export at startup.
