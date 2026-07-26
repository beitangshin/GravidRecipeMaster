from fastapi import APIRouter, Request, Response
from pydantic import BaseModel

from ..services import deepseek_agent, guideline_service, recipe_repository
from ..session import require_owner_id

router = APIRouter(prefix="/api/assistant", tags=["assistant"])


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
    return deepseek_agent.ask(owner_id, body.message)


@router.post("/new-conversation")
def new_conversation(request: Request, response: Response):
    owner_id = require_owner_id(request, response)
    deepseek_agent.clear_conversation(owner_id)
    return {"ok": True}


@router.get("/recipe-summary/{recipe_id}")
def recipe_summary(recipe_id: int):
    return recipe_repository.recipe_summary(recipe_id)
