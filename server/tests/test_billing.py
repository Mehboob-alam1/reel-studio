import hashlib
import hmac
import time

from fastapi.testclient import TestClient

from app.billing import (
    charge_credits,
    handle_paddle_event,
    refund_job,
    reset_memory,
    verify_paddle_signature,
)
from app.main import app

client = TestClient(app)


def setup_function():
    reset_memory()


def _sign(secret: str, body: bytes, ts: int | None = None) -> str:
    stamp = int(time.time()) if ts is None else ts
    digest = hmac.new(
        secret.encode(),
        f"{stamp}:".encode() + body,
        hashlib.sha256,
    ).hexdigest()
    return f"ts={stamp};h1={digest}"


def test_plans_leave_credit_limits_unset():
    response = client.get("/billing/plans")
    assert response.status_code == 200
    body = response.json()
    assert {item["id"] for item in body["items"]} == {"free", "paid"}
    assert all(item["monthlyCredits"] is None for item in body["items"])
    assert all(item["limitsSet"] is False for item in body["items"])


def test_billing_status_does_not_invent_credits():
    response = client.get("/billing/me")
    assert response.status_code == 200
    body = response.json()
    assert body["credits"] is None
    assert body["limitsSet"] is False


def test_paddle_signature_rejects_tampering_and_old_timestamps():
    body = b'{"event_id":"evt_1"}'
    secret = "whsec_test"
    header = _sign(secret, body)
    assert verify_paddle_signature(body, header, secret)
    assert not verify_paddle_signature(b'{"event_id":"evt_2"}', header, secret)
    old = _sign(secret, body, ts=int(time.time()) - 30)
    assert not verify_paddle_signature(body, old, secret)


def test_paddle_webhook_is_idempotent_and_requires_signature(monkeypatch):
    monkeypatch.setenv("PADDLE_WEBHOOK_SECRET", "whsec_test")
    payload = {
        "event_id": "evt_paid_1",
        "event_type": "transaction.completed",
        "data": {
            "customer_id": "ctm_1",
            "custom_data": {"uid": "user-1"},
        },
    }
    import json

    raw = json.dumps(payload).encode()
    bad = client.post("/webhooks/paddle", content=raw, headers={"Paddle-Signature": "ts=1;h1=nope"})
    assert bad.status_code == 401
    header = _sign("whsec_test", raw)
    first = client.post("/webhooks/paddle", content=raw, headers={"Paddle-Signature": header})
    assert first.status_code == 200
    assert first.json()["duplicate"] is False
    second = client.post("/webhooks/paddle", content=raw, headers={"Paddle-Signature": header})
    assert second.status_code == 200
    assert second.json()["duplicate"] is True


def test_revenuecat_webhook_requires_auth_header(monkeypatch):
    monkeypatch.setenv("REVENUECAT_WEBHOOK_AUTH", "Bearer test-secret")
    payload = {
        "event": {
            "id": "rc_1",
            "type": "INITIAL_PURCHASE",
            "app_user_id": "user-2",
        }
    }
    denied = client.post("/webhooks/revenuecat", json=payload)
    assert denied.status_code == 401
    ok = client.post(
        "/webhooks/revenuecat",
        json=payload,
        headers={"Authorization": "Bearer test-secret"},
    )
    assert ok.status_code == 200
    again = client.post(
        "/webhooks/revenuecat",
        json=payload,
        headers={"Authorization": "Bearer test-secret"},
    )
    assert again.json()["duplicate"] is True


def test_failed_job_refunds_only_when_limits_are_set():
    reset_memory()
    from app import billing

    billing._memory_plans["free"] = {
        "id": "free",
        "name": "Free",
        "monthlyCredits": 5,
        "limitsSet": True,
    }
    billing._memory_plans["paid"] = {
        "id": "paid",
        "name": "Paid",
        "monthlyCredits": 20,
        "limitsSet": True,
    }
    billing._memory_billing["user-3"] = {
        "uid": "user-3",
        "planId": "free",
        "credits": 5,
        "limitsSet": True,
    }
    charged = charge_credits("user-3", 2, reason="render", job_id="job-1")
    assert charged["charged"] is True
    assert charged["credits"] == 3
    refunded = refund_job("job-1")
    assert refunded["refunded"] is True
    assert billing._memory_billing["user-3"]["credits"] == 5
    again = refund_job("job-1")
    assert again["refunded"] is False


def test_paddle_event_without_uid_is_rejected():
    try:
        handle_paddle_event(
            {
                "event_id": "evt_missing",
                "event_type": "transaction.completed",
                "data": {},
            }
        )
        raise AssertionError("expected HTTPException")
    except Exception as error:
        assert getattr(error, "status_code", None) == 400
