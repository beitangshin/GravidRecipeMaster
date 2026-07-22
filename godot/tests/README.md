# Godot tests

Run the Godot smoke tests from the repository root:

```powershell
$godot = "C:\path\to\Godot.exe"
& $godot --headless --path . --script res://godot/tests/sqlite_smoke.gd
& $godot --headless --path . --script res://godot/tests/repository_smoke.gd
& $godot --headless --path . --script res://godot/tests/assistant_agent_smoke.gd
& $godot --headless --path . --script res://godot/tests/guideline_service_smoke.gd
& $godot --headless --path . --script res://godot/tests/web_research_live_smoke.gd
& $godot --headless --path . --script res://godot/tests/markdown_renderer_smoke.gd
& $godot --headless --path . --script res://godot/tests/assistant_ui_smoke.gd
& $godot --headless --path . --script res://godot/tests/planner_workflow_smoke.gd
& $godot --headless --path . --script res://godot/tests/planner_ui_smoke.gd
& $godot --headless --path . --script res://godot/tests/navigation_smoke.gd
```

These tests verify the native SQLite connection, parameterized queries, Chinese,
English, and Swedish intent parsing, arbitrary ingredient exclusion, explicit
related-result fallback, dictionary and review-queue queries, seven-screen
navigation, real result pagination, and combined smart-search rendering in the UI.
The assistant test uses deterministic mocked completion responses: no API key,
network request or usage charge is required. It verifies multi-round database tool
calls, local-guideline-first evidence, live-web fallback, unsupported-authority-claim
blocking, durable history/preferences, secret-memory rejection and manual reset.
The guideline-service test queries the real 18-document local library and verifies
Swedish-source priority, freshness metadata, full chunk reads and stable citations.
The web-research
smoke test performs a real Bing search and reads one public Livsmedelsverket page.
An additional opt-in end-to-end test uses the configured DeepSeek API and may incur
API usage:

```powershell
& $godot --headless --path . --script res://godot/tests/deepseek_web_live_smoke.gd
```

It requires `OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY` and
`OPEN_CLAUDE_AGENT_ENABLE_WEB_SEARCH=true`, then verifies that the model requests
both live tools and cites a page it actually read.
The Markdown test covers headings, emphasis, tables, lists, quotes, code, safe
clickable Markdown and bare HTTP(S) links, trailing punctuation, and escaping of
model-supplied BBCode/local URLs.
The planner tests create an isolated `user://tests` SQLite database and verify
recipe details, add/replace/remove meal slots, seven-day rendering, serving-aware
ingredient aggregation, one-click shopping-list generation and persisted check-off.
