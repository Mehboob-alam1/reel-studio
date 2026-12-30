import os

from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_jobs_require_a_token_when_auth_is_on(monkeypatch):
    monkeypatch.setenv("REEL_AUTH_REQUIRED", "1")
    monkeypatch.delenv("FIREBASE_PROJECT_ID", raising=False)
    response = client.post("/jobs", data={"project": "{}"})
    assert response.status_code == 401


def test_railway_json_counts_as_a_service_account(monkeypatch):
    from app.create_flow import service_account_configured

    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    monkeypatch.setenv("FIREBASE_SERVICE_ACCOUNT_JSON", '{"type":"service_account"}')
    assert service_account_configured() is True


def test_invalid_token_is_rejected(monkeypatch):
    monkeypatch.setenv("REEL_AUTH_REQUIRED", "1")
    monkeypatch.setenv("FIREBASE_PROJECT_ID", "demo-reel-studio")
    response = client.get(
        "/jobs/missing",
        headers={"Authorization": "Bearer not-a-real-token"},
    )
    assert response.status_code in {401, 503}
