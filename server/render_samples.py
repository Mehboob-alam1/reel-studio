"""Render short sample videos with the Reel Studio pipeline.

These samples use original drawings and the system voice. They are not AI images.
"""

from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from app.models import Project
from app.render import OUT, render_project
from app.templates import SAMPLE_DIR, STARTER_TEMPLATES

ROOT = Path(__file__).resolve().parent
FONT = ROOT / "fonts" / "NotoSans-Regular.ttf"

BACKGROUNDS = {
    "cinematic": "0x181c28",
    "dark comic": "0x1c1018",
    "black and white noir": "0x0c0c0c",
    "hand-drawn doodle": "0xece4d2",
    "clay animation": "0xc48460",
    "realistic": "0x080c1c",
    "classical painting": "0x483424",
    "watercolour": "0xbaced6",
    "flat cartoon": "0x4084c4",
    "soft 3D": "0xa88cb0",
    "minimal ink": "0xf4f4f0",
    "stickman": "0xfafafa",
}


def _escape(text: str) -> str:
    return text.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\\'")


def draw_sample(template: dict, path: Path) -> None:
    style = template["style"]
    colour = BACKGROUNDS.get(style, "0x1e1e1e")
    ink = "black" if style in {"hand-drawn doodle", "minimal ink", "stickman"} else "white"
    filters = [
        f"drawtext=fontfile={FONT}:text='{_escape(template['name'])}':x=48:y=64:fontsize=42:fontcolor={ink}",
        f"drawtext=fontfile={FONT}:text='{_escape(template['niche'])}':x=48:y=120:fontsize=28:fontcolor={ink}",
    ]
    if style == "stickman":
        filters += [
            "drawbox=x=330:y=280:w=60:h=60:color=black:t=6",
            "drawbox=x=356:y=340:w=8:h=280:color=black:t=fill",
            "drawbox=x=250:y=430:w=220:h=8:color=black:t=fill",
            "drawbox=x=280:y=620:w=8:h=220:color=black:t=fill",
            "drawbox=x=432:y=620:w=8:h=220:color=black:t=fill",
        ]
    elif style == "black and white noir":
        filters.append("drawbox=x=180:y=360:w=360:h=520:color=white:t=8")
    else:
        filters.append(f"drawbox=x=160:y=420:w=400:h=420:color={ink}:t=6")
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-f",
            "lavfi",
            "-i",
            f"color=c={colour}:s=720x1280",
            "-vf",
            ",".join(filters),
            "-frames:v",
            "1",
            str(path),
        ],
        check=True,
        capture_output=True,
    )


def _duration(path: Path) -> float:
    output = subprocess.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(path),
        ],
        text=True,
    )
    return max(0.8, float(output.strip()))


def render_one(template: dict) -> Path:
    SAMPLE_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        still = tmp / "still.png"
        speech = tmp / "voice.aiff"
        voice = tmp / "voice.wav"
        draw_sample(template, still)
        line = f"{template['name']}. {template['niche']}."
        subprocess.run(
            ["say", "-v", template["voice"], "-o", str(speech), line],
            check=True,
        )
        subprocess.run(
            ["ffmpeg", "-y", "-i", str(speech), str(voice)],
            check=True,
            capture_output=True,
        )
        duration = _duration(voice)
        project = Project(
            ratio=template["aspectRatio"],
            resolution="720p",
            video=[
                {
                    "kind": "image",
                    "file": 0,
                    "duration": duration,
                    "sourceLength": duration,
                    "motion": template["motion"],
                    "transition": template["transition"],
                }
            ],
            text=[
                {
                    "text": template["name"],
                    "duration": duration,
                    "style": {"preset": template["captionStyle"]},
                }
            ],
            voice=[
                {
                    "file": 1,
                    "role": "voice",
                    "duration": duration,
                    "sourceLength": duration,
                }
            ],
        )
        url = render_project(
            project,
            [("still.png", still.read_bytes()), ("voice.wav", voice.read_bytes())],
        )
        rendered = OUT / Path(url).name
        output = SAMPLE_DIR / f"{template['id']}.mp4"
        shutil.copyfile(rendered, output)
        rendered.unlink(missing_ok=True)
        return output


def main() -> None:
    for template in STARTER_TEMPLATES:
        path = render_one(template)
        print(path)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(error, file=sys.stderr)
        raise
