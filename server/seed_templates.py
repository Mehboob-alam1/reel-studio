"""Write starter templates into the local Firestore emulator."""

from __future__ import annotations

import os
import sys

from app.create_flow import _emulator_credential
from app.templates import STARTER_TEMPLATES, sample_path


def main() -> None:
    project_id = os.getenv("FIREBASE_PROJECT_ID", "demo-reel-studio")
    os.environ.setdefault("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8081")
    import firebase_admin
    from firebase_admin import firestore

    if not firebase_admin._apps:
        firebase_admin.initialize_app(_emulator_credential(), {"projectId": project_id})
    db = firestore.client()
    for item in STARTER_TEMPLATES:
        doc = dict(item)
        doc["enabled"] = True
        doc["sampleReady"] = sample_path(item["id"]).is_file()
        db.collection("templates").document(item["id"]).set(doc)
        print(f"seeded {item['id']}")
    email = os.getenv("REEL_ADMIN_EMAIL", "").strip()
    if email:
        os.environ.setdefault("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9099")
        from firebase_admin import auth

        user = auth.get_user_by_email(email)
        db.collection("users").document(user.uid).set(
            {"email": email, "admin": True},
            merge=True,
        )
        print(f"admin {email}")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(error, file=sys.stderr)
        raise
