import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent.parent.parent


def _load_dotenv(path: Path) -> None:
    """Minimal .env loader (no extra dependency) - real env vars always win."""
    if not path.is_file():
        return
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key, value = key.strip(), value.strip().strip('"').strip("'")
        os.environ.setdefault(key, value)


_load_dotenv(Path(__file__).resolve().parent.parent / ".env")

# Read-only source data (the same files the Godot apps read from data/).
RECIPE_DB_PATH = os.environ.get(
    "RECIPE_DB_PATH", str(BASE_DIR / "data" / "pregnancy_recipe_database.sqlite")
)
GUIDELINE_DB_PATH = os.environ.get(
    "GUIDELINE_DB_PATH", str(BASE_DIR / "data" / "guidelines" / "guidelines.sqlite")
)

# If RECIPE_DB_PATH/GUIDELINE_DB_PATH don't exist on startup, download them
# from a private Cloudflare R2 bucket instead of baking them into the Docker
# image - keeps these sqlite files out of git entirely. The account/bucket
# credentials are shared; each file has its own object key. Leave unset for
# local dev, where the files already exist on disk.
R2_ACCOUNT_ID = os.environ.get("R2_ACCOUNT_ID", "")
R2_ACCESS_KEY_ID = os.environ.get("R2_ACCESS_KEY_ID", "")
R2_SECRET_ACCESS_KEY = os.environ.get("R2_SECRET_ACCESS_KEY", "")
R2_BUCKET = os.environ.get("R2_BUCKET", "")
R2_RECIPE_DB_KEY = os.environ.get("R2_RECIPE_DB_KEY", "")
R2_GUIDELINE_DB_KEY = os.environ.get("R2_GUIDELINE_DB_KEY", "")

# Writable per-session app data (favorites, planner, shopping list, search
# history) - never contains anything from other users, one row set keyed by
# session_id.
PLANNER_DB_PATH = os.environ.get(
    "PLANNER_DB_PATH", str(BASE_DIR / "web" / "backend" / "data" / "planner.sqlite")
)

# If all three are set, planner data (users/favorites/planner/etc.) is
# stored in Cloudflare D1 over its HTTP API instead of the local sqlite
# file above - survives container restarts/redeploys, unlike PLANNER_DB_PATH
# on Render's free tier. Leave unset for local dev to keep using sqlite.
D1_ACCOUNT_ID = os.environ.get("D1_ACCOUNT_ID", "")
D1_API_TOKEN = os.environ.get("D1_API_TOKEN", "")
D1_DATABASE_ID = os.environ.get("D1_DATABASE_ID", "")

# DeepSeek credentials - server-side only. Never sent to the client, never
# logged in a response body.
DEEPSEEK_API_KEY = os.environ.get("OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY", "")
DEEPSEEK_BASE_URL = os.environ.get(
    "OPEN_CLAUDE_AGENT_DEEPSEEK_BASE_URL", "https://api.deepseek.com"
)
DEEPSEEK_MODEL = os.environ.get("OPEN_CLAUDE_AGENT_DEEPSEEK_MODEL", "deepseek-v4-pro")

# Comma-separated list of allowed browser origins for CORS.
CORS_ORIGINS = [
    origin.strip()
    for origin in os.environ.get("CORS_ORIGINS", "http://localhost:5173").split(",")
    if origin.strip()
]

SESSION_COOKIE_NAME = "grm_session"

# Set COOKIE_CROSS_ORIGIN=true when the frontend is deployed as a separate
# origin from this backend (e.g. two different Render services) - see
# session.py for why this changes the cookie's SameSite/Secure attributes.
# Leave unset for local dev (frontend origin is proxied to this backend, so
# the browser sees them as same-site).
COOKIE_CROSS_ORIGIN = os.environ.get("COOKIE_CROSS_ORIGIN", "false").lower() in ("1", "true", "yes")
