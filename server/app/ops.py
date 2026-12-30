"""Launch operations: request logs, optional Sentry, and admin reads."""

from __future__ import annotations

import json
import logging
import os
import time

from fastapi import Depends, HTTPException, Request

from .auth import auth_required, current_user
from .create_flow import service_account_configured

log = logging.getLogger("reel")


def init_monitoring() -> None:
    dsn = os.getenv("SENTRY_DSN", "").strip()
    if not dsn:
        log.info("error monitoring off: SENTRY_DSN is not set")
        return
    import sentry_sdk

    sentry_sdk.init(
        dsn=dsn,
        traces_sample_rate=0.0,
        data_collection={
            "user_info": False,
            "http_bodies": [],
            "cookies": False,
            "database_query_data": False,
            "stack_frame_variables": False,
        },
    )
    log.info("error monitoring on")


async def access_log(request: Request, call_next):
    started = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        elapsed_ms = round((time.perf_counter() - started) * 1000)
        log.info(
            json.dumps(
                {
                    "method": request.method,
                    "path": request.url.path,
                    "status": status,
                    "ms": elapsed_ms,
                }
            )
        )


def require_admin(uid: str = Depends(current_user)) -> str:
    if not auth_required():
        return uid
    from firebase_admin import firestore

    from .create_flow import ensure_firebase_app

    try:
        ensure_firebase_app()
        snap = firestore.client().collection("users").document(uid).get()
    except Exception as error:
        raise HTTPException(503, "Admin check needs Firestore") from error
    data = snap.to_dict() or {}
    if data.get("admin") is not True:
        raise HTTPException(403, "Admin only")
    return uid


def _firestore_ready() -> bool:
    return bool(
        (os.getenv("FIRESTORE_EMULATOR_HOST") or service_account_configured())
        and os.getenv("FIREBASE_PROJECT_ID")
    )


def list_users() -> dict:
    if not _firestore_ready():
        return {
            "items": [],
            "note": "User list needs the Firestore emulator or a server service account.",
        }
    from firebase_admin import firestore

    from .create_flow import ensure_firebase_app

    ensure_firebase_app()
    items = []
    for snap in firestore.client().collection("users").limit(100).stream():
        data = snap.to_dict() or {}
        items.append(
            {
                "uid": snap.id,
                "email": data.get("email"),
                "admin": data.get("admin") is True,
            }
        )
    return {"items": items, "note": None}


def _jsonable(value):
    if hasattr(value, "isoformat"):
        return value.isoformat()
    if isinstance(value, dict):
        return {key: _jsonable(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_jsonable(item) for item in value]
    return value


def list_usage() -> dict:
    if _firestore_ready():
        from firebase_admin import firestore

        from .create_flow import ensure_firebase_app

        ensure_firebase_app()
        items = []
        for snap in firestore.client().collection("usage").limit(100).stream():
            data = _jsonable(snap.to_dict() or {})
            data["id"] = snap.id
            items.append(data)
        return {"items": items, "source": "firestore", "note": None}
    from .create_flow import _usage_path

    path = _usage_path()
    if not path.exists():
        return {"items": [], "source": "file", "note": "No usage has been logged yet."}
    items = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        try:
            items.append(json.loads(line))
        except json.JSONDecodeError:
            continue
    return {"items": items[-100:], "source": "file", "note": None}


def list_failed_jobs() -> dict:
    from .render import list_jobs

    items = list_jobs(status="failed")
    stored = []
    if _firestore_ready():
        from firebase_admin import firestore

        from .create_flow import ensure_firebase_app

        ensure_firebase_app()
        for snap in firestore.client().collection("jobs").limit(100).stream():
            data = snap.to_dict() or {}
            if data.get("status") != "failed":
                continue
            stored.append(
                {
                    "id": snap.id,
                    "status": "failed",
                    "error": data.get("error"),
                    "ownerId": data.get("ownerId"),
                    "progress": None,
                }
            )
    seen = {item["id"] for item in items}
    for item in stored:
        if item["id"] not in seen:
            items.append(item)
    return {
        "items": items,
        "note": "In-memory jobs disappear when the API process restarts. Failed jobs are also written to Firestore when it is configured.",
    }
