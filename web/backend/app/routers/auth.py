import uuid

from fastapi import APIRouter, Request, Response
from pydantic import BaseModel

from .. import config
from ..services import planner_repository
from ..session import get_or_create_session_id, set_session_cookie

router = APIRouter(prefix="/api/auth", tags=["auth"])


class CredentialsBody(BaseModel):
    username: str
    password: str


@router.post("/register")
def register(body: CredentialsBody, response: Response):
    result = planner_repository.create_user(body.username, body.password)
    if not result["ok"]:
        response.status_code = 409
        return result
    session_id = planner_repository.create_user_session(result["user_id"])
    set_session_cookie(response, session_id)
    return {"ok": True, "username": result["username"]}


@router.post("/login")
def login(body: CredentialsBody, response: Response):
    user = planner_repository.verify_user(body.username, body.password)
    if user is None:
        response.status_code = 401
        return {"ok": False, "error": "用户名或密码不正确"}
    session_id = planner_repository.create_user_session(user["user_id"])
    set_session_cookie(response, session_id)
    return {"ok": True, "username": user["username"]}


@router.post("/logout")
def logout(request: Request, response: Response):
    session_id = request.cookies.get(config.SESSION_COOKIE_NAME)
    if session_id:
        planner_repository.delete_user_session(session_id)
    # Issue a fresh anonymous session directly - can't reuse
    # get_or_create_session_id here since it reads the (now stale) cookie
    # off this same request and would just hand back the old session_id.
    set_session_cookie(response, uuid.uuid4().hex)
    return {"ok": True}


@router.get("/me")
def me(request: Request, response: Response):
    session_id = get_or_create_session_id(request, response)
    user = planner_repository.get_user_for_session(session_id)
    if user is None:
        return {"logged_in": False}
    return {"logged_in": True, "username": user["username"]}
