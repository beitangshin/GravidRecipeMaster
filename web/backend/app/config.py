import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent.parent.parent

# Read-only source data (the same files the Godot apps read from data/).
RECIPE_DB_PATH = os.environ.get(
    "RECIPE_DB_PATH", str(BASE_DIR / "data" / "pregnancy_recipe_database.sqlite")
)
GUIDELINE_DB_PATH = os.environ.get(
    "GUIDELINE_DB_PATH", str(BASE_DIR / "data" / "guidelines" / "guidelines.sqlite")
)

# Writable per-session app data (favorites, planner, shopping list, search
# history) - never contains anything from other users, one row set keyed by
# session_id.
PLANNER_DB_PATH = os.environ.get(
    "PLANNER_DB_PATH", str(BASE_DIR / "web" / "backend" / "data" / "planner.sqlite")
)

# DeepSeek credentials - server-side only. Never sent to the client, never
# logged in a response body.
DEEPSEEK_API_KEY = os.environ.get("OPEN_CLAUDE_AGENT_DEEPSEEK_API_KEY", "")
DEEPSEEK_BASE_URL = os.environ.get(
    "OPEN_CLAUDE_AGENT_DEEPSEEK_BASE_URL", "https://api.deepseek.com"
)
DEEPSEEK_MODEL = os.environ.get("OPEN_CLAUDE_AGENT_DEEPSEEK_MODEL", "deepseek-chat")

# Comma-separated list of allowed browser origins for CORS.
CORS_ORIGINS = [
    origin.strip()
    for origin in os.environ.get("CORS_ORIGINS", "http://localhost:5173").split(",")
    if origin.strip()
]

SESSION_COOKIE_NAME = "grm_session"
