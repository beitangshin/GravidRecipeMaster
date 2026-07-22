# Godot UI

Target: Godot 4.x, GDScript, desktop first. The current project is a data-access and navigation skeleton that reads prepared JSON exports; no scraping code is present.

The UI must always show safety text and an icon, never color alone. `SAFE_WITH_MODIFICATION` shows the modification inline; `AVOID` is excluded from normal recommendations; `REVIEW_REQUIRED` remains visibly uncertain.

The initial data layer is split into `DatabaseService`, `RecipeRepository`, `MenuRepository`, and `ShoppingRepository`. This keeps the JSON baseline replaceable by a SQLite plugin or local API. A maintained Godot 4 SQLite plugin must be selected and its license/export requirements documented before native SQLite packaging.

Required screens are represented by scene skeletons in `godot/scenes/`. Chinese is the intended default UI language while Swedish ingredient and product terms remain visible. Localization resources and mobile-responsive behavior are future milestones.

Godot is not installed in the current development environment, so scene import/runtime smoke tests are an explicit blocker in `TODO.md` rather than being reported as passed.

