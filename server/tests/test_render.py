import json
import subprocess
from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app
from app.models import Project
from app.render import render_project

client = TestClient(app)
FFMPEG = "ffmpeg"
FFPROBE = "ffprobe"


def make_video(path: Path, seconds: float = 2, size: str = "640x360") -> None:
    subprocess.run(
        [
            FFMPEG, "-y",
            "-f", "lavfi", "-i", f"testsrc=duration={seconds}:size={size}:rate=30",
            "-f", "lavfi", "-i", f"sine=frequency=440:duration={seconds}",
            "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest",
            str(path),
        ],
        check=True,
        capture_output=True,
    )


def make_image(path: Path) -> None:
    subprocess.run(
        [FFMPEG, "-y", "-f", "lavfi", "-i", "color=c=red:s=640x360", "-frames:v", "1", str(path)],
        check=True,
        capture_output=True,
    )


def probe(path: Path) -> dict:
    raw = subprocess.run(
        [
            FFPROBE, "-v", "error",
            "-show_entries", "format=duration:stream=codec_type,width,height",
            "-of", "json", str(path),
        ],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    return json.loads(raw)


def test_health():
    body = client.get("/health").json()
    assert body["status"] == "ok"
    assert body["monitoring"] == "off"


def test_rejects_bad_project():
    response = client.post(
        "/render",
        data={"project": json.dumps({"version": 1, "ratio": "9:16", "video": []})},
        files=[("files", ("a.mp4", b"not-a-video", "video/mp4"))],
    )
    assert response.status_code == 400


def test_render_video_and_image(tmp_path: Path):
    video = tmp_path / "clip.mp4"
    image = tmp_path / "still.jpg"
    make_video(video, 2)
    make_image(image)
    project = Project(
        version=1,
        ratio="9:16",
        resolution="720p",
        video=[
            {"file": 0, "kind": "video", "duration": 1.5, "sourceStart": 0.2},
            {"file": 1, "kind": "image", "duration": 1.0, "transition": "cut"},
        ],
        text=[{"text": "Hello", "timelineStart": 0, "duration": 1.5}],
    )
    url = render_project(
        project,
        [("clip.mp4", video.read_bytes()), ("still.jpg", image.read_bytes())],
    )
    output = Path("out") / Path(url).name
    info = probe(output)
    video_stream = next(s for s in info["streams"] if s["codec_type"] == "video")
    audio_stream = next(s for s in info["streams"] if s["codec_type"] == "audio")
    assert video_stream["width"] == 720
    assert video_stream["height"] == 1280
    assert audio_stream["codec_type"] == "audio"
    duration = float(info["format"]["duration"])
    assert 2.2 <= duration <= 2.8
    output.unlink(missing_ok=True)


def test_render_1080_square(tmp_path: Path):
    video = tmp_path / "clip.mp4"
    make_video(video, 1.2)
    project = Project(
        version=1,
        ratio="1:1",
        resolution="1080p",
        video=[{"file": 0, "kind": "video", "duration": 1.0}],
    )
    url = render_project(project, [("clip.mp4", video.read_bytes())])
    output = Path("out") / Path(url).name
    info = probe(output)
    video_stream = next(s for s in info["streams"] if s["codec_type"] == "video")
    assert video_stream["width"] == 1080
    assert video_stream["height"] == 1080
    output.unlink(missing_ok=True)
