import json
import os
import urllib.error
import urllib.request
import uuid

import pytest

AUTH = os.getenv("FIREBASE_AUTH_EMULATOR_HOST", "")
FIRESTORE = os.getenv("FIRESTORE_EMULATOR_HOST", "")
STORAGE = os.getenv("FIREBASE_STORAGE_EMULATOR_HOST", "")
PROJECT = os.getenv("FIREBASE_PROJECT_ID", "demo-reel-studio")

pytestmark = pytest.mark.skipif(
    not (AUTH and FIRESTORE and STORAGE),
    reason="Firebase emulators are not running",
)


def _request(url: str, method: str = "GET", data: bytes | None = None, headers: dict | None = None):
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, error.read()


def _signup(email: str) -> tuple[str, str]:
    status, body = _request(
        f"http://{AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake",
        method="POST",
        data=json.dumps(
            {"email": email, "password": "password123", "returnSecureToken": True}
        ).encode(),
        headers={"Content-Type": "application/json"},
    )
    assert status == 200, body
    payload = json.loads(body)
    return payload["localId"], payload["idToken"]


def _project_body(uid: str, name: str) -> bytes:
    return json.dumps(
        {
            "fields": {
                "ownerId": {"stringValue": uid},
                "name": {"stringValue": name},
                "project": {"mapValue": {"fields": {}}},
                "updatedAt": {"timestampValue": "2026-12-28T00:00:00Z"},
            }
        }
    ).encode()


def test_users_cannot_read_each_others_projects_or_files():
    suffix = uuid.uuid4().hex[:8]
    alice_uid, alice_token = _signup(f"alice-{suffix}@example.com")
    bob_uid, bob_token = _signup(f"bob-{suffix}@example.com")
    project_id = f"proj-{suffix}"
    doc = (
        f"http://{FIRESTORE}/v1/projects/{PROJECT}/databases/(default)/documents/projects/{project_id}"
    )

    status, body = _request(
        doc,
        method="PATCH",
        data=_project_body(alice_uid, "Alice reel"),
        headers={
            "Authorization": f"Bearer {alice_token}",
            "Content-Type": "application/json",
        },
    )
    assert status == 200, body

    status, _ = _request(doc, headers={"Authorization": f"Bearer {alice_token}"})
    assert status == 200

    status, _ = _request(doc, headers={"Authorization": f"Bearer {bob_token}"})
    assert status == 403

    status, _ = _request(doc)
    assert status == 403

    user_doc = (
        f"http://{FIRESTORE}/v1/projects/{PROJECT}/databases/(default)/documents/users/{alice_uid}"
    )
    status, body = _request(
        user_doc,
        method="PATCH",
        data=json.dumps({"fields": {"email": {"stringValue": "alice@example.com"}}}).encode(),
        headers={
            "Authorization": f"Bearer {alice_token}",
            "Content-Type": "application/json",
        },
    )
    assert status == 200, body
    status, _ = _request(user_doc, headers={"Authorization": f"Bearer {bob_token}"})
    assert status == 403

    object_name = f"users/{alice_uid}/projects/{project_id}/clip.mp4"
    status, body = _resumable_upload(object_name, alice_token, b"fake-video-bytes")
    assert status == 200, body

    download = (
        f"http://{STORAGE}/v0/b/{PROJECT}.appspot.com/o/"
        f"{urllib.request.quote(object_name, safe='')}?alt=media"
    )
    status, body = _request(download, headers={"Authorization": f"Firebase {alice_token}"})
    assert status == 200, body
    status, _ = _request(download, headers={"Authorization": f"Firebase {bob_token}"})
    assert status in {403, 401}

    bob_object = f"users/{alice_uid}/stolen.mp4"
    status, _ = _resumable_upload(bob_object, bob_token, b"nope")
    assert status in {403, 401}
    assert bob_uid != alice_uid


def _resumable_upload(object_name: str, token: str, data: bytes) -> tuple[int, bytes]:
    start_url = (
        f"http://{STORAGE}/v0/b/{PROJECT}.appspot.com/o"
        f"?name={urllib.request.quote(object_name, safe='')}"
    )
    req = urllib.request.Request(
        start_url,
        data=json.dumps({"name": object_name, "contentType": "video/mp4"}).encode(),
        method="POST",
        headers={
            "Authorization": f"Firebase {token}",
            "Content-Type": "application/json; charset=utf-8",
            "X-Goog-Upload-Protocol": "resumable",
            "X-Goog-Upload-Command": "start",
            "X-Goog-Upload-Header-Content-Type": "video/mp4",
        },
    )
    try:
        with urllib.request.urlopen(req) as response:
            upload_url = response.headers.get("x-goog-upload-url")
            start_status = response.status
    except urllib.error.HTTPError as error:
        return error.code, error.read()
    if start_status != 200 or not upload_url:
        return start_status, b"missing upload url"
    return _request(
        upload_url,
        method="POST",
        data=data,
        headers={
            "Authorization": f"Firebase {token}",
            "X-Goog-Upload-Command": "upload, finalize",
            "X-Goog-Upload-Offset": "0",
        },
    )


def test_usage_logs_are_owner_read_only():
    import firebase_admin
    from firebase_admin import firestore

    suffix = uuid.uuid4().hex[:8]
    alice_uid, alice_token = _signup(f"alice-usage-{suffix}@example.com")
    _, bob_token = _signup(f"bob-usage-{suffix}@example.com")
    if not firebase_admin._apps:
        from app.create_flow import _emulator_credential

        firebase_admin.initialize_app(
            _emulator_credential(),
            {"projectId": PROJECT},
        )
    event_id = f"usage-{suffix}"
    firestore.client().collection("usage").document(event_id).set(
        {
            "ownerId": alice_uid,
            "kind": "script",
            "provider": "local",
            "estimatedUsd": 0,
        }
    )
    doc = (
        f"http://{FIRESTORE}/v1/projects/{PROJECT}/databases/(default)/documents/usage/{event_id}"
    )
    status, _ = _request(doc, headers={"Authorization": f"Bearer {alice_token}"})
    assert status == 200
    status, _ = _request(doc, headers={"Authorization": f"Bearer {bob_token}"})
    assert status == 403
    status, _ = _request(
        doc,
        method="PATCH",
        data=json.dumps({"fields": {"ownerId": {"stringValue": alice_uid}}}).encode(),
        headers={
            "Authorization": f"Bearer {alice_token}",
            "Content-Type": "application/json",
        },
    )
    assert status == 403
