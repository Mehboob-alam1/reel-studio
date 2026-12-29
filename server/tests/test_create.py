import json
import shutil

import httpx
import pytest
from fastapi.testclient import TestClient

from app.create_flow import (
    align_words,
    license_allowed,
    script_cost_usd,
    split_own_text,
)
from app.main import app

client = TestClient(app)


def test_local_script_splits_the_users_own_sentences():
    assert split_own_text("The moon rises. It looks larger.") == [
        "The moon rises.",
        "It looks larger.",
    ]
    response = client.post(
        "/ai/script",
        json={
            "text": "The moon rises. It looks larger.",
            "language": "English",
            "tone": "calm",
            "targetSeconds": 30,
        },
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["writesNewText"] is False
    assert [scene["text"] for scene in body["scenes"]] == [
        "The moon rises.",
        "It looks larger.",
    ]


def test_moderation_blocks_a_disallowed_prompt():
    response = client.post(
        "/ai/script",
        json={"text": "sexual story about a child", "targetSeconds": 15},
    )
    assert response.status_code == 400


def test_word_alignment_covers_the_audio_duration():
    words = align_words("hello bright moon", 3)
    assert [word["text"] for word in words] == ["hello", "bright", "moon"]
    assert words[0]["start"] == 0
    assert words[-1]["end"] == 3
    assert words[1]["start"] == words[0]["end"]


def test_caption_endpoint_marks_timing_as_estimated():
    response = client.post(
        "/ai/captions",
        json={"text": "hello moon", "duration": 2, "timelineStart": 4},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["timing"] == "estimated"
    assert body["words"][0]["start"] == 4
    assert body["words"][-1]["end"] == 6


def test_stock_licence_filter_rejects_noncommercial_files():
    assert license_allowed("CC BY 4.0")
    assert license_allowed("CC BY-SA 3.0")
    assert license_allowed("CC0")
    assert license_allowed("Public domain")
    assert not license_allowed("CC BY-NC 4.0")
    assert not license_allowed("CC BY-ND 4.0")
    assert not license_allowed("")
    assert not license_allowed("All rights reserved")


def test_openai_script_uses_the_model_response(monkeypatch):
    monkeypatch.setenv("SCRIPT_PROVIDER", "openai")
    monkeypatch.setenv("OPENAI_API_KEY", "test-key")
    monkeypatch.setenv("SCRIPT_MODEL", "gpt-6-luna")

    def handler(request: httpx.Request) -> httpx.Response:
        assert request.url.path.endswith("/chat/completions")
        payload = json.loads(request.content)
        assert payload["model"] == "gpt-6-luna"
        return httpx.Response(
            200,
            json={
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "scenes": [
                                        {"text": "The moon is closer than it looks."},
                                        {"text": "Its size does not change."},
                                    ]
                                }
                            )
                        }
                    }
                ],
                "usage": {"prompt_tokens": 1000, "completion_tokens": 2000},
            },
        )

    transport = httpx.MockTransport(handler)
    mock = httpx.Client(transport=transport, base_url="https://api.openai.com/v1")
    monkeypatch.setattr("app.create_flow._openai_client", lambda: mock)

    response = client.post(
        "/ai/script",
        json={"text": "moon illusion", "language": "English", "tone": "curious", "targetSeconds": 20},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["writesNewText"] is True
    assert body["scenes"][0]["text"] == "The moon is closer than it looks."
    assert script_cost_usd("gpt-6-luna", 1000, 2000) == 0.0011

    usage = client.get("/ai/usage").json()["items"]
    script_rows = [row for row in usage if row["kind"] == "script" and row["provider"] == "openai"]
    assert script_rows
    assert script_rows[-1]["estimatedUsd"] == 0.0011


def test_usage_log_is_limited_to_the_signed_in_user(monkeypatch, tmp_path):
    monkeypatch.setattr("app.create_flow.USAGE_DIR", tmp_path)
    from app import create_flow

    create_flow.log_usage(
        "local-user",
        kind="script",
        provider="local",
        units={"scenes": 1},
        estimated_usd=0,
        priced=True,
    )
    create_flow.log_usage(
        "other-user",
        kind="script",
        provider="local",
        units={"scenes": 2},
        estimated_usd=0,
        priced=True,
    )
    response = client.get("/ai/usage")
    assert response.status_code == 200
    items = response.json()["items"]
    assert items
    assert all(item["uid"] == "local-user" for item in items)


@pytest.mark.skipif(shutil.which("say") is None, reason="macOS say is not installed")
def test_system_voice_returns_audio_and_estimated_words():
    voices = client.get("/ai/voices")
    assert voices.status_code == 200, voices.text
    voice_id = voices.json()["voices"][0]["id"]
    response = client.post(
        "/ai/voice",
        json={"text": "The moon is bright tonight.", "voice": voice_id, "tone": "clear"},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["duration"] > 0.4
    assert body["timing"] == "estimated"
    assert body["words"]
    audio = client.get(body["audioUrl"])
    assert audio.status_code == 200
    assert audio.content[:8]  # file bytes
    assert len(audio.content) > 1000


def test_stock_search_keeps_only_allowed_licences(monkeypatch):
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            200,
            json={
                "query": {
                    "pages": {
                        "1": {
                            "index": 1,
                            "title": "File:Allowed.jpg",
                            "imageinfo": [
                                {
                                    "url": "https://upload.wikimedia.org/allowed.jpg",
                                    "thumburl": "https://upload.wikimedia.org/allowed-thumb.jpg",
                                    "descriptionurl": "https://commons.wikimedia.org/wiki/File:Allowed.jpg",
                                    "mime": "image/jpeg",
                                    "extmetadata": {
                                        "LicenseShortName": {"value": "CC BY 4.0"},
                                        "Artist": {"value": "Ada"},
                                        "LicenseUrl": {"value": "https://creativecommons.org/licenses/by/4.0/"},
                                    },
                                }
                            ],
                        },
                        "2": {
                            "index": 2,
                            "title": "File:Blocked.jpg",
                            "imageinfo": [
                                {
                                    "url": "https://upload.wikimedia.org/blocked.jpg",
                                    "descriptionurl": "https://commons.wikimedia.org/wiki/File:Blocked.jpg",
                                    "extmetadata": {
                                        "LicenseShortName": {"value": "CC BY-NC 4.0"},
                                        "Artist": {"value": "Bob"},
                                    },
                                }
                            ],
                        },
                    }
                }
            },
        )

    real_client = httpx.Client

    def fake_client(*args, **kwargs):
        kwargs["transport"] = httpx.MockTransport(handler)
        return real_client(*args, **kwargs)

    monkeypatch.setattr("app.create_flow.httpx.Client", fake_client)
    response = client.get("/ai/stock", params={"q": "moon"})
    assert response.status_code == 200, response.text
    titles = [item["title"] for item in response.json()["items"]]
    assert titles == ["File:Allowed.jpg"]
