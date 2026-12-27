from __future__ import annotations

import os
import textwrap
from pathlib import Path

from .models import SIZES, Clip

FONT_CANDIDATES = (
    os.environ.get("FONT_FILE"),
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/System/Library/Fonts/Supplemental/Arial.ttf",
    "/Library/Fonts/Arial.ttf",
)


def even(value: float) -> int:
    return int(value / 2) * 2


def find_font() -> str | None:
    for candidate in FONT_CANDIDATES:
        if candidate and Path(candidate).is_file():
            return candidate
    return None


def wrap_caption(caption: str, width: int) -> str:
    limit = 24 if width == 720 else 44
    return "\n".join(textwrap.wrap(caption, limit))


def clip_filter(
    clip: Clip,
    width: int,
    height: int,
    caption_file: Path | None = None,
    font_file: str | None = None,
) -> str:
    scale_w = even(width * clip.zoom)
    scale_h = even(height * clip.zoom)
    vf = (
        f"setpts=PTS/{clip.speed},"
        f"scale={scale_w}:{scale_h}:force_original_aspect_ratio=increase,"
        f"crop={width}:{height}:(iw-{width})*{clip.x}:(ih-{height})*{clip.y},"
        "setsar=1,fps=30"
    )
    if caption_file is not None and clip.caption.strip():
        font = f":fontfile={font_file}" if font_file else ""
        vf += (
            f",drawtext=textfile={caption_file}:expansion=none{font}:"
            "fontsize=48:fontcolor=white:borderw=4:"
            "x=(w-text_w)/2:y=h*0.78-text_h/2"
        )
    return vf


def clip_command(
    clip: Clip,
    source: Path,
    output: Path,
    *,
    width: int,
    height: int,
    silent: bool,
    caption_file: Path | None = None,
    font_file: str | None = None,
) -> list[str]:
    vf = clip_filter(clip, width, height, caption_file, font_file)
    cmd = [
        "ffmpeg",
        "-y",
        "-ss",
        str(clip.start),
        "-t",
        str(clip.end - clip.start),
        "-i",
        str(source),
    ]
    if silent:
        cmd += [
            "-f",
            "lavfi",
            "-i",
            "anullsrc=r=48000:cl=stereo",
            "-map",
            "0:v:0",
            "-map",
            "1:a",
            "-shortest",
        ]
    else:
        cmd += [
            "-map",
            "0:v:0",
            "-map",
            "0:a:0",
            "-af",
            f"atempo={clip.speed}",
        ]
    cmd += [
        "-vf",
        vf,
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-ar",
        "48000",
        "-ac",
        "2",
        str(output),
    ]
    return cmd


def concat_list(parts: list[Path]) -> str:
    return "".join(f"file '{part}'\n" for part in parts)


def concat_command(listing: Path, output: Path) -> list[str]:
    return [
        "ffmpeg",
        "-y",
        "-f",
        "concat",
        "-safe",
        "0",
        "-i",
        str(listing),
        "-c",
        "copy",
        str(output),
    ]


def probe_audio_command(source: Path) -> list[str]:
    return [
        "ffprobe",
        "-v",
        "error",
        "-select_streams",
        "a",
        "-show_entries",
        "stream=index",
        "-of",
        "csv=p=0",
        str(source),
    ]


def output_size(ratio: str) -> tuple[int, int]:
    return SIZES[ratio]
