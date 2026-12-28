from __future__ import annotations

import os

from fastapi import Header, HTTPException

_initialized = False


def auth_required() -> bool:
    return os.getenv("REEL_AUTH_REQUIRED", "1") == "1"


def _ensure_admin() -> None:
    global _initialized
    if _initialized:
        return
    project_id = os.getenv("FIREBASE_PROJECT_ID")
    if not project_id:
        raise HTTPException(503, "Authentication is not configured")
    import firebase_admin
    from firebase_admin import credentials

    if not firebase_admin._apps:
        cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS")
        options = {"projectId": project_id}
        if cred_path:
            firebase_admin.initialize_app(credentials.Certificate(cred_path), options)
        else:
            firebase_admin.initialize_app(options=options)
    _initialized = True


def verify_id_token(token: str) -> str:
    _ensure_admin()
    from firebase_admin import auth

    try:
        decoded = auth.verify_id_token(token)
    except Exception as error:
        raise HTTPException(401, "Invalid or expired sign-in token") from error
    uid = decoded.get("uid")
    if not uid:
        raise HTTPException(401, "Invalid or expired sign-in token")
    return uid


def current_user(authorization: str | None = Header(default=None)) -> str:
    if not auth_required():
        return os.getenv("REEL_TEST_UID", "local-user")
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(401, "Sign in required")
    token = authorization.split(" ", 1)[1].strip()
    if not token:
        raise HTTPException(401, "Sign in required")
    return verify_id_token(token)
