import json

from fastapi import APIRouter, Request, Response
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

from ..rate_limit import check_rate_limit
from ..services import deepseek_agent, guideline_service, recipe_repository
from ..session import require_owner_id

router = APIRouter(prefix="/api/assistant", tags=["assistant"])


def _check_ask_rate_limit(owner_id: str) -> None:
    """Caps how fast/much a single account can call DeepSeek - each call
    costs real money, so this is what stands between a leaked account and
    an open-ended AI bill, not just a UX nicety."""
    check_rate_limit(f"ask-burst:{owner_id}", limit=8, window_seconds=60)
    check_rate_limit(f"ask-hourly:{owner_id}", limit=40, window_seconds=60 * 60)


class AskBody(BaseModel):
    message: str


@router.get("/status")
def status():
    try:
        recipe_repository.search_recipes("", 0, 1)
        database_available = True
    except Exception:
        database_available = False
    return {
        "configured": deepseek_agent.is_configured(),
        "database_available": database_available,
        "guideline_library_available": guideline_service.is_available(),
    }


@router.get("/history")
def get_history(request: Request, response: Response):
    owner_id = require_owner_id(request, response)
    return {"messages": deepseek_agent.history(owner_id)}


@router.post("/ask")
def ask(body: AskBody, request: Request, response: Response):
    owner_id = require_owner_id(request, response)
    _check_ask_rate_limit(owner_id)
    return deepseek_agent.ask(owner_id, body.message)


@router.post("/ask-stream")
def ask_stream(body: AskBody, request: Request, response: Response):
    """SSE endpoint: streams intermediate thinking + tool-call events
    before the final answer, so the frontend can show real-time progress."""
    owner_id = require_owner_id(request, response)
    _check_ask_rate_limit(owner_id)
    return StreamingResponse(
        _sse_events(deepseek_agent.ask_stream(owner_id, body.message)),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


def _sse_events(gen):
    """Wrap generator dicts into SSE ``data: ...`` frames."""
    for event in gen:
        yield f"data: {json.dumps(event, ensure_ascii=False)}\n\n"


@router.post("/new-conversation")
def new_conversation(request: Request, response: Response):
    owner_id = require_owner_id(request, response)
    deepseek_agent.clear_conversation(owner_id)
    return {"ok": True}


@router.get("/recipe-summary/{recipe_id}")
def recipe_summary(recipe_id: int):
    return recipe_repository.recipe_summary(recipe_id)
