# Godot UI

Target: Godot 4.x, GDScript, desktop first. Godot reads the prepared core SQLite
database directly; scraping remains exclusively in the Python backend. JSON is
used only for the lightweight dashboard summary.

The UI must always show safety text and an icon, never color alone. `SAFE_WITH_MODIFICATION` shows the modification inline; `AVOID` is excluded from normal recommendations; `REVIEW_REQUIRED` remains visibly uncertain.

The repository root is the Godot project root. `project.godot` launches
`godot/scenes/Main.tscn`. `SqliteRepository` provides parameterized core recipe
queries. `PlannerRepository` stores personal plans and check-off state in
`user://planner/gravid_recipe_planner.sqlite`, keeping user changes out of the
bundled recipe database.

Recipe search rows, dashboard recommendations and DeepSeek recommendations open a
local detail page with ingredients, servings, ordered instructions and safety
adjustments. Search rows, AI action links and the detail page can all add a recipe
to a chosen day, meal slot and serving count. The weekly planner renders seven days
by breakfast/lunch/dinner and opens a real search-and-replace editor for every cell.
Its one-click action aggregates the selected recipes into a grouped, persistent,
checkable shopping list.

Godot 4.7 project import, main-scene startup, repository, assistant, planner and UI
smoke tests pass. Large generated data directories contain `.gdignore`; the
dashboard loads `exports/app_summary.json` rather than parsing the full recipe
export at startup.
