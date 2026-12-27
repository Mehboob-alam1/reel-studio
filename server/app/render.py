import json
import subprocess
import tempfile
import uuid
from pathlib import Path

from fastapi import HTTPException, UploadFile

from .ffmpeg_builder import (
    clip_command,
    concat_command,
    concat_list,
    find_font,
    output_size,
    probe_audio_command,
    wrap_caption,
)
from .models import Project

OUT = Path("out")
OUT.mkdir(exist_ok=True)


def run(args: list[str]) -> str:
    return subprocess.run(
        args, check=True, capture_output=True, text=True, timeout=300
    ).stdout


def render_project(project_json: str, files: list[UploadFile]) -> dict[str, str]:
    try:
        project = Project(**json.loads(project_json))
        project.validate_file_indexes(len(files))
        width, height = output_size(project.ratio)
        font_file = find_font()
        with tempfile.TemporaryDirectory() as tmp_name:
            tmp = Path(tmp_name)
            sources: list[Path] = []
            for index, upload in enumerate(files):
                path = tmp / f"src{index}"
                path.write_bytes(upload.file.read())
                sources.append(path)
            parts: list[Path] = []
            for index, clip in enumerate(project.clips):
                source = sources[clip.file]
                audio = run(probe_audio_command(source)).strip()
                silent = clip.mute or not audio
                caption_file = None
                if clip.caption.strip():
                    caption_file = tmp / f"cap{index}.txt"
                    caption_file.write_text(wrap_caption(clip.caption, width))
                part = tmp / f"part{index}.mp4"
                run(
                    clip_command(
                        clip,
                        source,
                        part,
                        width=width,
                        height=height,
                        silent=silent,
                        caption_file=caption_file,
                        font_file=font_file,
                    )
                )
                parts.append(part)
            listing = tmp / "list.txt"
            listing.write_text(concat_list(parts))
            name = f"{uuid.uuid4().hex}.mp4"
            run(concat_command(listing, OUT / name))
        return {"url": f"/out/{name}"}
    except (ValueError, KeyError, IndexError, json.JSONDecodeError) as error:
        raise HTTPException(400, f"Invalid project: {error}") from error
    except subprocess.SubprocessError as error:
        raise HTTPException(500, "Video processing failed") from error
