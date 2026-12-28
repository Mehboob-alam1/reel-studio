from __future__ import annotations

import json
import subprocess
import tempfile
import time
from collections import defaultdict, deque
from pathlib import Path

from fastapi import HTTPException, UploadFile

ALLOWED_SUFFIXES = {
    ".mp4",
    ".mov",
    ".webm",
    ".png",
    ".jpg",
    ".jpeg",
    ".webp",
    ".mp3",
    ".wav",
    ".m4a",
    ".aac",
}
MAX_FILE_BYTES = 200 * 1024 * 1024
MAX_SOURCE_SECONDS = 600
MAX_FILES = 40
MAX_JOBS_PER_HOUR = 30

_hits: dict[str, deque[float]] = defaultdict(deque)


def check_rate_limit(uid: str) -> None:
    now = time.time()
    window = _hits[uid]
    while window and now - window[0] > 3600:
        window.popleft()
    if len(window) >= MAX_JOBS_PER_HOUR:
        raise HTTPException(429, "Too many export jobs. Try again later.")
    window.append(now)


def _probe_duration(path: Path) -> float | None:
    try:
        output = subprocess.run(
            [
                "ffprobe",
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "json",
                str(path),
            ],
            check=True,
            capture_output=True,
            text=True,
            timeout=30,
        ).stdout
    except (subprocess.SubprocessError, FileNotFoundError):
        return None
    data = json.loads(output or "{}")
    duration = data.get("format", {}).get("duration")
    if duration is None:
        return None
    return float(duration)


def read_and_validate_uploads(files: list[UploadFile]) -> list[tuple[str, bytes]]:
    if not files:
        raise HTTPException(400, "Add at least one media file")
    if len(files) > MAX_FILES:
        raise HTTPException(400, f"A project can include at most {MAX_FILES} files")
    blobs: list[tuple[str, bytes]] = []
    for index, upload in enumerate(files):
        name = upload.filename or f"file{index}"
        suffix = Path(name).suffix.lower()
        if suffix not in ALLOWED_SUFFIXES:
            raise HTTPException(400, f"Unsupported file type: {name}")
        data = upload.file.read()
        if not data:
            raise HTTPException(400, f"{name} is empty")
        if len(data) > MAX_FILE_BYTES:
            raise HTTPException(400, f"{name} is larger than 200 MB")
        if suffix in {".png", ".jpg", ".jpeg", ".webp"}:
            blobs.append((name, data))
            continue
        with tempfile.NamedTemporaryFile(suffix=suffix) as tmp:
            tmp.write(data)
            tmp.flush()
            duration = _probe_duration(Path(tmp.name))
        if duration is None:
            raise HTTPException(400, f"Could not read the length of {name}")
        if duration > MAX_SOURCE_SECONDS:
            raise HTTPException(400, f"{name} is longer than 10 minutes")
        blobs.append((name, data))
    return blobs
