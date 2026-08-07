import uuid

from fastapi import APIRouter, Request, Response
from pydantic import BaseModel

from .. import config
from ..rate_limit import check_rate_limit
from ..services import planner_repository
from ..session import get_or_create_session_id, set_session_cookie

router = APIRouter(prefix="/api/auth", tags=["auth"])

# Registration is intentionally not exposed over the API - accounts are
# created by the admin from the backend (see web/backend/create_user.py),
# so a leaked/guessed username can't be used to mint new accounts and the
# user base stays limited to people the admin vouched for.


class CredentialsBody(BaseModel):
    username: str
    password: str


@router.post("/login")
def login(body: CredentialsBody, request: Request, response: Response):
    username_key = body.username.strip().lower()
    # Keyed by username (not IP) so brute-forcing a specific account is
    # throttled even when the real client IP isn't reliably known (e.g.
    # behind a proxy that isn't in uvicorn's trusted_hosts list).
    check_rate_limit(f"login:{username_key}", limit=8, window_seconds=15 * 60)
    if request.client:
        check_rate_limit(f"login-ip:{request.client.host}", limit=30, window_seconds=15 * 60)
    user = planner_repository.verify_user(body.username, body.password)
    if user is None:
        # 400, not 401: the frontend's request() helper treats any 401 as
        # "not logged in" (AuthRequiredError) and discards the body, which
        # would swallow this exact message.
        response.status_code = 400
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
