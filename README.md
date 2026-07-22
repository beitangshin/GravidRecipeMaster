# Gravid Recipe Master

A resumable Swedish pregnancy-aware recipe data pipeline with a Godot 4 meal-planner front end. The household profile defaults to two adults in Solna, lactose-free dairy, warm fully cooked meals, and practical high-protein/high-iron choices.

The database contains 23,399 ICA recipes, 254,755 original ingredient lines and
126,006 locally stored ordered cooking instructions. It also contains 113
Chinese–English–Swedish ingredient mappings, 27 honest household recipe
reconstruction records, versioned safety
rules, exports and reports. The Godot UI searches SQLite directly and includes
local recipe details, an editable 7-day meal plan, a generated shopping list and a
DeepSeek assistant whose recommendations can be added to the same weekly plan.
Household recipe shells remain clearly marked as not ready to cook.

The home dashboard loads eight random-looking `SAFE` recipes from local SQLite.
The selection is seeded by the calendar date, so it stays stable during one day,
changes automatically the next day, advances every seven seconds and also supports
manual previous/next navigation.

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
python -m gravid_recipe_master crawl-ica-details --workers 16 --rate 6
python -m gravid_recipe_master search lax --status SAFE --max-minutes 30
python -m gravid_recipe_master search nötfärs --list-code 01 --limit 10
```

The main database is `data/pregnancy_recipe_database.sqlite`. Generated,
reviewable interchange files are in `exports/`; operational reports are in
`reports/`. The ICA detail crawler is resumable: it records per-recipe status,
keeps a local structured cache, retries transient failures and only marks a recipe
complete after both ingredients and cooking instructions have been parsed.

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
DeepSeek does not browse by itself: the model requests an allowlisted function and
the Godot client executes it. Local tools search pregnancy-screened recipes, read
one recipe's details, search the ingredient dictionary, and save/remove a user
preference. The live tools search Bing's RSS results and read public HTTPS pages
returned by that search; arbitrary SQL, filesystem access and arbitrary URL fetches
are not exposed. Multiple tool rounds are allowed, so the assistant can broaden a
database or web search, inspect source pages, and then make a sourced recommendation.

Pregnancy suitability, food-safety, official-guidance and current-information
questions have a hard evidence gate. A final answer is rejected unless the current
turn performed a live search, successfully read at least one result page, and cites
the exact URL it read. Search snippets alone do not count. Claims such as “完全安全”
or “保证安全” are also rejected. This verifies that web research actually happened;
it does not turn the assistant into a medical professional or replace human review.

Configuration is read from process environment variables first, then from the
ignored repository-root `.env` file:

```dotenv
OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY=replace-with-a-current-key
OPEN_CLAUDE_AGENT_DEEPSEEK_BASE_URL=https://api.deepseek.com
OPEN_CLAUDE_AGENT_DEEPSEEK_MODEL=deepseek-chat
OPEN_CLAUDE_AGENT_ENABLE_WEB_SEARCH=true
```

Visible conversation history and extracted stable preferences are stored in
`user://assistant/state.json`; a JSONL long-term log is stored beside it. The last
60 visible messages plus all saved preferences are sent as context. The UI's
`新会话` action asks for confirmation and then deletes the conversation, preferences,
and assistant log. User messages and the minimum recipe snippets needed for tool
answers are sent to DeepSeek; web-search terms are sent to Bing and selected public
pages are fetched by the local client. API keys and fetched page bodies are never
written into assistant state or logs.
Assistant Markdown is rendered as safe Godot BBCode with headings, emphasis,
lists, quotes, code, tables and clickable HTTP(S) links, including bare URLs emitted
without Markdown link syntax. Raw model-supplied BBCode
and local-file URL schemes are escaped.

## Safety boundary

This project is a recipe curation aid, not medical advice. `REVIEW_REQUIRED` is never presented as safe. Official Livsmedelsverket guidance has priority over recipe wording and generic advice. Rules seeded by automation remain `MACHINE_SEEDED` until a human verifies the full official source and records that review.

## Project status

- Phase 1 repository/schema: working baseline.
- Phase 2 household library: 27 reconstruction records created; exact recipes still pending.
- Phase 3 ICA data: 23,399 curated records plus public ICA ingredient/instruction details imported by a resumable, rate-limited crawler.
- Phase 4 safety/scoring: baseline rule engine and scoring formula implemented.
- Phase 5 menu/shopping: durable personal weekly plans, editable meal slots, serving-aware ingredient aggregation, unit conversion and persistent shopping checkboxes implemented.
- Phase 6 Godot: main scene, direct SQLite search, local full recipe details, editable weekly planner, one-click shopping list and persistent DeepSeek database-tool assistant implemented. Search results and assistant recommendations can be added directly to any meal slot.

See [TODO.md](TODO.md), [RULES.md](RULES.md), and [reports/progress.txt](reports/progress.txt).
