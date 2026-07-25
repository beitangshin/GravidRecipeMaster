from pathlib import Path

import httpx
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from . import config
from .routers import assistant, auth, planner, recipes
from .services import planner_repository

app = FastAPI(title="GravidRecipeMaster Web API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=config.CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


def _fetch_recipe_db_if_missing() -> None:
    """Download the read-only recipe database on first boot if it's not
    already on disk. Lets the Docker image ship without the ~200MB sqlite
    file baked in (RECIPE_DB_URL points at object storage instead)."""
    path = Path(config.RECIPE_DB_PATH)
    if path.is_file() or not config.RECIPE_DB_URL:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".download")
    with httpx.stream("GET", config.RECIPE_DB_URL, timeout=120, follow_redirects=True) as resp:
        resp.raise_for_status()
        with tmp_path.open("wb") as f:
            for chunk in resp.iter_bytes():
                f.write(chunk)
    tmp_path.replace(path)


@app.on_event("startup")
def on_startup() -> None:
    _fetch_recipe_db_if_missing()
    planner_repository.ensure_schema()


@app.get("/api/health")
def health():
    return {"ok": True}


app.include_router(recipes.router)
app.include_router(planner.router)
app.include_router(assistant.router)
app.include_router(auth.router)

# Serve the built React SPA (web/frontend/dist), if present, so the whole
# app is a single deployable service with no cross-origin requests in
# production. In local dev, run the Vite dev server separately instead
# (its proxy config forwards /api to this backend).
_FRONTEND_DIST = Path(__file__).resolve().parent.parent.parent / "frontend" / "dist"
if _FRONTEND_DIST.is_dir():
    app.mount("/assets", StaticFiles(directory=_FRONTEND_DIST / "assets"), name="assets")

    @app.get("/{full_path:path}")
    def spa_fallback(full_path: str):
        candidate = _FRONTEND_DIST / full_path
        if full_path and candidate.is_file():
            return FileResponse(candidate)
        return FileResponse(_FRONTEND_DIST / "index.html")
