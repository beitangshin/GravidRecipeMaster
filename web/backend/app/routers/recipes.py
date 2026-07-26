import datetime

from fastapi import APIRouter, Request, Response

from ..services import planner_repository, recipe_repository
from ..session import resolve_owner_id

router = APIRouter(prefix="/api/recipes", tags=["recipes"])


@router.get("/search")
def search_recipes(request: Request, response: Response, q: str = "", page: int = 0, page_size: int = 4):
    if q.strip():
        owner_id = resolve_owner_id(request, response)
        if owner_id.startswith("user:"):
            planner_repository.record_search(owner_id, q)
    return recipe_repository.search_recipes(q, page, page_size)


@router.get("/dictionary")
def search_dictionary(q: str = "", page: int = 0, page_size: int = 4):
    return recipe_repository.search_dictionary(q, page, page_size)


@router.get("/review-queue")
def search_review_queue(q: str = "", page: int = 0, page_size: int = 4):
    return recipe_repository.search_review_queue(q, page, page_size)


@router.get("/daily-featured")
def daily_featured(count: int = 8):
    today = datetime.date.today()
    day_seed = today.year * 10000 + today.month * 100 + today.day
    return recipe_repository.daily_featured_recipes(day_seed, count)


@router.get("/{recipe_id}")
def recipe_details(recipe_id: int):
    return recipe_repository.recipe_details(recipe_id)
