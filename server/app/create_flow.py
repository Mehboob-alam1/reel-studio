"""Script, voice, captions, and stock search.

Providers are chosen with environment variables. The local script provider
only splits the user's own text. It does not invent a script.
"""

from __future__ import annotations

import base64
import html
import json
import os
import re
import shutil
import subprocess
import threading
import time
import uuid
from pathlib import Path

import httpx
from fastapi import HTTPException

from .render import OUT

AI_DIR = OUT / "ai"
USAGE_DIR = Path(__file__).resolve().parents[1] / "usage"
MAX_AI_PER_HOUR = 60
MAX_STOCK_BYTES = 8 * 1024 * 1024
_hits: dict[str, list[float]] = {}
_audio: dict[str, dict] = {}
_lock = threading.Lock()

# Short-context Standard rates, per 1M tokens, from
# https://developers.openai.com/api/docs/pricing (checked 2026-12-28).
_SCRIPT_RATES = {
    "gpt-6-luna": (0.10, 0.50),
    "gpt-6.1-terra": (1.00, 5.00),
}
# https://developers.openai.com/api/docs/models/whisper-1
_WHISPER_USD_PER_MINUTE = 0.006

_CHILD = re.compile(
    r"\b(child|children|kid|kids|minor|minors|underage|preteen|toddler|infant|baby)\b",
    re.I,
)
_SEXUAL = re.compile(
    r"\b(sex|sexual|nude|naked|porn|xxx|nsfw|erotic)\b",
    re.I,
)
_OK_LICENSES = (
    "cc0",
    "public domain",
    "cc by 1.0",
    "cc by 2.0",
    "cc by 2.5",
    "cc by 3.0",
    "cc by 4.0",
    "cc by-sa 1.0",
    "cc by-sa 2.0",
    "cc by-sa 2.5",
    "cc by-sa 3.0",
    "cc by-sa 4.0",
)
_COMMONS = "https://commons.wikimedia.org/w/api.php"
_USER_AGENT = "ReelStudio/0.3 (local video editor; contact: local-dev)"


def check_ai_rate_limit(uid: str) -> None:
    now = time.time()
    window = _hits.setdefault(uid, [])
    _hits[uid] = [stamp for stamp in window if now - stamp <= 3600]
    if len(_hits[uid]) >= MAX_AI_PER_HOUR:
        raise HTTPException(429, "Too many AI requests. Try again later.")
    _hits[uid].append(now)


def script_provider() -> str:
    return os.getenv("SCRIPT_PROVIDER", "local").strip().lower() or "local"


def voice_provider() -> str:
    choice = os.getenv("VOICE_PROVIDER", "").strip().lower()
    if choice:
        return choice
    return "say" if shutil.which("say") else "openai"


def transcription_provider() -> str:
    return os.getenv("TRANSCRIPTION_PROVIDER", "align").strip().lower() or "align"


def openai_configured() -> bool:
    return bool(os.getenv("OPENAI_API_KEY"))


def status() -> dict:
    voice = voice_provider()
    timing = "recognized" if transcription_provider() == "openai" else "estimated"
    return {
        "scriptProvider": script_provider(),
        "scriptWritesNewText": script_provider() == "openai",
        "voiceProvider": voice,
        "voiceIsComputerGenerated": voice == "openai",
        "transcriptionProvider": transcription_provider(),
        "captionTiming": timing,
        "stock": "wikimedia",
        "openaiConfigured": openai_configured(),
    }


def local_block_reason(text: str) -> str | None:
    if _CHILD.search(text) and _SEXUAL.search(text):
        return "This prompt is not allowed."
    return None


def moderate(text: str, *, client: httpx.Client | None = None) -> None:
    reason = local_block_reason(text)
    if reason:
        raise HTTPException(400, reason)
    provider = os.getenv("MODERATION_PROVIDER", "local").strip().lower() or "local"
    if provider != "openai":
        return
    if not openai_configured():
        raise HTTPException(503, "MODERATION_PROVIDER=openai requires OPENAI_API_KEY")
    own_client = client is None
    client = client or _openai_client()
    try:
        response = client.post(
            "/moderations",
            json={"model": "omni-moderation-latest", "input": text},
        )
    finally:
        if own_client:
            client.close()
    if response.status_code >= 400:
        raise HTTPException(502, "Moderation request failed")
    payload = response.json()
    results = payload.get("results") or []
    if results and results[0].get("flagged"):
        raise HTTPException(400, "This prompt was blocked by moderation.")


def split_own_text(text: str) -> list[str]:
    cleaned = text.strip()
    if not cleaned:
        return []
    parts = re.split(r"(?<=[.!?])\s+|\n+", cleaned)
    scenes = [part.strip() for part in parts if part.strip()]
    return scenes[:12]


def _scene_durations(count: int, target_seconds: float) -> list[float]:
    if count <= 0:
        return []
    each = max(2.0, target_seconds / count)
    return [round(each, 3) for _ in range(count)]


def draft_script(
    text: str,
    *,
    language: str,
    tone: str,
    target_seconds: float,
    uid: str,
    client: httpx.Client | None = None,
) -> dict:
    moderate(text, client=client if script_provider() == "openai" else None)
    provider = script_provider()
    if provider == "local":
        scenes = split_own_text(text)
        if not scenes:
            raise HTTPException(400, "Enter a topic or script first")
        result = {
            "provider": "local",
            "authoredBy": "user",
            "writesNewText": False,
            "note": (
                "Scenes are your text, split into sentences. "
                "Set SCRIPT_PROVIDER=openai to draft new wording from a topic."
            ),
            "language": language,
            "tone": tone,
            "scenes": [
                {"text": scene, "duration": duration}
                for scene, duration in zip(scenes, _scene_durations(len(scenes), target_seconds))
            ],
        }
        log_usage(
            uid,
            kind="script",
            provider="local",
            units={"scenes": len(scenes)},
            estimated_usd=0,
            priced=True,
        )
        return result
    if provider != "openai":
        raise HTTPException(400, f"Unknown SCRIPT_PROVIDER: {provider}")
    if not openai_configured():
        raise HTTPException(503, "SCRIPT_PROVIDER=openai requires OPENAI_API_KEY")
    model = os.getenv("SCRIPT_MODEL", "gpt-6-luna")
    own_client = client is None
    client = client or _openai_client()
    try:
        response = client.post(
            "/chat/completions",
            json={
                "model": model,
                "response_format": {"type": "json_object"},
                "messages": [
                    {
                        "role": "system",
                        "content": (
                            "Write a short faceless-video script. Reply with JSON only: "
                            '{"scenes":[{"text":"..."}]}. Use the requested language. '
                            "Match the tone. Fit the spoken length. No stage directions."
                        ),
                    },
                    {
                        "role": "user",
                        "content": json.dumps(
                            {
                                "topic": text,
                                "language": language,
                                "tone": tone,
                                "targetSeconds": target_seconds,
                            }
                        ),
                    },
                ],
            },
        )
    finally:
        if own_client:
            client.close()
    if response.status_code >= 400:
        raise HTTPException(502, "Script request failed")
    payload = response.json()
    content = payload["choices"][0]["message"]["content"]
    parsed = json.loads(_strip_json(content))
    raw_scenes = parsed.get("scenes") or []
    scenes = []
    for item in raw_scenes[:8]:
        line = (item.get("text") if isinstance(item, dict) else "") or ""
        line = line.strip()
        if line:
            scenes.append(line[:500])
    if not scenes:
        raise HTTPException(502, "Script model returned no scenes")
    usage = payload.get("usage") or {}
    prompt_tokens = int(usage.get("prompt_tokens") or 0)
    completion_tokens = int(usage.get("completion_tokens") or 0)
    estimated = script_cost_usd(model, prompt_tokens, completion_tokens)
    log_usage(
        uid,
        kind="script",
        provider="openai",
        units={
            "model": model,
            "promptTokens": prompt_tokens,
            "completionTokens": completion_tokens,
            "scenes": len(scenes),
        },
        estimated_usd=estimated,
        priced=estimated is not None,
        note=None if estimated is not None else "No published short-context rate for this model.",
    )
    return {
        "provider": "openai",
        "authoredBy": "openai",
        "writesNewText": True,
        "model": model,
        "language": language,
        "tone": tone,
        "scenes": [
            {"text": scene, "duration": duration}
            for scene, duration in zip(scenes, _scene_durations(len(scenes), target_seconds))
        ],
    }


def script_cost_usd(model: str, prompt_tokens: int, completion_tokens: int) -> float | None:
    rates = _SCRIPT_RATES.get(model)
    if rates is None:
        return None
    return round((prompt_tokens * rates[0] + completion_tokens * rates[1]) / 1_000_000, 8)


def align_words(text: str, duration: float, timeline_start: float = 0) -> list[dict]:
    words = [word for word in text.split() if word]
    if not words or duration <= 0:
        return []
    weights = [max(len(word), 1) for word in words]
    total = sum(weights)
    cursor = timeline_start
    aligned = []
    for word, weight in zip(words, weights):
        span = max(duration * weight / total, 0.05)
        end = cursor + span
        aligned.append({"text": word, "start": round(cursor, 3), "end": round(end, 3)})
        cursor = end
    aligned[-1]["end"] = round(timeline_start + duration, 3)
    if aligned[-1]["end"] <= aligned[-1]["start"]:
        aligned[-1]["end"] = round(aligned[-1]["start"] + 0.05, 3)
    return aligned


def list_voices() -> dict:
    provider = voice_provider()
    if provider == "say":
        names = _say_voice_names()
        return {
            "provider": "say",
            "computerGenerated": False,
            "disclosure": "This voice is spoken by the computer on this machine.",
            "voices": [{"id": name, "label": name} for name in names],
        }
    if provider == "openai":
        names = ["coral", "marin", "cedar", "alloy", "ash", "echo"]
        return {
            "provider": "openai",
            "computerGenerated": True,
            "disclosure": (
                "This voice is AI-generated, not a recording of a person. "
                "The Speech API model gpt-4o-mini-tts shuts down on 6 January 2027."
            ),
            "voices": [{"id": name, "label": name} for name in names],
        }
    raise HTTPException(400, f"Unknown VOICE_PROVIDER: {provider}")


def speak(
    text: str,
    voice: str,
    *,
    tone: str,
    uid: str,
    client: httpx.Client | None = None,
) -> dict:
    moderate(text, client=client if voice_provider() == "openai" else None)
    if not text.strip():
        raise HTTPException(400, "Enter words to speak")
    provider = voice_provider()
    if provider == "say":
        audio, duration = _speak_say(text, voice)
        estimated = 0.0
        priced = True
        note = None
    elif provider == "openai":
        if not openai_configured():
            raise HTTPException(503, "VOICE_PROVIDER=openai requires OPENAI_API_KEY")
        audio, duration = _speak_openai(text, voice, tone, client)
        estimated = None
        priced = False
        note = (
            "gpt-4o-mini-tts is billed in tokens. "
            "The speech response does not include token counts, so no dollar amount is recorded."
        )
    else:
        raise HTTPException(400, f"Unknown VOICE_PROVIDER: {provider}")
    stored = _store_audio(uid, audio)
    words = align_words(text, duration)
    timing = "estimated"
    if transcription_provider() == "openai" and provider == "openai":
        recognized = transcribe_words(stored["path"], text, client=client)
        if recognized:
            words = recognized
            timing = "recognized"
    log_usage(
        uid,
        kind="voice",
        provider=provider,
        units={"characters": len(text), "seconds": round(duration, 3), "voice": voice},
        estimated_usd=estimated,
        priced=priced,
        note=note,
    )
    if timing == "recognized":
        log_usage(
            uid,
            kind="transcription",
            provider="openai",
            units={"seconds": round(duration, 3), "model": "whisper-1"},
            estimated_usd=round(duration / 60 * _WHISPER_USD_PER_MINUTE, 8),
            priced=True,
            note="whisper-1 word timestamps shut down on 26 February 2027.",
        )
    return {
        "provider": provider,
        "voice": voice,
        "duration": round(duration, 3),
        "timing": timing,
        "timingNote": (
            "Word times are spread across the audio from the script. "
            "They are not speech recognition."
            if timing == "estimated"
            else "Word times come from whisper-1."
        ),
        "words": words,
        "audioUrl": stored["url"],
        "contentType": "audio/mp4",
    }


def caption_words(text: str, duration: float, timeline_start: float = 0) -> dict:
    moderate(text)
    words = align_words(text, duration, timeline_start)
    return {
        "provider": "align",
        "timing": "estimated",
        "timingNote": (
            "Word times are estimated from the script and duration. "
            "They are not speech recognition."
        ),
        "words": words,
    }


def transcribe_words(
    path: Path,
    prompt: str,
    *,
    client: httpx.Client | None = None,
) -> list[dict]:
    if not openai_configured():
        raise HTTPException(503, "TRANSCRIPTION_PROVIDER=openai requires OPENAI_API_KEY")
    own_client = client is None
    client = client or _openai_client()
    try:
        with path.open("rb") as audio:
            response = client.post(
                "/audio/transcriptions",
                data={
                    "model": "whisper-1",
                    "response_format": "verbose_json",
                    "timestamp_granularities[]": "word",
                    "prompt": prompt[:200],
                },
                files={"file": (path.name, audio, "audio/mp4")},
            )
    finally:
        if own_client:
            client.close()
    if response.status_code >= 400:
        raise HTTPException(502, "Transcription request failed")
    words = []
    for item in response.json().get("words") or []:
        token = str(item.get("word") or "").strip()
        if not token:
            continue
        start = float(item.get("start") or 0)
        end = float(item.get("end") or start + 0.05)
        if end <= start:
            end = start + 0.05
        words.append({"text": token, "start": round(start, 3), "end": round(end, 3)})
    return words


def license_allowed(name: str) -> bool:
    normalized = re.sub(r"\s+", " ", (name or "").strip().lower())
    if not normalized:
        return False
    if re.search(r"\b(nc|nd|noncommercial|non-commercial|no derivatives)\b", normalized):
        return False
    if "all rights reserved" in normalized or normalized == "gfdl":
        return False
    return any(
        normalized == prefix or normalized.startswith(prefix + " ") or normalized.startswith(prefix + ".")
        for prefix in _OK_LICENSES
    )


def search_stock(query: str, *, client: httpx.Client | None = None) -> dict:
    moderate(query)
    cleaned = query.strip()
    if len(cleaned) < 2:
        raise HTTPException(400, "Enter a longer search")
    own_client = client is None
    client = client or httpx.Client(timeout=30, headers={"User-Agent": _USER_AGENT})
    try:
        response = client.get(
            _COMMONS,
            params={
                "action": "query",
                "format": "json",
                "generator": "search",
                "gsrsearch": f"filetype:bitmap {cleaned}",
                "gsrnamespace": 6,
                "gsrlimit": 12,
                "prop": "imageinfo",
                "iiprop": "url|size|mime|extmetadata",
                "iiurlwidth": 960,
            },
        )
    except httpx.HTTPError as error:
        raise HTTPException(502, "Stock search failed") from error
    finally:
        if own_client:
            client.close()
    if response.status_code >= 400:
        raise HTTPException(502, "Stock search failed")
    pages = list((response.json().get("query") or {}).get("pages", {}).values())
    pages.sort(key=lambda page: page.get("index", 999))
    items = []
    for page in pages:
        row = _stock_row(page)
        if row and license_allowed(row["license"]):
            items.append(row)
    return {"provider": "wikimedia", "items": items[:8]}


def import_stock(title: str, *, uid: str, client: httpx.Client | None = None) -> dict:
    if not title.startswith("File:"):
        raise HTTPException(400, "Choose a file from the search results")
    own_client = client is None
    client = client or httpx.Client(timeout=60, headers={"User-Agent": _USER_AGENT})
    try:
        response = client.get(
            _COMMONS,
            params={
                "action": "query",
                "format": "json",
                "titles": title,
                "prop": "imageinfo",
                "iiprop": "url|size|mime|extmetadata",
                "iiurlwidth": 1280,
            },
        )
        if response.status_code >= 400:
            raise HTTPException(502, "Could not read that file's licence")
        pages = list((response.json().get("query") or {}).get("pages", {}).values())
        if not pages or "missing" in pages[0]:
            raise HTTPException(404, "Stock file not found")
        row = _stock_row(pages[0])
        if not row or not license_allowed(row["license"]):
            raise HTTPException(400, "That file's licence is not allowed for this app")
        download_url = row["thumbUrl"] or row["url"]
        host = httpx.URL(download_url).host or ""
        if not host.endswith("wikimedia.org"):
            raise HTTPException(400, "Refusing to download a file outside Wikimedia")
        media = client.get(download_url)
    except httpx.HTTPError as error:
        raise HTTPException(502, "Stock download failed") from error
    finally:
        if own_client:
            client.close()
    if media.status_code >= 400:
        raise HTTPException(502, "Stock download failed")
    data = media.content
    if len(data) > MAX_STOCK_BYTES:
        raise HTTPException(400, "That image is larger than 8 MB")
    content_type = media.headers.get("content-type", "image/jpeg").split(";")[0]
    if not content_type.startswith("image/"):
        raise HTTPException(400, "The stock file is not an image")
    log_usage(
        uid,
        kind="stock",
        provider="wikimedia",
        units={"bytes": len(data), "title": title},
        estimated_usd=0,
        priced=True,
    )
    return {
        "source": {
            "provider": "wikimedia",
            "url": row["url"],
            "pageUrl": row["pageUrl"],
            "author": row["author"],
            "license": row["license"],
            "licenseUrl": row["licenseUrl"],
            "title": row["title"],
        },
        "contentType": content_type,
        "dataBase64": base64.b64encode(data).decode("ascii"),
    }


def audio_file(audio_id: str, key: str) -> Path:
    with _lock:
        item = _audio.get(audio_id)
    if not item or item["key"] != key:
        raise HTTPException(404, "Audio not found")
    path = Path(item["path"])
    if not path.exists():
        raise HTTPException(404, "Audio not found")
    return path


def usage_for(uid: str) -> list[dict]:
    path = _usage_path()
    if not path.exists():
        return []
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError:
            continue
        if row.get("uid") == uid:
            rows.append(row)
    return rows[-100:]


def log_usage(
    uid: str,
    *,
    kind: str,
    provider: str,
    units: dict,
    estimated_usd: float | None,
    priced: bool,
    note: str | None = None,
) -> None:
    record = {
        "uid": uid,
        "kind": kind,
        "provider": provider,
        "units": units,
        "estimatedUsd": estimated_usd,
        "priced": priced,
        "note": note,
        "createdAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    }
    path = _usage_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(record) + "\n")
    _try_firestore(record)


def log_render(uid: str, *, seconds: float, resolution: str, ratio: str) -> None:
    log_usage(
        uid,
        kind="render",
        provider="ffmpeg",
        units={
            "seconds": round(seconds, 3),
            "resolution": resolution,
            "ratio": ratio,
        },
        estimated_usd=None,
        priced=False,
        note="Render dollar cost is not set until a measured cost-per-video report exists.",
    )


def _try_firestore(record: dict) -> None:
    if not (
        os.getenv("FIRESTORE_EMULATOR_HOST") or service_account_configured()
    ):
        return
    if not os.getenv("FIREBASE_PROJECT_ID"):
        return
    try:
        from firebase_admin import firestore

        ensure_firebase_app()
        firestore.client().collection("usage").add(
            {
                "ownerId": record["uid"],
                "kind": record["kind"],
                "provider": record["provider"],
                "units": record["units"],
                "estimatedUsd": record["estimatedUsd"],
                "priced": record["priced"],
                "note": record["note"],
                "createdAt": record["createdAt"],
            }
        )
    except Exception:
        return


class _EmulatorCredential:
    """Lets the Admin SDK talk to the local emulator without a service account."""

    def get_credential(self):
        import google.auth.credentials

        return google.auth.credentials.AnonymousCredentials()


def _emulator_credential():
    from firebase_admin import credentials

    class _Credential(credentials.Base):
        def get_credential(self):
            return _EmulatorCredential().get_credential()

    return _Credential()


def service_account_configured() -> bool:
    return bool(
        os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
        or os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
    )


def _service_account_credential():
    """Load a service account from Railway JSON or from a local key file."""
    from firebase_admin import credentials

    raw = os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    path_or_json = os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
    if not raw and path_or_json.startswith("{"):
        raw = path_or_json
    if raw:
        return credentials.Certificate(json.loads(raw))
    if path_or_json:
        return credentials.Certificate(path_or_json)
    return None


def ensure_firebase_app() -> None:
    """Start the Admin SDK once, using emulator credentials when no service account is set."""
    import firebase_admin

    if firebase_admin._apps:
        return
    project_id = os.getenv("FIREBASE_PROJECT_ID")
    if not project_id:
        raise RuntimeError("FIREBASE_PROJECT_ID is required")
    options = {"projectId": project_id}
    credential = _service_account_credential()
    emulator = os.getenv("FIRESTORE_EMULATOR_HOST") or os.getenv(
        "FIREBASE_AUTH_EMULATOR_HOST"
    )
    if credential is not None:
        firebase_admin.initialize_app(credential, options)
    elif emulator:
        firebase_admin.initialize_app(_emulator_credential(), options)
    else:
        firebase_admin.initialize_app(options=options)


def _usage_path() -> Path:
    return USAGE_DIR / "usage.jsonl"


def _openai_client() -> httpx.Client:
    return httpx.Client(
        base_url="https://api.openai.com/v1",
        headers={"Authorization": f"Bearer {os.environ['OPENAI_API_KEY']}"},
        timeout=90,
    )


def _strip_json(content: str) -> str:
    text = content.strip()
    if text.startswith("```"):
        text = re.sub(r"^```(?:json)?\s*", "", text)
        text = re.sub(r"\s*```$", "", text)
    return text


def _say_voice_names() -> list[str]:
    if not shutil.which("say"):
        raise HTTPException(503, "The say command is not installed. Set VOICE_PROVIDER=openai.")
    output = subprocess.run(
        ["say", "-v", "?"],
        check=False,
        capture_output=True,
        text=True,
        timeout=15,
    ).stdout
    available = []
    for line in output.splitlines():
        name = _voice_name(line)
        if name and not name.startswith("#"):
            available.append(name)
    preferred = ["Samantha", "Alex", "Daniel", "Karen", "Moira", "Rishi"]
    chosen = [name for name in preferred if name in available]
    if not chosen and available:
        chosen = available[:4]
    if not chosen:
        raise HTTPException(503, "No system voices were found")
    return chosen


def _voice_name(line: str) -> str:
    # "Samantha    en_US    # hello"
    return re.split(r"\s{2,}", line.strip(), maxsplit=1)[0]


def _speak_say(text: str, voice: str) -> tuple[bytes, float]:
    voices = _say_voice_names()
    if voice not in voices:
        raise HTTPException(400, "Choose a voice from the list")
    if not shutil.which("ffmpeg"):
        raise HTTPException(503, "ffmpeg is required to prepare voice audio")
    AI_DIR.mkdir(parents=True, exist_ok=True)
    stem = AI_DIR / uuid.uuid4().hex
    aiff = stem.with_suffix(".aiff")
    m4a = stem.with_suffix(".m4a")
    try:
        subprocess.run(
            ["say", "-v", voice, "-o", str(aiff), text],
            check=True,
            capture_output=True,
            timeout=60,
        )
        subprocess.run(
            ["ffmpeg", "-y", "-i", str(aiff), "-c:a", "aac", "-b:a", "96k", str(m4a)],
            check=True,
            capture_output=True,
            timeout=60,
        )
        duration = _probe_duration(m4a) or 0
        if duration <= 0:
            raise HTTPException(502, "Voice audio had no duration")
        return m4a.read_bytes(), duration
    except subprocess.SubprocessError as error:
        raise HTTPException(502, "System voice failed") from error
    finally:
        aiff.unlink(missing_ok=True)
        m4a.unlink(missing_ok=True)


def _speak_openai(
    text: str,
    voice: str,
    tone: str,
    client: httpx.Client | None,
) -> tuple[bytes, float]:
    allowed = {"coral", "marin", "cedar", "alloy", "ash", "echo"}
    if voice not in allowed:
        raise HTTPException(400, "Choose a voice from the list")
    if not shutil.which("ffmpeg"):
        raise HTTPException(503, "ffmpeg is required to prepare voice audio")
    own_client = client is None
    client = client or _openai_client()
    try:
        response = client.post(
            "/audio/speech",
            json={
                "model": "gpt-4o-mini-tts",
                "voice": voice,
                "input": text[:4000],
                "instructions": tone[:200] or "Clear narration.",
                "response_format": "mp3",
            },
        )
    finally:
        if own_client:
            client.close()
    if response.status_code >= 400:
        raise HTTPException(502, "Speech request failed")
    AI_DIR.mkdir(parents=True, exist_ok=True)
    stem = AI_DIR / uuid.uuid4().hex
    mp3 = stem.with_suffix(".mp3")
    m4a = stem.with_suffix(".m4a")
    try:
        mp3.write_bytes(response.content)
        subprocess.run(
            ["ffmpeg", "-y", "-i", str(mp3), "-c:a", "aac", "-b:a", "96k", str(m4a)],
            check=True,
            capture_output=True,
            timeout=60,
        )
        duration = _probe_duration(m4a) or 0
        if duration <= 0:
            raise HTTPException(502, "Voice audio had no duration")
        return m4a.read_bytes(), duration
    finally:
        mp3.unlink(missing_ok=True)
        m4a.unlink(missing_ok=True)


def _store_audio(uid: str, data: bytes) -> dict:
    AI_DIR.mkdir(parents=True, exist_ok=True)
    audio_id = uuid.uuid4().hex
    key = uuid.uuid4().hex
    path = AI_DIR / f"{audio_id}.m4a"
    path.write_bytes(data)
    with _lock:
        _audio[audio_id] = {"uid": uid, "key": key, "path": str(path)}
    return {"path": path, "url": f"/ai/audio/{audio_id}?key={key}"}


def _probe_duration(path: Path) -> float | None:
    try:
        output = subprocess.run(
            [
                "ffprobe",
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "json",
                str(path),
            ],
            check=True,
            capture_output=True,
            text=True,
            timeout=30,
        ).stdout
    except (subprocess.SubprocessError, FileNotFoundError):
        return None
    duration = json.loads(output or "{}").get("format", {}).get("duration")
    return float(duration) if duration is not None else None


def _strip_html(value: str) -> str:
    text = re.sub(r"<[^>]+>", "", value or "")
    return re.sub(r"\s+", " ", html.unescape(text)).strip()


def _stock_row(page: dict) -> dict | None:
    info = (page.get("imageinfo") or [{}])[0]
    meta = info.get("extmetadata") or {}

    def field(name: str) -> str:
        return _strip_html(str((meta.get(name) or {}).get("value") or ""))

    url = info.get("url") or ""
    if not url:
        return None
    return {
        "title": page.get("title") or "",
        "author": field("Artist") or "Unknown author",
        "license": field("LicenseShortName"),
        "licenseUrl": field("LicenseUrl"),
        "pageUrl": info.get("descriptionurl") or "",
        "url": url,
        "thumbUrl": info.get("thumburl") or url,
        "mime": info.get("mime") or "",
    }
