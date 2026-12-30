"""Template catalog, sample files, and image generation."""

from __future__ import annotations

import base64
import os
from pathlib import Path

import httpx
from fastapi import HTTPException

from .create_flow import (
    _openai_client,
    log_usage,
    moderate,
    openai_configured,
    service_account_configured,
)

SAMPLE_DIR = Path(__file__).resolve().parents[1] / "samples"
# New integrations: GPT-Image-2.6 Flare for fast generation.
# https://developers.openai.com/api/docs/guides/image-generation (checked 2026-12-29)
IMAGE_MODEL = os.getenv("IMAGE_MODEL", "gpt-image-2.6-flare")
# Official guide calculator example for one 1024x1024 image at the selected
# quality shown there: $0.02472 output cost, checked 2026-12-29.
IMAGE_OUTPUT_USD_PER_MILLION = 30.0
GUIDE_EXAMPLE_USD = 0.02472

STARTER_TEMPLATES = [
    {
        "id": "drama-cinematic",
        "name": "Night confession",
        "niche": "Personal drama stories",
        "style": "cinematic",
        "scriptPrompt": "Write an original short drama. Do not retell a real person's story.",
        "scriptStructure": "Hook, a private choice, the cost of that choice, a quiet ending.",
        "artStylePrompt": "Cinematic still, natural light, wide frame, muted colour, no text.",
        "voice": "Samantha",
        "captionStyle": "highlight",
        "musicMood": "low piano",
        "pacingSeconds": 4,
        "transition": "fade",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
    {
        "id": "scary-comic",
        "name": "Hallway comic",
        "niche": "Scary stories",
        "style": "dark comic",
        "scriptPrompt": "Write an original scary story with no gore.",
        "scriptStructure": "Ordinary place, one wrong detail, rising dread, a final image.",
        "artStylePrompt": "Dark comic panel, heavy ink shadows, limited colour, no text.",
        "voice": "Daniel",
        "captionStyle": "outline",
        "musicMood": "sparse pulse",
        "pacingSeconds": 3.5,
        "transition": "cut",
        "motion": "pan",
        "aspectRatio": "9:16",
    },
    {
        "id": "mystery-noir",
        "name": "Unlit case",
        "niche": "Unsolved mysteries",
        "style": "black and white noir",
        "scriptPrompt": "Write an original mystery. Do not use a real unsolved case.",
        "scriptStructure": "The question, two clues, what is still unknown.",
        "artStylePrompt": "Black and white noir still, hard light, deep shadow, no text.",
        "voice": "Daniel",
        "captionStyle": "line",
        "musicMood": "low drone",
        "pacingSeconds": 4,
        "transition": "fade",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
    {
        "id": "history-doodle",
        "name": "What if sketch",
        "niche": "History and what-ifs",
        "style": "hand-drawn doodle",
        "scriptPrompt": "Explain a historical what-if in plain language.",
        "scriptStructure": "The real event, the changed choice, what might follow.",
        "artStylePrompt": "Hand-drawn doodle on paper, pencil lines, light wash, no text.",
        "voice": "Karen",
        "captionStyle": "stack",
        "musicMood": "light pluck",
        "pacingSeconds": 4,
        "transition": "slide",
        "motion": "pan",
        "aspectRatio": "9:16",
    },
    {
        "id": "facts-clay",
        "name": "Clay fact",
        "niche": "Fun facts",
        "style": "clay animation",
        "scriptPrompt": "Share one surprising fact in short spoken sentences.",
        "scriptStructure": "The fact, why it is surprising, one concrete detail.",
        "artStylePrompt": "Handmade clay figures, soft studio light, simple set, no text.",
        "voice": "Samantha",
        "captionStyle": "punch",
        "musicMood": "bright bounce",
        "pacingSeconds": 3,
        "transition": "cut",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
    {
        "id": "space-real",
        "name": "Quiet orbit",
        "niche": "Space and science",
        "style": "realistic",
        "scriptPrompt": "Explain one space or science idea accurately and simply.",
        "scriptStructure": "The question, the observation, what it means.",
        "artStylePrompt": "Realistic space scene, natural starlight, no labels, no text.",
        "voice": "Moira",
        "captionStyle": "banner",
        "musicMood": "wide pad",
        "pacingSeconds": 4.5,
        "transition": "fade",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
    {
        "id": "stoic-paint",
        "name": "Stone and morning",
        "niche": "Stoicism and motivation",
        "style": "classical painting",
        "scriptPrompt": "Write a short original reflection. Do not quote a famous speech.",
        "scriptStructure": "A hard moment, a steady response, one practical line.",
        "artStylePrompt": "Classical oil painting, museum light, calm figure, no text.",
        "voice": "Daniel",
        "captionStyle": "soft",
        "musicMood": "slow strings",
        "pacingSeconds": 5,
        "transition": "fade",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
    {
        "id": "sleep-wash",
        "name": "Slow water",
        "niche": "Sleep stories",
        "style": "watercolour",
        "scriptPrompt": "Write a calm original sleep story. Keep the pace slow.",
        "scriptStructure": "A quiet place, a gentle walk, a soft ending.",
        "artStylePrompt": "Watercolour landscape, soft washes, low contrast, no text.",
        "voice": "Karen",
        "captionStyle": "soft",
        "musicMood": "slow air",
        "pacingSeconds": 7,
        "transition": "fade",
        "motion": "pan",
        "aspectRatio": "9:16",
    },
    {
        "id": "money-flat",
        "name": "Plain numbers",
        "niche": "Money explained",
        "style": "flat cartoon",
        "scriptPrompt": "Explain one money idea simply. Do not give personal financial advice.",
        "scriptStructure": "The idea, a small example, the takeaway.",
        "artStylePrompt": "Flat cartoon, simple shapes, solid colour, no text or logos.",
        "voice": "Samantha",
        "captionStyle": "karaoke",
        "musicMood": "light beat",
        "pacingSeconds": 3.5,
        "transition": "slide",
        "motion": "pan",
        "aspectRatio": "9:16",
    },
    {
        "id": "kindness-soft",
        "name": "Small kindness",
        "niche": "Kindness stories",
        "style": "soft 3D",
        "scriptPrompt": "Write an original kindness story.",
        "scriptStructure": "Someone needs help, a small act, the change it makes.",
        "artStylePrompt": "Soft 3D scene, rounded forms, gentle light, no text.",
        "voice": "Moira",
        "captionStyle": "highlight",
        "musicMood": "warm keys",
        "pacingSeconds": 4,
        "transition": "fade",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
    {
        "id": "heist-ink",
        "name": "Ink plan",
        "niche": "Heists and scams",
        "style": "minimal ink",
        "scriptPrompt": "Tell an original heist or scam story. Do not give instructions for a real crime.",
        "scriptStructure": "The plan, the slip, the consequence.",
        "artStylePrompt": "Minimal ink drawing, black lines, empty space, no text.",
        "voice": "Daniel",
        "captionStyle": "line",
        "musicMood": "tight pulse",
        "pacingSeconds": 3.5,
        "transition": "cut",
        "motion": "pan",
        "aspectRatio": "9:16",
    },
    {
        "id": "stick-figures",
        "name": "Stick tale",
        "niche": "Stick figure stories",
        "style": "stickman",
        "scriptPrompt": "Write a short original story that stick figures can act out.",
        "scriptStructure": "A simple want, a problem, a clear ending.",
        "artStylePrompt": "Simple stick figures, plain background, clear poses, no text.",
        "voice": "Rishi",
        "captionStyle": "stack",
        "musicMood": "simple beat",
        "pacingSeconds": 3,
        "transition": "cut",
        "motion": "zoom",
        "aspectRatio": "9:16",
    },
]


def image_provider() -> str:
    choice = os.getenv("IMAGE_PROVIDER", "").strip().lower()
    if choice:
        return choice
    return "openai" if openai_configured() else "none"


def image_quote(scene_count: int) -> dict:
    count = max(0, scene_count)
    provider = image_provider()
    ready = provider == "openai" and openai_configured()
    return {
        "provider": provider,
        "ready": ready,
        "model": IMAGE_MODEL if provider == "openai" else None,
        "sceneCount": count,
        "estimatedUsd": round(GUIDE_EXAMPLE_USD * count, 5) if ready else None,
        "note": (
            "Estimate uses the image guide example of $0.02472 output cost for one "
            "1024x1024 image. Text input is extra. The exact charge depends on tokens "
            "in the response. Credits are not charged yet."
            if ready
            else "Image generation needs IMAGE_PROVIDER=openai and OPENAI_API_KEY on the server."
        ),
    }


def generate_image(
    prompt: str,
    *,
    uid: str,
    client: httpx.Client | None = None,
) -> dict:
    moderate(prompt, client=client if image_provider() == "openai" else None)
    if image_provider() != "openai" or not openai_configured():
        raise HTTPException(
            503,
            "Image generation needs IMAGE_PROVIDER=openai and OPENAI_API_KEY",
        )
    own_client = client is None
    client = client or _openai_client()
    try:
        response = client.post(
            "/images/generations",
            json={
                "model": IMAGE_MODEL,
                "prompt": prompt[:3000],
                "n": 1,
                "size": "1024x1536",
                "quality": "medium",
            },
        )
    except httpx.HTTPError as error:
        raise HTTPException(502, "Image request failed") from error
    finally:
        if own_client:
            client.close()
    if response.status_code >= 400:
        raise HTTPException(502, "Image request failed")
    payload = response.json()
    encoded = ((payload.get("data") or [{}])[0]).get("b64_json")
    if not encoded:
        raise HTTPException(502, "Image model returned no image")
    usage = payload.get("usage") or {}
    output_tokens = int(usage.get("output_tokens") or usage.get("image_tokens") or 0)
    estimated = (
        round(output_tokens * IMAGE_OUTPUT_USD_PER_MILLION / 1_000_000, 8)
        if output_tokens
        else None
    )
    log_usage(
        uid,
        kind="image",
        provider="openai",
        units={"model": IMAGE_MODEL, "outputTokens": output_tokens},
        estimated_usd=estimated,
        priced=estimated is not None,
        note=None if estimated is not None else "The image response did not include token usage.",
    )
    return {
        "provider": "openai",
        "model": IMAGE_MODEL,
        "contentType": "image/png",
        "dataBase64": encoded if isinstance(encoded, str) else base64.b64encode(encoded).decode(),
        "estimatedUsd": estimated,
    }


def consistency_prompt(
    *,
    art_style: str,
    character: str,
    scene: str,
) -> str:
    return (
        f"{art_style} Keep the same character and style in every scene. "
        f"Character: {character}. Scene: {scene}. No letters, no watermark."
    )


def sample_path(template_id: str) -> Path:
    safe = "".join(ch for ch in template_id if ch.isalnum() or ch in "-_")
    return SAMPLE_DIR / f"{safe}.mp4"


def _firestore():
    if not (
        os.getenv("FIRESTORE_EMULATOR_HOST") or service_account_configured()
    ):
        raise HTTPException(
            503,
            "Templates are stored in Firestore. Set FIRESTORE_EMULATOR_HOST or a service account.",
        )
    project_id = os.getenv("FIREBASE_PROJECT_ID")
    if not project_id:
        raise HTTPException(503, "FIREBASE_PROJECT_ID is required to read templates")
    from firebase_admin import firestore

    from .create_flow import ensure_firebase_app

    ensure_firebase_app()
    return firestore.client()


def list_stored_templates() -> list[dict]:
    items = []
    for doc in _firestore().collection("templates").stream():
        data = doc.to_dict() or {}
        if data.get("enabled") is False:
            continue
        row = dict(data)
        row["id"] = doc.id
        ready = sample_path(doc.id).is_file()
        row["sampleReady"] = ready
        row["sampleUrl"] = f"/templates/{doc.id}/sample" if ready else None
        items.append(row)
    items.sort(key=lambda item: (str(item.get("niche") or ""), str(item.get("name") or "")))
    return items
