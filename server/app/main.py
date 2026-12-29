import logging

from fastapi import Depends, FastAPI, File, Form, HTTPException, Query, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from .auth import auth_required, current_user
from .billing import (
    billing_status,
    checkout_config,
    handle_paddle_event,
    handle_revenuecat_event,
    list_plans,
    portal_url,
    verify_paddle_signature,
    verify_revenuecat_auth,
)
from .cleanup import cleanup_renders, start_cleanup_loop
from .create_flow import (
    audio_file,
    caption_words,
    check_ai_rate_limit,
    draft_script,
    import_stock,
    list_voices,
    search_stock,
    speak,
    status,
    usage_for,
)
from .limits import check_rate_limit, read_and_validate_uploads
from .ops import (
    access_log,
    init_monitoring,
    list_failed_jobs,
    list_usage,
    list_users,
    require_admin,
)
from .render import OUT, cancel_job, get_job, job_file, render_sync, start_job
from .templates import (
    consistency_prompt,
    generate_image,
    image_quote,
    list_stored_templates,
    sample_path,
)

logging.basicConfig(level=logging.INFO)
init_monitoring()

app = FastAPI(title="Reel Studio")
app.middleware("http")(access_log)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/out", StaticFiles(directory=OUT), name="out")
cleanup_renders(OUT)
start_cleanup_loop(OUT)


@app.get("/health")
def health() -> dict[str, str]:
    import os

    return {
        "status": "ok",
        "monitoring": "sentry" if os.getenv("SENTRY_DSN", "").strip() else "off",
    }


@app.get("/admin/users")
def admin_users(_: str = Depends(require_admin)):
    return list_users()


@app.get("/admin/usage")
def admin_usage(_: str = Depends(require_admin)):
    return list_usage()


@app.get("/admin/jobs")
def admin_jobs(_: str = Depends(require_admin)):
    return list_failed_jobs()


@app.post("/render")
def render(
    project: str = Form(...),
    files: list[UploadFile] = File(...),
    uid: str = Depends(current_user),
):
    check_rate_limit(uid)
    blobs = read_and_validate_uploads(files)
    return render_sync(project, blobs)


@app.post("/jobs")
def create_job(
    project: str = Form(...),
    files: list[UploadFile] = File(...),
    uid: str = Depends(current_user),
):
    check_rate_limit(uid)
    blobs = read_and_validate_uploads(files)
    return start_job(
        project,
        blobs,
        uid=uid,
        private_download=auth_required(),
    )


@app.get("/jobs/{job_id}")
def job_status(job_id: str, uid: str = Depends(current_user)):
    return get_job(job_id, uid)


@app.post("/jobs/{job_id}/cancel")
def job_cancel(job_id: str, uid: str = Depends(current_user)):
    return cancel_job(job_id, uid)


@app.get("/templates")
def list_templates(uid: str = Depends(current_user)):
    del uid
    items = list_stored_templates()
    return {
        "items": items,
        "source": "firestore",
        "note": None
        if items
        else "No enabled templates are in Firestore. Seed the starter set, then reload.",
    }


@app.get("/templates/{template_id}/sample")
def template_sample(template_id: str):
    path = sample_path(template_id)
    if not path.is_file():
        raise HTTPException(404, "Sample video is not rendered yet")
    return FileResponse(path, media_type="video/mp4", filename=path.name)


@app.get("/ai/images/quote")
def ai_image_quote(count: int = Query(ge=1, le=12), uid: str = Depends(current_user)):
    del uid
    return image_quote(count)


@app.post("/ai/images")
def ai_image(body: dict, uid: str = Depends(current_user)):
    check_ai_rate_limit(uid)
    prompt = consistency_prompt(
        art_style=str(body.get("artStyle") or "Simple illustration, no text."),
        character=str(body.get("character") or "the same person"),
        scene=str(body.get("scene") or ""),
    )
    if not str(body.get("scene") or "").strip():
        raise HTTPException(400, "Describe the scene first")
    return generate_image(prompt, uid=uid)


@app.get("/ai/status")
def ai_status(uid: str = Depends(current_user)):
    del uid
    return status()


@app.post("/ai/script")
def ai_script(body: dict, uid: str = Depends(current_user)):
    check_ai_rate_limit(uid)
    text = str(body.get("text") or "")
    language = str(body.get("language") or "English")[:40]
    tone = str(body.get("tone") or "clear")[:40]
    try:
        target = float(body.get("targetSeconds") or 30)
    except (TypeError, ValueError):
        raise HTTPException(400, "targetSeconds must be a number") from None
    target = min(max(target, 10), 90)
    if len(text) > 4000:
        raise HTTPException(400, "Keep the topic under 4000 characters")
    return draft_script(
        text,
        language=language,
        tone=tone,
        target_seconds=target,
        uid=uid,
    )


@app.get("/ai/voices")
def ai_voices(uid: str = Depends(current_user)):
    del uid
    return list_voices()


@app.post("/ai/voice")
def ai_voice(body: dict, uid: str = Depends(current_user)):
    check_ai_rate_limit(uid)
    text = str(body.get("text") or "")
    if len(text) > 4000:
        raise HTTPException(400, "Keep the spoken text under 4000 characters")
    return speak(
        text,
        str(body.get("voice") or ""),
        tone=str(body.get("tone") or "")[:200],
        uid=uid,
    )


@app.get("/ai/audio/{audio_id}")
def ai_audio(audio_id: str, key: str = Query(...)):
    path = audio_file(audio_id, key)
    return FileResponse(path, media_type="audio/mp4", filename=path.name)


@app.post("/ai/captions")
def ai_captions(body: dict, uid: str = Depends(current_user)):
    check_ai_rate_limit(uid)
    text = str(body.get("text") or "")
    if len(text) > 4000:
        raise HTTPException(400, "Keep the caption under 4000 characters")
    try:
        duration = float(body.get("duration") or 0)
        start = float(body.get("timelineStart") or 0)
    except (TypeError, ValueError):
        raise HTTPException(400, "duration must be a number") from None
    if duration <= 0 or duration > 180:
        raise HTTPException(400, "duration must be between 0 and 180 seconds")
    return caption_words(text, duration, start)


@app.get("/ai/stock")
def ai_stock(q: str = Query(min_length=2, max_length=120), uid: str = Depends(current_user)):
    check_ai_rate_limit(uid)
    return search_stock(q)


@app.post("/ai/stock/import")
def ai_stock_import(body: dict, uid: str = Depends(current_user)):
    check_ai_rate_limit(uid)
    return import_stock(str(body.get("title") or ""), uid=uid)


@app.get("/ai/usage")
def ai_usage(uid: str = Depends(current_user)):
    return {"items": usage_for(uid)}


@app.get("/billing/plans")
def billing_plans(uid: str = Depends(current_user)):
    del uid
    return list_plans()


@app.get("/billing/me")
def billing_me(uid: str = Depends(current_user)):
    return billing_status(uid)


@app.get("/billing/checkout")
def billing_checkout(uid: str = Depends(current_user)):
    return checkout_config(uid)


@app.post("/billing/portal")
def billing_portal(uid: str = Depends(current_user)):
    return portal_url(uid)


@app.post("/webhooks/paddle")
async def paddle_webhook(request: Request):
    import os

    secret = os.getenv("PADDLE_WEBHOOK_SECRET", "")
    raw = await request.body()
    header = request.headers.get("Paddle-Signature", "")
    if not verify_paddle_signature(raw, header, secret):
        raise HTTPException(401, "Invalid Paddle signature")
    import json

    try:
        payload = json.loads(raw.decode())
    except json.JSONDecodeError as error:
        raise HTTPException(400, "Webhook body must be JSON") from error
    return handle_paddle_event(payload)


@app.post("/webhooks/revenuecat")
async def revenuecat_webhook(request: Request):
    if not verify_revenuecat_auth(request.headers.get("Authorization")):
        raise HTTPException(401, "Invalid RevenueCat authorization")
    payload = await request.json()
    return handle_revenuecat_event(payload)


@app.get("/jobs/{job_id}/file")
def job_download(job_id: str, key: str):
    path = job_file(job_id, key)
    return FileResponse(path, media_type="video/mp4", filename=path.name)


@app.post("/maintenance/cleanup")
def maintenance_cleanup(uid: str = Depends(current_user)):
    if auth_required() and uid == "local-user":
        raise HTTPException(403, "Cleanup is not available")
    removed = cleanup_renders(OUT)
    return {"removed": removed}
