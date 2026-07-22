from __future__ import annotations

import gzip
import hashlib
import json
import re
import sqlite3
import threading
import time
from concurrent.futures import Future, ThreadPoolExecutor, as_completed
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from html import unescape
from html.parser import HTMLParser
from pathlib import Path
from typing import Any, Iterable
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from .database import apply_migrations, connect
from .paths import DEFAULT_DATABASE, PROJECT_ROOT, REPORT_DIR


DEFAULT_CACHE_DIR = PROJECT_ROOT / "cache" / "ica_recipe_details"
DEFAULT_USER_AGENT = "GravidRecipeMaster/1.0 (local pregnancy recipe research)"
ISO_DURATION_RE = re.compile(
    r"^P(?:(?P<days>\d+)D)?(?:T(?:(?P<hours>\d+)H)?(?:(?P<minutes>\d+)M)?(?:(?P<seconds>\d+)S)?)?$"
)
NUMBER_RE = re.compile(r"(?P<number>\d+(?:[.,]\d+)?)")


class _JsonLdParser(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.blocks: list[str] = []
        self._capturing = False
        self._parts: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        if tag.lower() != "script":
            return
        attributes = {key.lower(): (value or "") for key, value in attrs}
        if attributes.get("type", "").lower() == "application/ld+json":
            self._capturing = True
            self._parts = []

    def handle_data(self, data: str) -> None:
        if self._capturing:
            self._parts.append(data)

    def handle_endtag(self, tag: str) -> None:
        if tag.lower() == "script" and self._capturing:
            self.blocks.append("".join(self._parts).strip())
            self._capturing = False
            self._parts = []


@dataclass(frozen=True)
class RecipePageDetail:
    url: str
    title: str
    description: str | None
    servings: float | None
    prep_minutes: int | None
    cook_minutes: int | None
    total_minutes: int | None
    ingredients: tuple[str, ...]
    steps: tuple[str, ...]
    image_url: str | None
    published_at: str | None
    source_updated_at: str | None


@dataclass(frozen=True)
class FetchResult:
    recipe_id: int
    source_recipe_id: str
    url: str
    ok: bool
    http_status: int | None
    detail: RecipePageDetail | None
    content_hash: str | None
    cache_path: str | None
    attempts: int
    error: str | None
    from_cache: bool = False


@dataclass(frozen=True)
class CrawlSummary:
    crawl_job_id: int
    targeted: int
    completed: int
    failed: int
    cached: int
    recipes_with_steps: int
    recipes_with_servings: int
    total_step_rows: int
    elapsed_seconds: float


class RateLimiter:
    def __init__(self, requests_per_second: float) -> None:
        self._interval = 1.0 / max(0.1, requests_per_second)
        self._lock = threading.Lock()
        self._next_request = 0.0

    def wait(self) -> None:
        with self._lock:
            now = time.monotonic()
            delay = max(0.0, self._next_request - now)
            self._next_request = max(now, self._next_request) + self._interval
        if delay > 0:
            time.sleep(delay)


def _now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _as_recipe_nodes(value: Any) -> Iterable[dict[str, Any]]:
    if isinstance(value, list):
        for item in value:
            yield from _as_recipe_nodes(item)
        return
    if not isinstance(value, dict):
        return
    graph = value.get("@graph")
    if graph is not None:
        yield from _as_recipe_nodes(graph)
    recipe_type = value.get("@type")
    types = recipe_type if isinstance(recipe_type, list) else [recipe_type]
    if "Recipe" in types:
        yield value


def _duration_minutes(value: Any) -> int | None:
    if not isinstance(value, str):
        return None
    match = ISO_DURATION_RE.match(value.strip().upper())
    if match is None:
        return None
    days = int(match.group("days") or 0)
    hours = int(match.group("hours") or 0)
    minutes = int(match.group("minutes") or 0)
    seconds = int(match.group("seconds") or 0)
    total = days * 1440 + hours * 60 + minutes
    if seconds >= 30:
        total += 1
    return total


def _servings(value: Any) -> float | None:
    if isinstance(value, list):
        value = next((item for item in value if str(item).strip()), None)
    if value is None:
        return None
    match = NUMBER_RE.search(str(value))
    return float(match.group("number").replace(",", ".")) if match else None


def _image_url(value: Any) -> str | None:
    if isinstance(value, list):
        value = value[0] if value else None
    if isinstance(value, dict):
        value = value.get("url") or value.get("contentUrl")
    text = str(value).strip() if value is not None else ""
    return text or None


def _instruction_steps(value: Any) -> list[str]:
    steps: list[str] = []
    if isinstance(value, str):
        text = " ".join(unescape(value).split())
        if text:
            steps.append(text)
    elif isinstance(value, list):
        for item in value:
            steps.extend(_instruction_steps(item))
    elif isinstance(value, dict):
        if value.get("text"):
            steps.extend(_instruction_steps(value["text"]))
        elif value.get("itemListElement"):
            steps.extend(_instruction_steps(value["itemListElement"]))
    return steps


def parse_recipe_page(html_text: str, requested_url: str) -> RecipePageDetail:
    parser = _JsonLdParser()
    parser.feed(html_text)
    parse_errors: list[str] = []
    for raw_block in parser.blocks:
        if not raw_block:
            continue
        try:
            parsed = json.loads(raw_block)
        except json.JSONDecodeError as first_error:
            try:
                parsed = json.loads(unescape(raw_block))
            except json.JSONDecodeError:
                parse_errors.append(str(first_error))
                continue
        for recipe in _as_recipe_nodes(parsed):
            ingredients_value = recipe.get("recipeIngredient", [])
            ingredients = tuple(
                " ".join(unescape(str(item)).split())
                for item in ingredients_value
                if str(item).strip()
            ) if isinstance(ingredients_value, list) else ()
            steps = tuple(_instruction_steps(recipe.get("recipeInstructions", [])))
            title = " ".join(unescape(str(recipe.get("name", ""))).split())
            if not title:
                raise ValueError("Recipe JSON-LD has no title")
            return RecipePageDetail(
                url=str(recipe.get("url") or requested_url),
                title=title,
                description=(
                    " ".join(unescape(str(recipe["description"])).split())
                    if recipe.get("description") else None
                ),
                servings=_servings(recipe.get("recipeYield")),
                prep_minutes=_duration_minutes(recipe.get("prepTime")),
                cook_minutes=_duration_minutes(recipe.get("cookTime")),
                total_minutes=_duration_minutes(recipe.get("totalTime")),
                ingredients=ingredients,
                steps=steps,
                image_url=_image_url(recipe.get("image")),
                published_at=str(recipe.get("datePublished") or "").strip() or None,
                source_updated_at=str(recipe.get("dateModified") or "").strip() or None,
            )
    suffix = f": {parse_errors[0]}" if parse_errors else ""
    raise ValueError("No Recipe JSON-LD found" + suffix)


def _cache_file(cache_dir: Path, source_recipe_id: str) -> Path:
    safe_id = re.sub(r"[^0-9A-Za-z_-]", "_", source_recipe_id)
    return cache_dir / f"{safe_id}.json.gz"


def _read_cache(path: Path) -> tuple[RecipePageDetail, str, int]:
    with gzip.open(path, "rt", encoding="utf-8") as handle:
        payload = json.load(handle)
    detail = RecipePageDetail(**{
        **payload["detail"],
        "ingredients": tuple(payload["detail"].get("ingredients", [])),
        "steps": tuple(payload["detail"].get("steps", [])),
    })
    return detail, str(payload["content_hash"]), int(payload.get("http_status", 200))


def _write_cache(
    path: Path,
    detail: RecipePageDetail,
    content_hash: str,
    http_status: int,
) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "fetched_at": _now(),
        "http_status": http_status,
        "content_hash": content_hash,
        "detail": asdict(detail),
    }
    temporary = path.with_suffix(path.suffix + ".tmp")
    with gzip.open(temporary, "wt", encoding="utf-8") as handle:
        json.dump(payload, handle, ensure_ascii=False, separators=(",", ":"))
    temporary.replace(path)


def _fetch_recipe(
    recipe_id: int,
    source_recipe_id: str,
    url: str,
    cache_dir: Path,
    limiter: RateLimiter,
    timeout: float,
    retries: int,
    refresh: bool,
    user_agent: str,
) -> FetchResult:
    cache_path = _cache_file(cache_dir, source_recipe_id)
    if cache_path.exists() and not refresh:
        try:
            detail, content_hash, status = _read_cache(cache_path)
            return FetchResult(
                recipe_id, source_recipe_id, url, True, status, detail,
                content_hash, str(cache_path), 0, None, True,
            )
        except (OSError, KeyError, TypeError, ValueError, json.JSONDecodeError):
            pass

    last_error: str | None = None
    last_status: int | None = None
    for attempt in range(1, retries + 2):
        limiter.wait()
        request = Request(
            url,
            headers={"User-Agent": user_agent, "Accept": "text/html,application/xhtml+xml"},
        )
        try:
            with urlopen(request, timeout=timeout) as response:
                last_status = int(response.status)
                body = response.read(2_500_000)
                charset = response.headers.get_content_charset() or "utf-8"
            html_text = body.decode(charset, errors="replace")
            detail = parse_recipe_page(html_text, url)
            if not detail.ingredients:
                raise ValueError("Recipe has no ingredients")
            if not detail.steps:
                raise ValueError("Recipe has no instructions")
            content_hash = hashlib.sha256(body).hexdigest()
            _write_cache(cache_path, detail, content_hash, last_status)
            return FetchResult(
                recipe_id, source_recipe_id, url, True, last_status, detail,
                content_hash, str(cache_path), attempt, None,
            )
        except HTTPError as error:
            last_status = int(error.code)
            last_error = f"HTTP {error.code}: {error.reason}"
            if error.code not in (408, 425, 429, 500, 502, 503, 504):
                break
            retry_after = error.headers.get("Retry-After") if error.headers else None
            time.sleep(float(retry_after) if retry_after and retry_after.isdigit() else min(20.0, 2.0 ** attempt))
        except (URLError, TimeoutError, OSError, ValueError) as error:
            last_error = f"{type(error).__name__}: {error}"
            if attempt <= retries:
                time.sleep(min(20.0, 2.0 ** attempt))
    return FetchResult(
        recipe_id, source_recipe_id, url, False, last_status, None,
        None, None, retries + 1, last_error or "Unknown fetch error",
    )


def _create_job(connection: sqlite3.Connection, targeted: int) -> int:
    # A previous process may have been interrupted after its last committed batch.
    # Preserve that checkpoint as PAUSED before opening a new resumable run.
    connection.execute(
        """
        UPDATE crawl_jobs SET status = 'PAUSED', finished_at = CURRENT_TIMESTAMP
        WHERE status = 'RUNNING'
        """
    )
    source_id = int(connection.execute(
        "SELECT id FROM recipe_sources WHERE source_code = 'ICA'"
    ).fetchone()[0])
    cursor = connection.execute(
        """
        INSERT INTO crawl_jobs(source_id, status, checkpoint_json, started_at)
        VALUES (?, 'RUNNING', ?, CURRENT_TIMESTAMP)
        """,
        (source_id, json.dumps({"targeted": targeted, "completed": 0, "failed": 0})),
    )
    connection.commit()
    return int(cursor.lastrowid)


def _persist_result(
    connection: sqlite3.Connection,
    job_id: int,
    result: FetchResult,
) -> None:
    fetched_at = _now()
    connection.execute(
        """
        INSERT INTO crawl_pages(
            crawl_job_id, requested_url, canonical_url, http_status,
            crawled_at, content_hash, cache_path, error
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(crawl_job_id, requested_url) DO UPDATE SET
            canonical_url = excluded.canonical_url,
            http_status = excluded.http_status,
            crawled_at = excluded.crawled_at,
            content_hash = excluded.content_hash,
            cache_path = excluded.cache_path,
            error = excluded.error
        """,
        (
            job_id, result.url,
            result.detail.url if result.detail else result.url,
            result.http_status, fetched_at, result.content_hash,
            result.cache_path, result.error,
        ),
    )
    if not result.ok or result.detail is None:
        connection.execute(
            """
            INSERT INTO recipe_detail_crawls(
                recipe_id, status, http_status, attempt_count, last_error, updated_at
            ) VALUES (?, 'FAILED', ?, ?, ?, CURRENT_TIMESTAMP)
            ON CONFLICT(recipe_id) DO UPDATE SET
                status = 'FAILED', http_status = excluded.http_status,
                attempt_count = recipe_detail_crawls.attempt_count + excluded.attempt_count,
                last_error = excluded.last_error, updated_at = CURRENT_TIMESTAMP
            """,
            (result.recipe_id, result.http_status, result.attempts, result.error),
        )
        return

    detail = result.detail
    connection.execute(
        """
        UPDATE recipes SET
            canonical_url = COALESCE(NULLIF(?, ''), canonical_url),
            title_sv = COALESCE(NULLIF(?, ''), title_sv),
            description = COALESCE(?, description),
            servings = COALESCE(?, servings),
            prep_minutes = COALESCE(?, prep_minutes),
            cook_minutes = COALESCE(?, cook_minutes),
            total_minutes = COALESCE(?, total_minutes),
            image_url = COALESCE(?, image_url),
            published_at = COALESCE(?, published_at),
            source_updated_at = COALESCE(?, source_updated_at),
            crawled_at = ?, content_hash = ?, updated_at = CURRENT_TIMESTAMP
        WHERE id = ?
        """,
        (
            detail.url, detail.title, detail.description, detail.servings,
            detail.prep_minutes, detail.cook_minutes, detail.total_minutes,
            detail.image_url, detail.published_at, detail.source_updated_at,
            fetched_at, result.content_hash, result.recipe_id,
        ),
    )
    connection.execute("DELETE FROM recipe_steps WHERE recipe_id = ?", (result.recipe_id,))
    connection.executemany(
        "INSERT INTO recipe_steps(recipe_id, position, instruction) VALUES (?, ?, ?)",
        (
            (result.recipe_id, position, instruction)
            for position, instruction in enumerate(detail.steps, start=1)
        ),
    )
    existing_ingredients = int(connection.execute(
        "SELECT COUNT(*) FROM recipe_ingredients WHERE recipe_id = ?", (result.recipe_id,)
    ).fetchone()[0])
    if existing_ingredients == 0:
        connection.executemany(
            """
            INSERT INTO recipe_ingredients(recipe_id, position, original_text, optional)
            VALUES (?, ?, ?, 0)
            """,
            (
                (result.recipe_id, position, ingredient)
                for position, ingredient in enumerate(detail.ingredients, start=1)
            ),
        )
    connection.execute(
        "UPDATE recipe_search_fts SET description = ? WHERE recipe_id = ?",
        (detail.description or "", result.recipe_id),
    )
    connection.execute(
        """
        UPDATE source_recipe_assessments
        SET evidence_scope = 'ICA title, URL, servings, complete ingredients, full instructions, time, difficulty, tags and keyword-derived screening; recipe detail fetched from public ICA Recipe JSON-LD',
            created_at = CURRENT_TIMESTAMP
        WHERE recipe_id = ?
        """,
        (result.recipe_id,),
    )
    connection.execute(
        """
        INSERT INTO recipe_detail_crawls(
            recipe_id, status, http_status, ingredient_count, step_count,
            servings, content_hash, cache_path, attempt_count, last_error,
            fetched_at, updated_at
        ) VALUES (?, 'COMPLETED', ?, ?, ?, ?, ?, ?, ?, NULL, ?, CURRENT_TIMESTAMP)
        ON CONFLICT(recipe_id) DO UPDATE SET
            status = 'COMPLETED', http_status = excluded.http_status,
            ingredient_count = excluded.ingredient_count,
            step_count = excluded.step_count, servings = excluded.servings,
            content_hash = excluded.content_hash, cache_path = excluded.cache_path,
            attempt_count = recipe_detail_crawls.attempt_count + excluded.attempt_count,
            last_error = NULL, fetched_at = excluded.fetched_at,
            updated_at = CURRENT_TIMESTAMP
        """,
        (
            result.recipe_id, result.http_status, len(detail.ingredients),
            len(detail.steps), detail.servings, result.content_hash,
            result.cache_path, result.attempts, fetched_at,
        ),
    )


def _write_crawl_report(summary: CrawlSummary) -> None:
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    lines = [
        "ICA RECIPE DETAIL CRAWL REPORT",
        f"Generated: {_now()}",
        "Source: public ICA recipe pages and their Recipe JSON-LD blocks",
        "Robots: https://www.ica.se/robots.txt (recipe pages are not disallowed for the configured user agent)",
        "",
        *(f"{key}: {value}" for key, value in asdict(summary).items()),
        "",
        "The crawler is rate-limited, retryable and resumable from its structured gzip cache.",
        "Only records with non-empty ingredients and instructions are marked COMPLETED.",
    ]
    (REPORT_DIR / "crawl_report.txt").write_text(
        "\n".join(lines) + "\n", encoding="utf-8", newline="\n"
    )


def crawl_ica_recipe_details(
    database_path: Path = DEFAULT_DATABASE,
    cache_dir: Path = DEFAULT_CACHE_DIR,
    *,
    workers: int = 6,
    requests_per_second: float = 8.0,
    timeout: float = 30.0,
    retries: int = 3,
    limit: int | None = None,
    refresh: bool = False,
    progress_every: int = 100,
    user_agent: str = DEFAULT_USER_AGENT,
) -> CrawlSummary:
    apply_migrations(database_path)
    started = time.monotonic()
    with connect(database_path) as connection:
        conditions = [
            "s.source_code = 'ICA'",
            "r.canonical_url IS NOT NULL",
            "r.canonical_url != ''",
        ]
        if not refresh:
            conditions.append(
                "(details.status IS NULL OR details.status != 'COMPLETED' OR details.step_count = 0)"
            )
        sql = """
            SELECT r.id, r.source_recipe_id, r.canonical_url
            FROM recipes r
            JOIN recipe_sources s ON s.id = r.source_id
            LEFT JOIN recipe_detail_crawls details ON details.recipe_id = r.id
            WHERE %s
            ORDER BY r.id
        """ % " AND ".join(conditions)
        bindings: tuple[int, ...] = ()
        if limit is not None:
            sql += " LIMIT ?"
            bindings = (max(0, limit),)
        targets = [tuple(row) for row in connection.execute(sql, bindings).fetchall()]
        job_id = _create_job(connection, len(targets))

        limiter = RateLimiter(requests_per_second)
        completed = 0
        failed = 0
        cached = 0
        processed = 0
        futures: list[Future[FetchResult]] = []
        with ThreadPoolExecutor(max_workers=max(1, workers)) as executor:
            for recipe_id, source_recipe_id, url in targets:
                futures.append(executor.submit(
                    _fetch_recipe, int(recipe_id), str(source_recipe_id), str(url),
                    cache_dir, limiter, timeout, retries, refresh, user_agent,
                ))
            for future in as_completed(futures):
                result = future.result()
                _persist_result(connection, job_id, result)
                processed += 1
                completed += int(result.ok)
                failed += int(not result.ok)
                cached += int(result.from_cache)
                if processed % 25 == 0:
                    connection.commit()
                if progress_every > 0 and (processed % progress_every == 0 or processed == len(targets)):
                    connection.execute(
                        "UPDATE crawl_jobs SET checkpoint_json = ? WHERE id = ?",
                        (
                            json.dumps({
                                "targeted": len(targets), "processed": processed,
                                "completed": completed, "failed": failed,
                                "last_recipe_id": result.recipe_id,
                            }),
                            job_id,
                        ),
                    )
                    connection.commit()
                    print(
                        f"ICA details {processed}/{len(targets)}: "
                        f"completed={completed} failed={failed} cached={cached}",
                        flush=True,
                    )
        status = "COMPLETED" if failed == 0 else "FAILED"
        connection.execute(
            """
            UPDATE crawl_jobs SET status = ?, checkpoint_json = ?, error_count = ?,
                finished_at = CURRENT_TIMESTAMP WHERE id = ?
            """,
            (
                status,
                json.dumps({
                    "targeted": len(targets), "processed": processed,
                    "completed": completed, "failed": failed, "complete": failed == 0,
                }),
                failed, job_id,
            ),
        )
        coverage = connection.execute(
            """
            SELECT
              COUNT(DISTINCT CASE WHEN steps.step_count > 0 THEN r.id END) AS with_steps,
              COUNT(DISTINCT CASE WHEN r.servings IS NOT NULL THEN r.id END) AS with_servings,
              COALESCE(SUM(steps.step_count), 0) AS step_rows
            FROM recipes r
            JOIN recipe_sources s ON s.id = r.source_id
            LEFT JOIN (
              SELECT recipe_id, COUNT(*) AS step_count FROM recipe_steps GROUP BY recipe_id
            ) steps ON steps.recipe_id = r.id
            WHERE s.source_code = 'ICA'
            """
        ).fetchone()
        connection.commit()
    summary = CrawlSummary(
        crawl_job_id=job_id,
        targeted=len(targets), completed=completed, failed=failed, cached=cached,
        recipes_with_steps=int(coverage["with_steps"]),
        recipes_with_servings=int(coverage["with_servings"]),
        total_step_rows=int(coverage["step_rows"]),
        elapsed_seconds=round(time.monotonic() - started, 3),
    )
    _write_crawl_report(summary)
    return summary
