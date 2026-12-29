from __future__ import annotations

import os
from pathlib import Path

from .models import MediaClip, output_size

FONT_CANDIDATES = (
    os.environ.get("FONT_FILE"),
    str(Path(__file__).resolve().parents[1] / "fonts" / "NotoSans-Regular.ttf"),
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/System/Library/Fonts/Supplemental/Arial.ttf",
    "/Library/Fonts/Arial.ttf",
)
URDU_FONT_CANDIDATES = (
    os.environ.get("URDU_FONT_FILE"),
    str(Path(__file__).resolve().parents[1] / "fonts" / "NotoNastaliqUrdu-Regular.ttf"),
)


def even(value: float) -> int:
    return max(2, int(value / 2) * 2)


def find_font(candidates: tuple[str | None, ...] = FONT_CANDIDATES) -> str | None:
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return candidate
    return None


def clip_filter(clip: MediaClip, width: int, height: int) -> str:
    parts: list[str] = []
    if clip.kind == "video":
        parts.append(f"setpts=PTS/{clip.speed}")
    if clip.flipH:
        parts.append("hflip")
    if clip.flipV:
        parts.append("vflip")
    if clip.rotate == 90:
        parts.append("transpose=1")
    elif clip.rotate == 180:
        parts.append("transpose=1,transpose=1")
    elif clip.rotate == 270:
        parts.append("transpose=2")
    scale_w = even(width * clip.zoom)
    scale_h = even(height * clip.zoom)
    parts += [
        f"scale={scale_w}:{scale_h}:force_original_aspect_ratio=increase",
        f"crop={width}:{height}:(iw-{width})*{clip.x}:(ih-{height})*{clip.y}",
        "setsar=1",
        "fps=30",
        "format=yuv420p",
    ]
    if clip.kind == "image" and clip.motion in {"zoom", "pan"}:
        frames = max(1, int(round(clip.duration * 30)))
        if clip.motion == "zoom":
            parts.append(
                "zoompan="
                f"z='min(1+0.12*on/{frames},1.12)':"
                "x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':"
                f"d=1:s={width}x{height}:fps=30"
            )
        else:
            parts.append(
                "zoompan="
                "z='1.08':"
                f"x='(iw-iw/zoom)*on/{frames}':y='ih/2-(ih/zoom/2)':"
                f"d=1:s={width}x{height}:fps=30"
            )
    return ",".join(parts)


def image_command(
    clip: MediaClip, source: Path, output: Path, width: int, height: int
) -> list[str]:
    return [
        "ffmpeg",
        "-y",
        "-loop",
        "1",
        "-t",
        f"{clip.duration:.3f}",
        "-i",
        str(source),
        "-f",
        "lavfi",
        "-i",
        "anullsrc=r=48000:cl=stereo",
        "-vf",
        clip_filter(clip, width, height),
        "-map",
        "0:v:0",
        "-map",
        "1:a",
        "-shortest",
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


def video_command(
    clip: MediaClip,
    source: Path,
    output: Path,
    *,
    width: int,
    height: int,
    silent: bool,
) -> list[str]:
    cmd = [
        "ffmpeg",
        "-y",
        "-ss",
        f"{clip.sourceStart:.3f}",
        "-t",
        f"{clip.duration * clip.speed:.3f}",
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
        audio_filter = None
    else:
        cmd += ["-map", "0:v:0", "-map", "0:a:0"]
        filters = [f"atempo={clip.speed}", f"volume={clip.volume}"]
        audio_filter = ",".join(filters)
    cmd += [
        "-vf",
        clip_filter(clip, width, height),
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
    ]
    if audio_filter:
        cmd += ["-af", audio_filter]
    cmd.append(str(output))
    return cmd


def xfade_command(
    left: Path,
    right: Path,
    output: Path,
    *,
    transition: str,
    offset: float,
    duration: float = 0.4,
) -> list[str]:
    kind = {
        "fade": "fade",
        "crossfade": "fade",
        "slide": "slideleft",
        "cut": "fade",
    }[transition]
    return [
        "ffmpeg",
        "-y",
        "-i",
        str(left),
        "-i",
        str(right),
        "-filter_complex",
        f"[0:v][1:v]xfade=transition={kind}:duration={duration}:offset={offset:.3f}[v];"
        f"[0:a][1:a]acrossfade=d={duration}[a]",
        "-map",
        "[v]",
        "-map",
        "[a]",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        str(output),
    ]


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


def size_for(ratio: str, resolution: str) -> tuple[int, int]:
    return output_size(ratio, resolution)
