import uuid

from fastapi import HTTPException, Request, Response

from . import config
from .services import planner_repository


def get_or_create_session_id(request: Request, response: Response) -> str:
    session_id = request.cookies.get(config.SESSION_COOKIE_NAME)
    if session_id:
        return session_id
    session_id = uuid.uuid4().hex
    # Cross-origin deployments (frontend and backend on different Render
    # URLs) need SameSite=None + Secure for the browser to attach this
    # cookie to fetch() calls at all - SameSite=Lax silently drops it on
    # cross-site XHR/fetch (only allows it on top-level navigation).
    # Secure=None-samesite cookies are rejected outright over plain HTTP,
    # so keep Lax/non-secure for local dev (http://localhost).
    if config.COOKIE_CROSS_ORIGIN:
        response.set_cookie(
            config.SESSION_COOKIE_NAME,
            session_id,
            max_age=60 * 60 * 24 * 365,
            httponly=True,
            samesite="none",
            secure=True,
        )
    else:
        response.set_cookie(
            config.SESSION_COOKIE_NAME,
            session_id,
            max_age=60 * 60 * 24 * 365,
            httponly=True,
            samesite="lax",
        )
    return session_id


def set_session_cookie(response: Response, session_id: str) -> None:
    """Overwrite the session cookie with a specific value - used after
    login/register to switch from an anonymous session to a user one."""
    if config.COOKIE_CROSS_ORIGIN:
        response.set_cookie(
            config.SESSION_COOKIE_NAME, session_id, max_age=60 * 60 * 24 * 365,
            httponly=True, samesite="none", secure=True,
        )
    else:
        response.set_cookie(
            config.SESSION_COOKIE_NAME, session_id, max_age=60 * 60 * 24 * 365,
            httponly=True, samesite="lax",
        )


def resolve_owner_id(request: Request, response: Response) -> str:
    """Like get_or_create_session_id, but if the cookie's session_id is
    linked to a logged-in user, returns "user:<id>" instead so all the
    session-scoped data (favorites, planner, etc.) becomes user-scoped
    once someone logs in."""
    session_id = get_or_create_session_id(request, response)
    user = planner_repository.get_user_for_session(session_id)
    return f"user:{user['user_id']}" if user else session_id


def require_owner_id(request: Request, response: Response) -> str:
    """Like resolve_owner_id, but rejects anonymous callers instead of
    falling back to a throwaway session_id. Used for endpoints that write
    personal data (favorites, planner, shopping list, assistant chat) so
    logged-out use never creates orphaned rows with no way back to an
    account."""
    owner_id = resolve_owner_id(request, response)
    if not owner_id.startswith("user:"):
        raise HTTPException(status_code=401, detail="请先登录")
    return owner_id
