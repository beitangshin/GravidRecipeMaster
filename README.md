# Gravid Recipe Master

A resumable Swedish pregnancy-aware recipe data pipeline with a Godot 4 meal-planner front end. The household profile defaults to two adults in Solna, lactose-free dairy, warm fully cooked meals, and practical high-protein/high-iron choices.

This repository is under active construction. The current database contains 23,399 imported ICA recipe records, 113 Chinese–English–Swedish ingredient mappings, 27 honest household recipe reconstruction records, versioned safety rules, exports, reports, and a Godot UI with real SQLite recipe/dictionary/review search. The ICA count is verified against the supplied 2026-07-22 curated sitemap export; the application has not independently reproduced that crawl, and household recipe shells are not yet ready to cook.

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

The Godot desktop UI queries that SQLite database directly through the bundled
Godot-SQLite v4.7 Windows GDExtension. Recipe search is parameterized and runs
against all database rows; JSON exports are only used for the home-page summary.
The search box accepts combined Chinese, English, or Swedish requests, for example
`30分钟内、高纤维、无乳糖、不要洋葱的鸡肉`,
`Pregnancy-safe fish recipes under 30 minutes`, or
`Visa laktosfria ICA-recept med lax`. It translates known
ingredient aliases, filters safety/time/allergen/protein constraints, ranks title
and ingredient matches, and labels any related-result fallback instead of silently
pretending every condition matched.

To run the Godot UI, import/open the repository-root `project.godot` in Godot 4.5+
and press F6 or F5. The configured main scene is `godot/scenes/Main.tscn`.

## DeepSeek recipe assistant

The `AI 助手` screen uses DeepSeek's OpenAI-compatible
[chat-completions tool calling](https://api-docs.deepseek.com/guides/tool_calls/).
The model never receives arbitrary SQL or filesystem access. It can only
call allowlisted functions that search pregnancy-screened recipes, read one recipe's
details, search the ingredient dictionary, and save/remove a user preference.
Multiple tool rounds are allowed, so the assistant can broaden a search, inspect
ingredients and safety modifications, and then make a sourced recommendation.

Configuration is read from process environment variables first, then from the
ignored repository-root `.env` file:

```dotenv
OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY=replace-with-a-current-key
OPEN_CLAUDE_AGENT_DEEPSEEK_BASE_URL=https://api.deepseek.com
OPEN_CLAUDE_AGENT_DEEPSEEK_MODEL=deepseek-chat
```

Visible conversation history and extracted stable preferences are stored in
`user://assistant/state.json`; a JSONL long-term log is stored beside it. The last
60 visible messages plus all saved preferences are sent as context. The UI's
`新会话` action asks for confirmation and then deletes the conversation, preferences,
and assistant log. User messages and the minimum recipe snippets needed for tool
answers are sent to DeepSeek; API keys are never written into the state or log.
Assistant Markdown is rendered as safe Godot BBCode with headings, emphasis,
lists, quotes, code, tables and clickable HTTP(S) links, including bare URLs emitted
without Markdown link syntax. Raw model-supplied BBCode
and local-file URL schemes are escaped.

## Safety boundary

This project is a recipe curation aid, not medical advice. `REVIEW_REQUIRED` is never presented as safe. Official Livsmedelsverket guidance has priority over recipe wording and generic advice. Rules seeded by automation remain `MACHINE_SEEDED` until a human verifies the full official source and records that review.

## Project status

- Phase 1 repository/schema: working baseline.
- Phase 2 household library: 27 reconstruction records created; exact recipes still pending.
- Phase 3 ICA data: 23,399 supplied curated records imported; an independently runnable crawler is not yet implemented.
- Phase 4 safety/scoring: baseline rule engine and scoring formula implemented.
- Phase 5 menu/shopping: schema only.
- Phase 6 Godot: main scene, direct SQLite recipe/dictionary/review search, pagination, source-link opening and a persistent DeepSeek database-tool assistant work; standalone recipe detail, planner and shopping workflows remain pending.

See [TODO.md](TODO.md), [RULES.md](RULES.md), and [reports/progress.txt](reports/progress.txt).
