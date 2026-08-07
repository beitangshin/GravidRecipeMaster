"""In-memory sliding-window rate limiter. Single-process only (matches the
_SESSION_USER_CACHE pattern in planner_repository.py) - good enough for
this app's scale, would need a shared store (e.g. Redis) behind multiple
backend instances.
"""
import time
from collections import defaultdict

from fastapi import HTTPException

_BUCKETS: dict[str, list[float]] = defaultdict(list)


def check_rate_limit(key: str, limit: int, window_seconds: float) -> None:
    """Raises 429 once `key` has been hit `limit` times within the last
    `window_seconds`; otherwise records this call and lets it through.
    Callers namespace `key` per action (e.g. "login:<username>",
    "ask:<owner_id>") so different endpoints/identities don't share a
    bucket."""
    now = time.monotonic()
    bucket = _BUCKETS[key]
    cutoff = now - window_seconds
    while bucket and bucket[0] < cutoff:
        bucket.pop(0)
    if len(bucket) >= limit:
        raise HTTPException(status_code=429, detail="请求过于频繁，请稍后再试")
    bucket.append(now)
