from pathlib import Path

import boto3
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


def _r2_client():
    return boto3.client(
        "s3",
        endpoint_url=f"https://{config.R2_ACCOUNT_ID}.r2.cloudflarestorage.com",
        aws_access_key_id=config.R2_ACCESS_KEY_ID,
        aws_secret_access_key=config.R2_SECRET_ACCESS_KEY,
        region_name="auto",
    )


def _fetch_db_if_missing(db_path: str, r2_key: str) -> None:
    """Download a read-only sqlite database on first boot if it's not
    already on disk, from a private Cloudflare R2 bucket (S3-compatible API,
    authenticated with an R2 API token) - lets the Docker image ship without
    these files baked in (they're not tracked in git either)."""
    path = Path(db_path)
    if path.is_file():
        return
    if not (config.R2_ACCOUNT_ID and config.R2_ACCESS_KEY_ID and config.R2_SECRET_ACCESS_KEY
            and config.R2_BUCKET and r2_key):
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".download")
    _r2_client().download_file(config.R2_BUCKET, r2_key, str(tmp_path))
    tmp_path.replace(path)


@app.on_event("startup")
def on_startup() -> None:
    _fetch_db_if_missing(config.RECIPE_DB_PATH, config.R2_RECIPE_DB_KEY)
    _fetch_db_if_missing(config.GUIDELINE_DB_PATH, config.R2_GUIDELINE_DB_KEY)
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
