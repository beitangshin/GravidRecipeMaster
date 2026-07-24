import uuid

from fastapi import Request, Response

from . import config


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
