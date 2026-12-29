from __future__ import annotations

import threading
import time
from pathlib import Path

MAX_AGE_SECONDS = 24 * 60 * 60


def cleanup_renders(directory: Path, max_age_seconds: int = MAX_AGE_SECONDS) -> int:
    if not directory.exists():
        return 0
    cutoff = time.time() - max_age_seconds
    removed = 0
    for path in directory.rglob("*"):
        if not path.is_file():
            continue
        if path.stat().st_mtime < cutoff:
            path.unlink(missing_ok=True)
            removed += 1
    return removed


def start_cleanup_loop(directory: Path, interval_seconds: int = 3600) -> None:
    def loop() -> None:
        while True:
            cleanup_renders(directory)
            time.sleep(interval_seconds)

    thread = threading.Thread(target=loop, daemon=True)
    thread.start()
