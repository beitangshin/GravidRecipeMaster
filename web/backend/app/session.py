import uuid

from fastapi import Request, Response

from . import config


def get_or_create_session_id(request: Request, response: Response) -> str:
    session_id = request.cookies.get(config.SESSION_COOKIE_NAME)
    if session_id:
        return session_id
    session_id = uuid.uuid4().hex
    response.set_cookie(
        config.SESSION_COOKIE_NAME,
        session_id,
        max_age=60 * 60 * 24 * 365,
        httponly=True,
        samesite="lax",
    )
    return session_id
