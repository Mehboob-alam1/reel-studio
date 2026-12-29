from fastapi.testclient import TestClient

from app.main import app
from app.render import _jobs, _lock

client = TestClient(app)


def test_health_says_monitoring_is_off_without_a_dsn(monkeypatch):
    monkeypatch.delenv("SENTRY_DSN", raising=False)
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"
    assert response.json()["monitoring"] == "off"


def test_admin_lists_are_available_when_auth_is_off():
    users = client.get("/admin/users")
    usage = client.get("/admin/usage")
    jobs = client.get("/admin/jobs")
    assert users.status_code == 200
    assert usage.status_code == 200
    assert jobs.status_code == 200
    assert "items" in users.json()
    assert "items" in usage.json()
    assert "items" in jobs.json()


def test_admin_failed_jobs_include_in_memory_failures():
    job_id = "failed-ops-job"
    with _lock:
        _jobs[job_id] = {
            "id": job_id,
            "status": "failed",
            "progress": 0,
            "url": None,
            "error": "render failed",
            "owner": "local-user",
        }
    try:
        response = client.get("/admin/jobs")
        assert response.status_code == 200
        ids = {item["id"] for item in response.json()["items"]}
        assert job_id in ids
    finally:
        with _lock:
            _jobs.pop(job_id, None)


def test_admin_routes_require_a_token_when_auth_is_on(monkeypatch):
    monkeypatch.setenv("REEL_AUTH_REQUIRED", "1")
    response = client.get("/admin/users")
    assert response.status_code == 401
