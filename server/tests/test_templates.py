from fastapi.testclient import TestClient

from app.ffmpeg_builder import clip_filter
from app.models import MediaClip
from app.templates import STARTER_TEMPLATES, consistency_prompt, image_quote
from app.main import app

client = TestClient(app)


def test_starter_templates_cover_the_requested_niches():
    niches = {item["niche"] for item in STARTER_TEMPLATES}
    assert niches == {
        "Personal drama stories",
        "Scary stories",
        "Unsolved mysteries",
        "History and what-ifs",
        "Fun facts",
        "Space and science",
        "Stoicism and motivation",
        "Sleep stories",
        "Money explained",
        "Kindness stories",
        "Heists and scams",
        "Stick figure stories",
    }
    assert len(STARTER_TEMPLATES) == 12
    banned = ("disney", "pixar", "ghibli", "marvel")
    for item in STARTER_TEMPLATES:
        blob = " ".join(str(value).lower() for value in item.values())
        assert not any(word in blob for word in banned)


def test_image_quote_without_a_key():
    quote = client.get("/ai/images/quote", params={"count": 3})
    assert quote.status_code == 200
    body = quote.json()
    assert body["sceneCount"] == 3
    assert body["ready"] is False
    assert "OPENAI_API_KEY" in body["note"]


def test_template_list_reads_firestore():
    import os

    import pytest

    if not os.getenv("FIRESTORE_EMULATOR_HOST"):
        pytest.skip("Firestore emulator is not running")
    from seed_templates import main as seed

    seed()
    listed = client.get("/templates")
    assert listed.status_code == 200
    body = listed.json()
    assert body["source"] == "firestore"
    ids = {item["id"] for item in body["items"]}
    assert {item["id"] for item in STARTER_TEMPLATES} <= ids
    assert all(item.get("enabled") is True for item in body["items"])


def test_image_generation_refuses_without_a_key():
    response = client.post(
        "/ai/images",
        json={"scene": "a quiet street", "character": "a baker", "artStyle": "flat cartoon"},
    )
    assert response.status_code == 503


def test_consistency_prompt_repeats_character_and_style():
    prompt = consistency_prompt(
        art_style="flat cartoon",
        character="a baker in a blue coat",
        scene="the baker opens the shop",
    )
    assert "a baker in a blue coat" in prompt
    assert "flat cartoon" in prompt
    assert "same character" in prompt


def test_image_motion_adds_zoompan():
    clip = MediaClip(file=0, kind="image", duration=3, motion="zoom")
    assert "zoompan=" in clip_filter(clip, 720, 1280)
    still = MediaClip(file=0, kind="image", duration=3)
    assert "zoompan=" not in clip_filter(still, 720, 1280)


def test_image_quote_helper_scales_with_scene_count():
    quote = image_quote(2)
    assert quote["sceneCount"] == 2
