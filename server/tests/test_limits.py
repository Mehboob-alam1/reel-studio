from io import BytesIO
from pathlib import Path

from fastapi import UploadFile

from app.cleanup import cleanup_renders
from app.limits import read_and_validate_uploads


def test_rejects_unsupported_type():
    upload = UploadFile(filename="notes.txt", file=BytesIO(b"hello"))
    try:
        read_and_validate_uploads([upload])
        raise AssertionError("expected HTTPException")
    except Exception as error:
        assert getattr(error, "status_code", None) == 400


def test_cleanup_removes_old_renders(tmp_path: Path):
    old = tmp_path / "old.mp4"
    fresh = tmp_path / "fresh.mp4"
    old.write_bytes(b"old")
    fresh.write_bytes(b"fresh")
    old_mtime = old.stat().st_mtime - 90_000
    import os

    os.utime(old, (old_mtime, old_mtime))
    removed = cleanup_renders(tmp_path, max_age_seconds=60)
    assert removed == 1
    assert not old.exists()
    assert fresh.exists()
