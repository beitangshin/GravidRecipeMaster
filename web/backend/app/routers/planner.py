from fastapi import APIRouter, Request, Response
from pydantic import BaseModel

from ..services import planner_repository
from ..session import get_or_create_session_id

router = APIRouter(prefix="/api/planner", tags=["planner"])


class SetMealBody(BaseModel):
    week_start: str
    meal_date: str
    meal_slot: str
    recipe_id: int
    servings: float = 2.0


class RemoveMealBody(BaseModel):
    week_start: str
    meal_date: str
    meal_slot: str


@router.get("/week")
def get_week(request: Request, response: Response, week_start: str | None = None):
    session_id = get_or_create_session_id(request, response)
    week_start = week_start or planner_repository.current_week_start()
    return planner_repository.week_plan(session_id, week_start)


@router.post("/meal")
def set_meal(body: SetMealBody, request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    return planner_repository.set_meal(
        session_id, body.week_start, body.meal_date, body.meal_slot, body.recipe_id, body.servings
    )


@router.delete("/meal")
def remove_meal(body: RemoveMealBody, request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    return planner_repository.remove_meal(session_id, body.week_start, body.meal_date, body.meal_slot)


@router.post("/week/{week_start}/clear")
def clear_week(week_start: str, request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    return planner_repository.clear_week(session_id, week_start)


@router.get("/shopping-list")
def get_shopping_list(request: Request, response: Response, week_start: str | None = None):
    session_id = get_or_create_session_id(request, response)
    week_start = week_start or planner_repository.current_week_start()
    return planner_repository.shopping_list(session_id, week_start)


@router.post("/shopping-list/generate")
def generate_shopping_list(request: Request, response: Response, week_start: str | None = None):
    session_id = get_or_create_session_id(request, response)
    week_start = week_start or planner_repository.current_week_start()
    return planner_repository.generate_shopping_list(session_id, week_start)


@router.post("/shopping-list/{item_id}/toggle")
def toggle_shopping_item(item_id: int, checked: bool):
    return planner_repository.toggle_shopping_item(item_id, checked)


@router.get("/favorites")
def list_favorites(request: Request, response: Response, page: int = 0, page_size: int = 20):
    session_id = get_or_create_session_id(request, response)
    return planner_repository.list_favorites(session_id, page, page_size)


@router.post("/favorites/{recipe_id}/toggle")
def toggle_favorite(recipe_id: int, request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    return planner_repository.toggle_favorite(session_id, recipe_id)


@router.get("/favorites/{recipe_id}")
def is_favorite(recipe_id: int, request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    return {"favorite": planner_repository.is_favorite(session_id, recipe_id)}


@router.get("/favorites-status")
def favorites_status(ids: str, request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    recipe_ids = [int(i) for i in ids.split(",") if i.strip().isdigit()]
    return {"favorite_ids": planner_repository.favorite_ids_among(session_id, recipe_ids)}


@router.get("/search-history")
def recent_searches(request: Request, response: Response, limit: int = 8):
    session_id = get_or_create_session_id(request, response)
    return {"queries": planner_repository.recent_searches(session_id, limit)}
