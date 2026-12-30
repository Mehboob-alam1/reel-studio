"""Plans, credit ledger, and payment webhooks.

Credit balances change only on the server. Monthly credit limits stay unset
until a complete measured cost-per-video report exists.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import threading
import time
from typing import Any

import httpx
from fastapi import HTTPException

_lock = threading.Lock()
_memory_plans: dict[str, dict] = {}
_memory_billing: dict[str, dict] = {}
_memory_events: dict[str, dict] = {}
_memory_charges: dict[str, dict] = {}

DEFAULT_PLANS = {
    "free": {
        "id": "free",
        "name": "Free",
        "monthlyCredits": None,
        "limitsSet": False,
    },
    "paid": {
        "id": "paid",
        "name": "Paid",
        "monthlyCredits": None,
        "limitsSet": False,
    },
}


def _use_firestore() -> bool:
    from .create_flow import service_account_configured

    return bool(
        os.getenv("FIRESTORE_EMULATOR_HOST") or service_account_configured()
    ) and bool(os.getenv("FIREBASE_PROJECT_ID"))


def _firestore():
    from firebase_admin import firestore

    from .create_flow import ensure_firebase_app

    ensure_firebase_app()
    return firestore.client()


def ensure_plans() -> list[dict]:
    plans = []
    if _use_firestore():
        db = _firestore()
        for plan_id, defaults in DEFAULT_PLANS.items():
            ref = db.collection("plans").document(plan_id)
            snap = ref.get()
            if not snap.exists:
                ref.set(defaults)
                plans.append(dict(defaults))
            else:
                data = snap.to_dict() or {}
                data["id"] = plan_id
                plans.append(data)
        return plans
    with _lock:
        if not _memory_plans:
            _memory_plans.update({key: dict(value) for key, value in DEFAULT_PLANS.items()})
        return [dict(item) for item in _memory_plans.values()]


def _plan(plan_id: str) -> dict:
    for item in ensure_plans():
        if item.get("id") == plan_id:
            return item
    raise HTTPException(404, "Plan not found")


def _billing_doc(uid: str) -> dict:
    if _use_firestore():
        snap = _firestore().collection("billing").document(uid).get()
        if snap.exists:
            data = snap.to_dict() or {}
            data["uid"] = uid
            return data
    else:
        with _lock:
            if uid in _memory_billing:
                return dict(_memory_billing[uid])
    return {
        "uid": uid,
        "planId": "free",
        "credits": None,
        "limitsSet": False,
        "paddleCustomerId": None,
        "paddleSubscriptionId": None,
    }


def _save_billing(uid: str, data: dict) -> None:
    payload = dict(data)
    payload["uid"] = uid
    if _use_firestore():
        _firestore().collection("billing").document(uid).set(payload, merge=True)
        return
    with _lock:
        current = dict(_memory_billing.get(uid) or {})
        current.update(payload)
        _memory_billing[uid] = current


def billing_status(uid: str) -> dict:
    ensure_plans()
    doc = _billing_doc(uid)
    plan = _plan(doc.get("planId") or "free")
    limits_set = bool(plan.get("limitsSet")) and plan.get("monthlyCredits") is not None
    return {
        "planId": plan["id"],
        "planName": plan.get("name") or plan["id"],
        "credits": doc.get("credits") if limits_set else None,
        "monthlyCredits": plan.get("monthlyCredits") if limits_set else None,
        "limitsSet": limits_set,
        "paddleCustomerId": doc.get("paddleCustomerId"),
        "note": None
        if limits_set
        else "Credit limits are not set. See COST_REPORT.md. The server is not deducting credits.",
    }


def list_plans() -> dict:
    items = ensure_plans()
    return {
        "items": [
            {
                "id": item.get("id"),
                "name": item.get("name"),
                "monthlyCredits": item.get("monthlyCredits")
                if item.get("limitsSet")
                else None,
                "limitsSet": bool(item.get("limitsSet"))
                and item.get("monthlyCredits") is not None,
            }
            for item in items
        ],
        "note": "Credit limits are not set until a complete measured cost-per-video report exists.",
    }


def checkout_config(uid: str) -> dict:
    token = os.getenv("PADDLE_CLIENT_TOKEN", "").strip()
    price_id = os.getenv("PADDLE_PRICE_ID", "").strip()
    sandbox = os.getenv("PADDLE_ENV", "sandbox").strip().lower() != "production"
    ready = bool(token and price_id)
    return {
        "provider": "paddle",
        "ready": ready,
        "clientToken": token if ready else None,
        "priceId": price_id if ready else None,
        "sandbox": sandbox,
        "customData": {"uid": uid},
        "note": None
        if ready
        else "Web checkout needs PADDLE_CLIENT_TOKEN and PADDLE_PRICE_ID on the server.",
    }


def portal_url(uid: str) -> dict:
    api_key = os.getenv("PADDLE_API_KEY", "").strip()
    customer_id = _billing_doc(uid).get("paddleCustomerId")
    if not api_key:
        raise HTTPException(503, "Billing portal needs PADDLE_API_KEY on the server")
    if not customer_id:
        raise HTTPException(400, "No Paddle customer is linked to this account yet")
    sandbox = os.getenv("PADDLE_ENV", "sandbox").strip().lower() != "production"
    base = "https://sandbox-api.paddle.com" if sandbox else "https://api.paddle.com"
    try:
        response = httpx.post(
            f"{base}/customers/{customer_id}/portal-sessions",
            headers={"Authorization": f"Bearer {api_key}"},
            timeout=20,
        )
    except httpx.HTTPError as error:
        raise HTTPException(502, "Could not create a billing portal session") from error
    if response.status_code >= 400:
        raise HTTPException(502, "Could not create a billing portal session")
    payload = response.json()
    url = (
        ((payload.get("data") or {}).get("urls") or {}).get("general") or {}
    ).get("overview")
    if not url:
        raise HTTPException(502, "Paddle did not return a portal link")
    return {"url": url}


def verify_paddle_signature(raw: bytes, header: str, secret: str, now: float | None = None) -> bool:
    if not header or not secret:
        return False
    parts = {}
    for item in header.split(";"):
        if "=" not in item:
            continue
        key, value = item.split("=", 1)
        parts[key.strip()] = value.strip()
    timestamp = parts.get("ts")
    signature = parts.get("h1")
    if not timestamp or not signature:
        return False
    try:
        ts = int(timestamp)
    except ValueError:
        return False
    current = time.time() if now is None else now
    if abs(current - ts) > 5:
        return False
    signed = f"{timestamp}:".encode() + raw
    digest = hmac.new(secret.encode(), signed, hashlib.sha256).hexdigest()
    return hmac.compare_digest(digest, signature)


def _event_seen(event_id: str) -> bool:
    if _use_firestore():
        return _firestore().collection("billingEvents").document(event_id).get().exists
    with _lock:
        return event_id in _memory_events


def _mark_event(event_id: str, payload: dict) -> None:
    if _use_firestore():
        _firestore().collection("billingEvents").document(event_id).set(payload)
        return
    with _lock:
        _memory_events[event_id] = payload


def _grant_plan(uid: str, plan_id: str, extra: dict | None = None) -> None:
    plan = _plan(plan_id)
    limits_set = bool(plan.get("limitsSet")) and plan.get("monthlyCredits") is not None
    update = {
        "planId": plan_id,
        "limitsSet": limits_set,
        "credits": plan.get("monthlyCredits") if limits_set else None,
    }
    if extra:
        update.update(extra)
    _save_billing(uid, update)


def handle_paddle_event(payload: dict) -> dict:
    event_id = str(payload.get("event_id") or "")
    if not event_id:
        raise HTTPException(400, "Webhook event_id is required")
    if _event_seen(event_id):
        return {"ok": True, "duplicate": True}
    event_type = str(payload.get("event_type") or "")
    data = payload.get("data") or {}
    custom = data.get("custom_data") or {}
    uid = str(custom.get("uid") or "")
    if event_type in {"transaction.completed", "subscription.created", "subscription.updated"}:
        if not uid:
            raise HTTPException(400, "Paddle custom_data.uid is required")
        extra = {
            "paddleCustomerId": data.get("customer_id"),
            "paddleSubscriptionId": data.get("subscription_id") or data.get("id"),
        }
        status = str(data.get("status") or "")
        if event_type.startswith("subscription.") and status in {"canceled", "paused"}:
            _grant_plan(uid, "free", extra)
        else:
            _grant_plan(uid, "paid", extra)
    elif event_type in {"subscription.canceled"}:
        if not uid:
            raise HTTPException(400, "Paddle custom_data.uid is required")
        _grant_plan(uid, "free")
    _mark_event(event_id, {"provider": "paddle", "eventType": event_type, "uid": uid})
    return {"ok": True, "duplicate": False}


def verify_revenuecat_auth(header: str | None) -> bool:
    expected = os.getenv("REVENUECAT_WEBHOOK_AUTH", "")
    if not expected or not header:
        return False
    return hmac.compare_digest(header, expected)


def handle_revenuecat_event(payload: dict) -> dict:
    event = payload.get("event") or payload
    event_id = str(event.get("id") or "")
    if not event_id:
        raise HTTPException(400, "Webhook event id is required")
    if _event_seen(event_id):
        return {"ok": True, "duplicate": True}
    event_type = str(event.get("type") or "")
    uid = str(event.get("app_user_id") or "")
    if event_type in {"INITIAL_PURCHASE", "RENEWAL", "UNCANCELLATION", "PRODUCT_CHANGE"}:
        if not uid:
            raise HTTPException(400, "RevenueCat app_user_id is required")
        _grant_plan(uid, "paid")
    elif event_type in {"EXPIRATION"}:
        if not uid:
            raise HTTPException(400, "RevenueCat app_user_id is required")
        _grant_plan(uid, "free")
    _mark_event(event_id, {"provider": "revenuecat", "eventType": event_type, "uid": uid})
    return {"ok": True, "duplicate": False}


def charge_credits(uid: str, amount: int, *, reason: str, job_id: str | None = None) -> dict:
    status = billing_status(uid)
    if not status["limitsSet"]:
        return {"charged": False, "credits": None, "note": status["note"]}
    if amount <= 0:
        raise HTTPException(400, "Credit charge must be positive")
    if _use_firestore():
        from firebase_admin import firestore

        db = _firestore()
        ref = db.collection("billing").document(uid)

        @firestore.transactional
        def _run(transaction):
            snap = ref.get(transaction=transaction)
            data = snap.to_dict() or {}
            credits = data.get("credits")
            if credits is None or credits < amount:
                raise HTTPException(402, "Not enough credits")
            transaction.set(ref, {"credits": credits - amount}, merge=True)
            return credits - amount

        remaining = _run(db.transaction())
    else:
        with _lock:
            doc = dict(_memory_billing.get(uid) or _billing_doc(uid))
            credits = doc.get("credits")
            if credits is None or credits < amount:
                raise HTTPException(402, "Not enough credits")
            doc["credits"] = credits - amount
            _memory_billing[uid] = doc
            remaining = doc["credits"]
    if job_id:
        charge = {"uid": uid, "amount": amount, "reason": reason, "refunded": False}
        if _use_firestore():
            _firestore().collection("creditCharges").document(job_id).set(charge)
        else:
            with _lock:
                _memory_charges[job_id] = charge
    return {"charged": True, "credits": remaining}


def refund_job(job_id: str) -> dict:
    if _use_firestore():
        ref = _firestore().collection("creditCharges").document(job_id)
        snap = ref.get()
        if not snap.exists:
            return {"refunded": False}
        charge = snap.to_dict() or {}
        if charge.get("refunded"):
            return {"refunded": False, "duplicate": True}
        uid = charge["uid"]
        amount = int(charge["amount"])
        billing = _billing_doc(uid)
        credits = billing.get("credits")
        if credits is not None:
            _save_billing(uid, {"credits": credits + amount})
        ref.set({"refunded": True}, merge=True)
        return {"refunded": True}
    with _lock:
        charge = _memory_charges.get(job_id)
        if not charge or charge.get("refunded"):
            return {"refunded": False}
        uid = charge["uid"]
        doc = dict(_memory_billing.get(uid) or {})
        if doc.get("credits") is not None:
            doc["credits"] = int(doc["credits"]) + int(charge["amount"])
            _memory_billing[uid] = doc
        charge["refunded"] = True
        return {"refunded": True}


def reset_memory() -> None:
    with _lock:
        _memory_plans.clear()
        _memory_billing.clear()
        _memory_events.clear()
        _memory_charges.clear()
