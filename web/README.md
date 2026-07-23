# GravidRecipeMaster - Web version

Feature-equivalent web port of the Godot mobile/desktop apps: recipe search,
recipe detail, AI assistant, weekly planner, shopping list, ingredient
dictionary, review queue, favorites, search history.

## Security architecture

Following the "anything that's valuable if extracted stays server-side"
principle:

- **Never sent to the browser**: the DeepSeek API key, the system prompt /
  tool definitions (the prompt-engineering moat), the recipe search
  algorithm's SQL, and other sessions' data.
- **The client only ever sends** `{message}` to `/api/assistant/ask` and
  **only ever receives** `{answer, recommended_recipe_ids}` - never the key,
  never the prompt template, never raw DB rows beyond what a screen needs to
  render.
- **Authorization is anonymous-session-based** (a random ID in an httpOnly
  cookie, no password): every planner/favorites/search-history/assistant
  endpoint reads the session ID from the cookie server-side and only reads or
  writes that session's own rows - the client cannot claim to be a different
  session by editing a request body.
- If you ever add paid tiers: gate the *feature execution* behind a
  server-side entitlement check, never send an `is_paid` boolean to the
  client and let it decide whether to show something.

## Project layout

```
web/
  backend/    FastAPI app - the only thing that touches the DeepSeek key,
              the recipe/guideline SQLite databases, and the prompt template.
  frontend/   React (Vite) SPA - pure UI, talks to the backend over /api/*.
  Dockerfile  Builds the frontend, then runs the backend, which also serves
              the built frontend as static files (one deployable service).
  render.yaml Ready-to-use Render.com Blueprint (see Deploying below).
```

## Local development

Backend:
```bash
cd web/backend
python -m venv venv
./venv/Scripts/python -m pip install -r requirements.txt   # Windows
# ./venv/bin/pip install -r requirements.txt                # macOS/Linux
cp .env.example .env   # fill in OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY
./venv/Scripts/python -m uvicorn app.main:app --reload --port 8000
```

Frontend (separate terminal):
```bash
cd web/frontend
npm install
npm run dev   # http://localhost:5173, proxies /api to :8000 (see vite.config.ts)
```

## Deploying ("外网能访问")

This app needs a real backend process running somewhere - it can't be
exported as a static bundle the way the Godot builds are. I can prepare
everything (this Dockerfile + render.yaml) but **I can't register a hosting
account on your behalf** (that's a restricted action). Two ways to get it
live:

1. **You deploy it** (recommended, ~5 minutes): create a free account at
   [render.com](https://render.com) (GitHub login is fine), New → Blueprint,
   point it at this repo/branch. Render reads `web/render.yaml`
   automatically. When it asks, paste your DeepSeek key into the
   `OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY` environment variable field (marked
   `sync: false` in the blueprint so it's never committed to Git).
2. **You hand me a deploy token** (Render API key, or `railway login`
   token, etc.) after creating the account, and I run the deploy for you
   from here.

**Free-tier caveat**: Render's free web services use an ephemeral
filesystem, so `planner.sqlite` (weekly plans, favorites, search history)
resets on every redeploy/restart - fine for trying it out, not for durable
production data. Move to a paid plan with a persistent disk, or point
`PLANNER_DB_PATH` at a managed Postgres/SQLite-on-a-volume, before relying on
it for real users.

## Known gaps vs. the mobile/desktop apps

- No live web-search fallback for the AI assistant yet (local recipe DB +
  guideline library only) - `web_research_service.gd`'s Bing-backed fallback
  hasn't been ported.
- Shopping list aggregation is simplified: groups by department + ingredient
  name and lists recipe references, but skips the Godot version's
  unit-conversion/quantity-summing logic.
- The "already favorited" star state isn't pre-loaded per row in the Recipes
  list (only updates after you click it this session) - toggling still works
  correctly either way.
