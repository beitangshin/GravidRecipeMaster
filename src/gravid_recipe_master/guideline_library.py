from __future__ import annotations

import hashlib
import gzip
import io
import json
import re
import sqlite3
import urllib.request
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from html import unescape
from html.parser import HTMLParser
from pathlib import Path
from typing import Iterable

from pypdf import PdfReader

from .paths import DATA_DIR, PROJECT_ROOT, REPORT_DIR


GUIDELINE_DIR = DATA_DIR / "guidelines"
DEFAULT_MANIFEST = GUIDELINE_DIR / "sources.json"
DEFAULT_RAW_DIR = GUIDELINE_DIR / "raw"
DEFAULT_GUIDELINE_DATABASE = GUIDELINE_DIR / "guidelines.sqlite"
DEFAULT_LOCK = GUIDELINE_DIR / "manifest.lock.json"
DEFAULT_REPORT = REPORT_DIR / "guideline_library_report.json"
USER_AGENT = "GravidRecipeMaster/1.0 (+private local evidence library)"
TARGET_CHUNK_CHARS = 1600
MAX_CHUNK_CHARS = 2300


@dataclass(frozen=True)
class ExtractedChunk:
    page_start: int | None
    page_end: int | None
    heading: str
    content: str


class _ReadableHTMLParser(HTMLParser):
    _BLOCK_TAGS = {"h1", "h2", "h3", "h4", "p", "li", "td", "th", "blockquote"}
    _IGNORED_TAGS = {"script", "style", "svg", "nav", "footer", "header", "form", "noscript"}

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self._ignored_depth = 0
        self._main_depth = 0
        self._tag_stack: list[str] = []
        self._all_blocks: list[str] = []
        self._main_blocks: list[str] = []
        self._buffer: list[str] = []
        self._active_block = ""

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag = tag.lower()
        self._tag_stack.append(tag)
        if tag in self._IGNORED_TAGS:
            self._ignored_depth += 1
            return
        if tag in {"main", "article"}:
            self._main_depth += 1
        if self._ignored_depth == 0 and tag in self._BLOCK_TAGS:
            self._flush()
            self._active_block = tag

    def handle_endtag(self, tag: str) -> None:
        tag = tag.lower()
        if self._ignored_depth == 0 and tag == self._active_block:
            self._flush()
        if tag in self._IGNORED_TAGS and self._ignored_depth > 0:
            self._ignored_depth -= 1
        elif tag in {"main", "article"} and self._main_depth > 0:
            self._main_depth -= 1
        if self._tag_stack:
            self._tag_stack.pop()

    def handle_data(self, data: str) -> None:
        if self._ignored_depth == 0 and self._active_block:
            cleaned = re.sub(r"\s+", " ", unescape(data)).strip()
            if cleaned:
                self._buffer.append(cleaned)

    def text(self) -> str:
        self._flush()
        selected = self._main_blocks if sum(map(len, self._main_blocks)) >= 400 else self._all_blocks
        return "\n\n".join(selected)

    def _flush(self) -> None:
        if not self._buffer:
            self._active_block = ""
            return
        value = re.sub(r"\s+", " ", " ".join(self._buffer)).strip()
        if value:
            if self._active_block.startswith("h"):
                value = "# " + value
            elif self._active_block == "li":
                value = "- " + value
            self._all_blocks.append(value)
            if self._main_depth > 0:
                self._main_blocks.append(value)
        self._buffer.clear()
        self._active_block = ""


def sync_guidelines(
    manifest_path: Path = DEFAULT_MANIFEST,
    database_path: Path = DEFAULT_GUIDELINE_DATABASE,
    raw_dir: Path = DEFAULT_RAW_DIR,
    *,
    refresh: bool = False,
    timeout: float = 45.0,
) -> dict[str, object]:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    sources = manifest.get("sources", [])
    if not isinstance(sources, list) or not sources:
        raise ValueError("Guideline manifest has no sources")
    raw_dir.mkdir(parents=True, exist_ok=True)
    database_path.parent.mkdir(parents=True, exist_ok=True)
    REPORT_DIR.mkdir(parents=True, exist_ok=True)
    retrieved_at = datetime.now(UTC).replace(microsecond=0)
    documents: list[dict[str, object]] = []
    failures: list[dict[str, str]] = []

    for source_value in sources:
        if not isinstance(source_value, dict):
            continue
        source = source_value.copy()
        source_id = str(source.get("id", "")).strip()
        source_type = str(source.get("source_type", "")).lower()
        if not source_id or source_type not in {"pdf", "html"}:
            failures.append({"id": source_id or "<missing>", "error": "Invalid source definition"})
            continue
        raw_path = raw_dir / f"{source_id}.{source_type}"
        try:
            if refresh or not raw_path.exists() or raw_path.stat().st_size < 100:
                payload, final_url, content_type = _download(str(source["url"]), timeout)
                _validate_payload(payload, source_type, content_type)
                raw_path.write_bytes(payload)
            else:
                payload = raw_path.read_bytes()
                if payload.startswith(b"\x1f\x8b"):
                    payload = gzip.decompress(payload)
                    raw_path.write_bytes(payload)
                final_url = str(source["url"])
                content_type = "application/pdf" if source_type == "pdf" else "text/html"
                _validate_payload(payload, source_type, content_type)
            chunks, page_count, content_chars = _extract_document(payload, source_type)
            if not chunks or content_chars < 200:
                raise ValueError("No meaningful text could be extracted")
            refresh_days = max(1, int(source.get("refresh_days", 30)))
            document = source.copy()
            document.update(
                {
                    "final_url": final_url,
                    "content_type": content_type,
                    "raw_path": _portable_path(raw_path),
                    "byte_size": len(payload),
                    "sha256": hashlib.sha256(payload).hexdigest(),
                    "page_count": page_count,
                    "content_chars": content_chars,
                    "retrieved_at": retrieved_at.isoformat(),
                    "refresh_after": (retrieved_at + timedelta(days=refresh_days)).isoformat(),
                    "chunks": chunks,
                }
            )
            documents.append(document)
        except Exception as exc:  # keep the remaining official sources resumable
            failures.append({"id": source_id, "error": f"{type(exc).__name__}: {exc}"})

    if not documents:
        raise RuntimeError(
            "No guideline documents could be prepared: "
            + json.dumps(failures, ensure_ascii=False)
        )
    _build_database(database_path, documents, retrieved_at)
    lock = {
        "schema_version": 1,
        "generated_at": retrieved_at.isoformat(),
        "database": _portable_path(database_path),
        "document_count": len(documents),
        "chunk_count": sum(len(document["chunks"]) for document in documents),
        "failed_count": len(failures),
        "documents": [_lock_record(document) for document in documents],
        "failures": failures,
    }
    DEFAULT_LOCK.write_text(json.dumps(lock, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    DEFAULT_REPORT.write_text(json.dumps(lock, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return lock


def search_guidelines(database_path: Path, query: str, limit: int = 6) -> list[dict[str, object]]:
    terms = _search_terms(query)
    if not terms:
        return []
    match_query = " OR ".join(f'"{term.replace(chr(34), chr(34) * 2)}"' for term in terms)
    connection = sqlite3.connect(database_path)
    connection.row_factory = sqlite3.Row
    try:
        rows = connection.execute(
            """
            SELECT c.id, c.document_id, c.chunk_index, c.page_start, c.page_end,
                   c.heading, c.citation_key, substr(c.content, 1, 700) AS excerpt,
                   d.title, d.organization, d.jurisdiction, d.language,
                   d.source_url, d.landing_url, d.priority, d.evidence_status,
                   d.refresh_after, bm25(guideline_chunk_fts, 4.0, 2.0, 1.0, 1.0) AS rank
            FROM guideline_chunk_fts
            JOIN guideline_chunks c ON c.id = guideline_chunk_fts.rowid
            JOIN guideline_documents d ON d.id = c.document_id
            WHERE guideline_chunk_fts MATCH ?
            ORDER BY d.priority DESC, rank, c.id
            LIMIT ?
            """,
            (match_query, max(1, min(limit, 20))),
        ).fetchall()
        return [dict(row) for row in rows]
    finally:
        connection.close()


def _download(url: str, timeout: float) -> tuple[bytes, str, str]:
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/pdf,text/html,application/xhtml+xml;q=0.9,*/*;q=0.5",
        },
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        payload = response.read(40 * 1024 * 1024 + 1)
        if len(payload) > 40 * 1024 * 1024:
            raise ValueError("Document exceeds the 40 MiB safety limit")
        if payload.startswith(b"\x1f\x8b"):
            payload = gzip.decompress(payload)
        return payload, response.geturl(), response.headers.get_content_type()


def _validate_payload(payload: bytes, source_type: str, content_type: str) -> None:
    if len(payload) < 100:
        raise ValueError("Downloaded payload is too small")
    if source_type == "pdf" and not payload.lstrip().startswith(b"%PDF"):
        raise ValueError(f"Expected PDF but received {content_type}")
    if source_type == "html" and payload.lstrip().startswith(b"%PDF"):
        raise ValueError("Expected HTML but received PDF")


def _extract_document(payload: bytes, source_type: str) -> tuple[list[ExtractedChunk], int, int]:
    if source_type == "pdf":
        reader = PdfReader(io.BytesIO(payload))
        pages: list[tuple[int | None, str]] = []
        for page_number, page in enumerate(reader.pages, start=1):
            text = _clean_text(page.extract_text() or "")
            if text:
                pages.append((page_number, text))
        chunks = list(_chunk_units(pages))
        return chunks, len(reader.pages), sum(len(text) for _, text in pages)
    parser = _ReadableHTMLParser()
    parser.feed(_decode_html(payload))
    text = _clean_text(parser.text(), preserve_paragraphs=True)
    chunks = list(_chunk_units([(None, text)]))
    return chunks, 0, len(text)


def _decode_html(payload: bytes) -> str:
    prefix = payload[:4096].decode("ascii", errors="ignore")
    match = re.search(r"charset\s*=\s*['\"]?([\w-]+)", prefix, re.IGNORECASE)
    encodings = [match.group(1)] if match else []
    encodings.extend(["utf-8", "windows-1252"])
    for encoding in encodings:
        try:
            return payload.decode(encoding)
        except (LookupError, UnicodeDecodeError):
            continue
    return payload.decode("utf-8", errors="replace")


def _clean_text(value: str, *, preserve_paragraphs: bool = True) -> str:
    value = value.replace("\u00ad", "").replace("\x00", "")
    value = re.sub(r"[\t ]+", " ", value)
    value = re.sub(r" *\n *", "\n", value)
    if preserve_paragraphs:
        value = re.sub(r"\n{3,}", "\n\n", value)
    else:
        value = re.sub(r"\s+", " ", value)
    return value.strip()


def _chunk_units(units: Iterable[tuple[int | None, str]]) -> Iterable[ExtractedChunk]:
    for page_number, text in units:
        paragraphs = [part.strip() for part in re.split(r"\n{2,}", text) if part.strip()]
        if len(paragraphs) <= 1:
            paragraphs = [part.strip() for part in text.splitlines() if part.strip()]
        heading = ""
        current: list[str] = []
        current_length = 0
        for paragraph in paragraphs:
            if paragraph.startswith("# "):
                heading = paragraph[2:].strip()[:240]
            for piece in _split_long_text(paragraph):
                added = len(piece) + (2 if current else 0)
                if current and current_length + added > TARGET_CHUNK_CHARS:
                    content = "\n\n".join(current).strip()
                    if len(content) >= 80:
                        yield ExtractedChunk(page_number, page_number, heading, content)
                    current = []
                    current_length = 0
                current.append(piece)
                current_length += added
        if current:
            content = "\n\n".join(current).strip()
            if len(content) >= 80:
                yield ExtractedChunk(page_number, page_number, heading, content)


def _split_long_text(text: str) -> list[str]:
    if len(text) <= MAX_CHUNK_CHARS:
        return [text]
    sentences = re.split(r"(?<=[.!?。！？])\s+", text)
    pieces: list[str] = []
    current = ""
    for sentence in sentences:
        if len(sentence) > MAX_CHUNK_CHARS:
            if current:
                pieces.append(current)
                current = ""
            pieces.extend(sentence[index : index + MAX_CHUNK_CHARS] for index in range(0, len(sentence), MAX_CHUNK_CHARS))
        elif current and len(current) + len(sentence) + 1 > MAX_CHUNK_CHARS:
            pieces.append(current)
            current = sentence
        else:
            current = f"{current} {sentence}".strip()
    if current:
        pieces.append(current)
    return pieces


def _build_database(database_path: Path, documents: list[dict[str, object]], generated_at: datetime) -> None:
    temporary_path = database_path.with_suffix(database_path.suffix + ".tmp")
    temporary_path.unlink(missing_ok=True)
    connection = sqlite3.connect(temporary_path)
    try:
        connection.executescript(
            """
            PRAGMA journal_mode = DELETE;
            CREATE TABLE library_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE guideline_documents (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                organization TEXT NOT NULL,
                jurisdiction TEXT NOT NULL,
                language TEXT NOT NULL,
                source_type TEXT NOT NULL CHECK(source_type IN ('pdf', 'html')),
                source_url TEXT NOT NULL,
                landing_url TEXT NOT NULL,
                published_date TEXT NOT NULL,
                reviewed_date TEXT NOT NULL,
                priority INTEGER NOT NULL,
                evidence_status TEXT NOT NULL,
                topics TEXT NOT NULL,
                license_note TEXT NOT NULL,
                raw_path TEXT NOT NULL,
                final_url TEXT NOT NULL,
                sha256 TEXT NOT NULL,
                byte_size INTEGER NOT NULL,
                page_count INTEGER NOT NULL,
                content_chars INTEGER NOT NULL,
                retrieved_at TEXT NOT NULL,
                refresh_after TEXT NOT NULL
            );
            CREATE TABLE guideline_chunks (
                id INTEGER PRIMARY KEY,
                document_id TEXT NOT NULL REFERENCES guideline_documents(id) ON DELETE CASCADE,
                chunk_index INTEGER NOT NULL,
                page_start INTEGER,
                page_end INTEGER,
                heading TEXT NOT NULL,
                citation_key TEXT NOT NULL UNIQUE,
                content TEXT NOT NULL,
                UNIQUE(document_id, chunk_index)
            );
            CREATE INDEX idx_guideline_documents_priority ON guideline_documents(priority DESC, id);
            CREATE INDEX idx_guideline_chunks_document ON guideline_chunks(document_id, chunk_index);
            CREATE VIRTUAL TABLE guideline_chunk_fts USING fts5(
                title, organization, topics, content,
                content='guideline_chunks', content_rowid='id',
                tokenize='unicode61 remove_diacritics 2'
            );
            """
        )
        connection.executemany(
            "INSERT INTO library_metadata(key, value) VALUES (?, ?)",
            [("schema_version", "1"), ("generated_at", generated_at.isoformat())],
        )
        for document in documents:
            topics = " ".join(str(value) for value in document.get("topics", []))
            connection.execute(
                """
                INSERT INTO guideline_documents(
                    id, title, organization, jurisdiction, language, source_type,
                    source_url, landing_url, published_date, reviewed_date, priority,
                    evidence_status, topics, license_note, raw_path, final_url, sha256,
                    byte_size, page_count, content_chars, retrieved_at, refresh_after
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    document["id"], document["title"], document["organization"],
                    document["jurisdiction"], document["language"], document["source_type"],
                    document["url"], document.get("landing_url", ""),
                    document.get("published_date", ""), document.get("reviewed_date", ""),
                    int(document["priority"]), document["evidence_status"], topics,
                    document["license_note"], document["raw_path"], document["final_url"],
                    document["sha256"], int(document["byte_size"]), int(document["page_count"]),
                    int(document["content_chars"]), document["retrieved_at"], document["refresh_after"],
                ),
            )
            chunks = document["chunks"]
            if not isinstance(chunks, list):
                continue
            for chunk_index, chunk in enumerate(chunks, start=1):
                location = f"p{chunk.page_start}" if chunk.page_start else "web"
                citation_key = f"【LOCAL:{document['id']}:{location}:c{chunk_index}】"
                cursor = connection.execute(
                    """
                    INSERT INTO guideline_chunks(
                        document_id, chunk_index, page_start, page_end, heading, citation_key, content
                    ) VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        document["id"], chunk_index, chunk.page_start, chunk.page_end,
                        chunk.heading, citation_key, chunk.content,
                    ),
                )
                connection.execute(
                    """
                    INSERT INTO guideline_chunk_fts(rowid, title, organization, topics, content)
                    VALUES (?, ?, ?, ?, ?)
                    """,
                    (cursor.lastrowid, document["title"], document["organization"], topics, chunk.content),
                )
        connection.commit()
        integrity = connection.execute("PRAGMA integrity_check").fetchone()[0]
        if integrity != "ok":
            raise RuntimeError(f"Guideline database integrity check failed: {integrity}")
    finally:
        connection.close()
    temporary_path.replace(database_path)


def _lock_record(document: dict[str, object]) -> dict[str, object]:
    return {
        "id": document["id"],
        "title": document["title"],
        "organization": document["organization"],
        "source_url": document["url"],
        "final_url": document["final_url"],
        "raw_path": document["raw_path"],
        "sha256": document["sha256"],
        "byte_size": document["byte_size"],
        "page_count": document["page_count"],
        "content_chars": document["content_chars"],
        "chunk_count": len(document["chunks"]),
        "retrieved_at": document["retrieved_at"],
        "refresh_after": document["refresh_after"],
        "evidence_status": document["evidence_status"],
    }


def _portable_path(path: Path) -> str:
    try:
        selected = path.resolve().relative_to(PROJECT_ROOT.resolve())
    except ValueError:
        selected = path.resolve()
    return str(selected).replace("\\", "/")


def _search_terms(query: str) -> list[str]:
    normalized = query.lower().strip()
    terms = re.findall(r"[0-9a-zà-öø-ÿ\u4e00-\u9fff][0-9a-zà-öø-ÿ\u4e00-\u9fff_-]*", normalized)
    aliases = {
        "孕妇": ["pregnancy", "pregnant", "gravid"],
        "孕期": ["pregnancy", "pregnant", "gravid"],
        "怀孕": ["pregnancy", "pregnant", "gravid"],
        "营养": ["nutrition", "näring"],
        "食品安全": ["food safety", "livsmedelssäkerhet"],
        "三文鱼": ["salmon", "lax"],
        "熏鱼": ["smoked fish", "rökt fisk"],
        "奶酪": ["cheese", "ost"],
        "补铁": ["iron", "järn"],
        "叶酸": ["folic acid", "folate", "folsyra"],
        "碘": ["iodine", "jod"],
    }
    for marker, expansions in aliases.items():
        if marker in normalized:
            terms.extend(expansions)
    unique: list[str] = []
    for term in terms:
        cleaned = term.strip()
        if len(cleaned) >= 2 and cleaned not in unique:
            unique.append(cleaned)
    return unique[:24]
