from __future__ import annotations

import json
import subprocess
import tempfile
import threading
import uuid
from pathlib import Path

from fastapi import HTTPException

from .ffmpeg_builder import (
    URDU_FONT_CANDIDATES,
    concat_command,
    concat_list,
    find_font,
    image_command,
    probe_audio_command,
    size_for,
    video_command,
    xfade_command,
)
from .models import AudioClip, Project, TextClip

OUT = Path("out")
OUT.mkdir(exist_ok=True)

_jobs: dict[str, dict] = {}
_lock = threading.Lock()


def run(args: list[str], timeout: int = 300) -> str:
    return subprocess.run(
        args, check=True, capture_output=True, text=True, timeout=timeout
    ).stdout


def _set_job(job_id: str, **fields) -> None:
    with _lock:
        _jobs[job_id].update(fields)


def _public_job(job: dict) -> dict:
    return {
        "id": job["id"],
        "status": job["status"],
        "progress": job["progress"],
        "url": job["url"],
        "error": job["error"],
    }


def _owned_job(job_id: str, uid: str | None) -> dict:
    job = _jobs.get(job_id)
    if not job:
        raise HTTPException(404, "Job not found")
    if uid is not None and job.get("owner") not in {None, uid}:
        raise HTTPException(404, "Job not found")
    return job


def get_job(job_id: str, uid: str | None = None) -> dict:
    with _lock:
        return _public_job(_owned_job(job_id, uid))


def list_jobs(*, status: str | None = None) -> list[dict]:
    with _lock:
        items = []
        for job in _jobs.values():
            if status and job.get("status") != status:
                continue
            items.append(
                {
                    "id": job["id"],
                    "status": job["status"],
                    "progress": job["progress"],
                    "error": job.get("error"),
                    "ownerId": job.get("owner"),
                }
            )
    return items


def record_job_summary(job_id: str, *, status: str, error: str | None, owner: str | None) -> None:
    import os

    from .create_flow import service_account_configured

    if not (
        os.getenv("FIRESTORE_EMULATOR_HOST") or service_account_configured()
    ):
        return
    if not os.getenv("FIREBASE_PROJECT_ID"):
        return
    try:
        from .create_flow import ensure_firebase_app
        from firebase_admin import firestore

        ensure_firebase_app()
        firestore.client().collection("jobs").document(job_id).set(
            {
                "ownerId": owner,
                "status": status,
                "error": error,
            },
            merge=True,
        )
    except Exception:
        return


def cancel_job(job_id: str, uid: str | None = None) -> dict:
    with _lock:
        job = _owned_job(job_id, uid)
        job["cancel"] = True
        if job["status"] in {"queued", "running"}:
            job["status"] = "cancelled"
        return _public_job(job)


def job_file(job_id: str, key: str) -> Path:
    with _lock:
        job = _jobs.get(job_id)
        if not job or job.get("download_key") != key or not job.get("output"):
            raise HTTPException(404, "Job not found")
        path = Path(job["output"])
    if not path.exists():
        raise HTTPException(404, "Render file is gone")
    return path


def start_job(
    project_json: str,
    blobs: list[tuple[str, bytes]],
    uid: str = "local-user",
    private_download: bool = False,
) -> dict:
    try:
        project = Project(**json.loads(project_json))
        project.validate_file_indexes(len(blobs))
    except Exception as error:
        raise HTTPException(400, f"Invalid project: {error}") from error

    job_id = uuid.uuid4().hex
    download_key = uuid.uuid4().hex
    with _lock:
        _jobs[job_id] = {
            "id": job_id,
            "status": "queued",
            "progress": 0.0,
            "url": None,
            "error": None,
            "cancel": False,
            "owner": uid,
            "download_key": download_key,
            "private_download": private_download,
            "output": None,
        }
    thread = threading.Thread(
        target=_run_job, args=(job_id, project, blobs), daemon=True
    )
    thread.start()
    from .create_flow import log_render

    log_render(
        uid,
        seconds=project.duration,
        resolution=project.resolution,
        ratio=project.ratio,
    )
    return get_job(job_id, uid)


def _cancelled(job_id: str) -> bool:
    with _lock:
        return bool(_jobs[job_id].get("cancel"))


def _run_job(job_id: str, project: Project, blobs: list[tuple[str, bytes]]) -> None:
    _set_job(job_id, status="running", progress=0.05)
    try:
        url = render_project(project, blobs, job_id)
        if _cancelled(job_id):
            _set_job(job_id, status="cancelled", progress=0)
            from .billing import refund_job

            refund_job(job_id)
            return
        with _lock:
            job = _jobs[job_id]
            output = str(OUT / Path(url).name)
            if job.get("private_download"):
                url = f"/jobs/{job_id}/file?key={job['download_key']}"
            job.update(
                status="done",
                progress=1,
                url=url,
                output=output,
            )
    except Exception as error:
        if _cancelled(job_id):
            _set_job(job_id, status="cancelled")
        else:
            _set_job(job_id, status="failed", error=str(error))
            with _lock:
                owner = _jobs[job_id].get("owner")
            record_job_summary(
                job_id,
                status="failed",
                error=str(error),
                owner=owner,
            )
        from .billing import refund_job

        refund_job(job_id)


def render_project(
    project: Project, blobs: list[tuple[str, bytes]], job_id: str | None = None
) -> str:
    width, height = size_for(project.ratio, project.resolution)
    font = find_font()
    urdu_font = find_font(URDU_FONT_CANDIDATES) or font
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        sources: list[Path] = []
        for index, (name, data) in enumerate(blobs):
            suffix = Path(name).suffix or ".bin"
            path = tmp / f"src{index}{suffix}"
            path.write_bytes(data)
            sources.append(path)

        parts: list[Path] = []
        clips = sorted(project.video, key=lambda clip: clip.timelineStart)
        for index, clip in enumerate(clips):
            if job_id and _cancelled(job_id):
                raise RuntimeError("cancelled")
            source = sources[clip.file]
            part = tmp / f"part{index}.mp4"
            if clip.kind == "image":
                run(image_command(clip, source, part, width, height))
            else:
                audio = run(probe_audio_command(source)).strip()
                silent = clip.volume <= 0 or not audio
                run(
                    video_command(
                        clip,
                        source,
                        part,
                        width=width,
                        height=height,
                        silent=silent,
                    )
                )
            parts.append(part)
            if job_id:
                _set_job(job_id, progress=0.1 + 0.5 * (index + 1) / max(len(clips), 1))

        timeline = _join_parts(tmp, parts, clips)
        if project.text:
            timeline = _burn_text(tmp, timeline, project.text, width, height, font, urdu_font)
        if project.voice or project.music:
            timeline = _mix_audio(tmp, timeline, project, sources)
        name = f"{uuid.uuid4().hex}.mp4"
        dest = OUT / name
        dest.write_bytes(timeline.read_bytes())
        if job_id:
            _set_job(job_id, progress=0.95)
        return f"/out/{name}"


def _join_parts(tmp: Path, parts: list[Path], clips: list) -> Path:
    if len(parts) == 1:
        return parts[0]
    current = parts[0]
    elapsed = clips[0].duration
    for index in range(1, len(parts)):
        transition = clips[index - 1].transition
        output = tmp / f"join{index}.mp4"
        if transition == "cut":
            listing = tmp / f"list{index}.txt"
            listing.write_text(concat_list([current, parts[index]]))
            run(concat_command(listing, output))
            elapsed += clips[index].duration
        else:
            fade = min(0.4, clips[index - 1].duration / 2, clips[index].duration / 2)
            offset = max(elapsed - fade, 0)
            run(
                xfade_command(
                    current,
                    parts[index],
                    output,
                    transition=transition,
                    offset=offset,
                    duration=fade,
                )
            )
            elapsed = elapsed + clips[index].duration - fade
        current = output
    return current


def _escape_drawtext(text: str) -> str:
    return (
        text.replace("\\", "\\\\")
        .replace(":", "\\:")
        .replace("'", "\\'")
        .replace("%", "\\%")
    )


def _text_y(position: str) -> str:
    return {"top": "h*0.12", "center": "(h-text_h)/2", "bottom": "h*0.78-text_h/2"}[
        position
    ]


def _burn_text(
    tmp: Path,
    source: Path,
    texts: list[TextClip],
    width: int,
    height: int,
    font: str | None,
    urdu_font: str | None,
) -> Path:
    filters = []
    for index, clip in enumerate(texts):
        if not clip.text.strip():
            continue
        preset = clip.style.preset
        use_urdu = preset == "rtl" or clip.style.font in {
            "Noto Nastaliq Urdu",
            "Noto Naskh Arabic",
        }
        font_file = urdu_font if use_urdu else font
        font_opt = f":fontfile={font_file}" if font_file else ""
        color = clip.style.color.lstrip("#")
        start = clip.timelineStart
        end = clip.timelineStart + clip.duration
        size = int(clip.style.fontSize)
        border = 3
        position = clip.style.position
        if preset == "punch":
            size = min(120, int(size * 1.25))
            position = "center"
        elif preset == "banner":
            position = "top"
        elif preset == "outline":
            border = 7
        elif preset == "soft":
            size = max(12, int(size * 0.8))
        word_mode = preset in {"highlight", "karaoke", "stack"} or (
            preset == "highlight" and clip.style.wordHighlight
        )
        if preset == "line":
            word_mode = False
        if word_mode and clip.words:
            shown: list[str] = []
            for word in clip.words:
                highlight = clip.style.highlightColor.lstrip("#")
                label = word.text
                if preset == "stack":
                    shown.append(word.text)
                    label = " ".join(shown)
                filters.append(
                    "drawtext="
                    f"text='{_escape_drawtext(label)}'{font_opt}:"
                    f"fontsize={size}:fontcolor=0x{highlight}:"
                    f"borderw={border}:x=(w-text_w)/2:y={_text_y(position)}:"
                    f"enable='between(t,{word.start:.3f},{word.end:.3f})'"
                )
        else:
            filters.append(
                "drawtext="
                f"text='{_escape_drawtext(clip.text)}'{font_opt}:"
                f"fontsize={size}:fontcolor=0x{color}:"
                f"borderw={border}:x=(w-text_w)/2:y={_text_y(position)}:"
                f"enable='between(t,{start:.3f},{end:.3f})'"
            )
    if not filters:
        return source
    output = tmp / "text.mp4"
    run(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(source),
            "-vf",
            ",".join(filters),
            "-c:v",
            "libx264",
            "-preset",
            "veryfast",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "copy",
            str(output),
        ]
    )
    return output


def _audio_chain(clip: AudioClip, input_index: int, label: str) -> str:
    delay_ms = int(clip.timelineStart * 1000)
    filters = [
        f"atrim=start={clip.sourceStart}:duration={clip.duration if not clip.loop else clip.sourceLength}",
        "asetpts=PTS-STARTPTS",
        f"volume={clip.volume}",
    ]
    if clip.loop:
        filters.append("aloop=loop=-1:size=2e9")
        filters.append(f"atrim=duration={clip.duration}")
    if clip.fadeIn > 0:
        filters.append(f"afade=t=in:st=0:d={clip.fadeIn}")
    if clip.fadeOut > 0:
        start = max(clip.duration - clip.fadeOut, 0)
        filters.append(f"afade=t=out:st={start}:d={clip.fadeOut}")
    filters.append(f"adelay={delay_ms}|{delay_ms}")
    return f"[{input_index}:a]{','.join(filters)}[{label}]"


def _mix_audio(
    tmp: Path, video: Path, project: Project, sources: list[Path]
) -> Path:
    inputs = ["-i", str(video)]
    chains = ["[0:a]anull[base]"]
    labels = ["[base]"]
    next_index = 1
    voice_labels = []
    for clip in project.voice:
        inputs += ["-i", str(sources[clip.file])]
        label = f"v{next_index}"
        chains.append(_audio_chain(clip, next_index, label))
        voice_labels.append(f"[{label}]")
        labels.append(f"[{label}]")
        next_index += 1
    for clip in project.music:
        inputs += ["-i", str(sources[clip.file])]
        label = f"m{next_index}"
        chains.append(_audio_chain(clip, next_index, label))
        music_label = f"[{label}]"
        if clip.duckUnderVoice and voice_labels:
            ducked = f"d{next_index}"
            chains.append(
                f"{''.join(voice_labels)}amix=inputs={len(voice_labels)}:normalize=0[voicebed]"
                if len(voice_labels) > 1
                else f"{voice_labels[0]}anull[voicebed]"
            )
            chains.append(
                f"{music_label}[voicebed]sidechaincompress=threshold=0.05:ratio=8:attack=20:release=250[{ducked}]"
            )
            labels.append(f"[{ducked}]")
        else:
            labels.append(music_label)
        next_index += 1
    chains.append(
        f"{''.join(labels)}amix=inputs={len(labels)}:duration=first:dropout_transition=0[aout]"
    )
    output = tmp / "mix.mp4"
    run(
        [
            "ffmpeg",
            "-y",
            *inputs,
            "-filter_complex",
            ";".join(chains),
            "-map",
            "0:v",
            "-map",
            "[aout]",
            "-c:v",
            "copy",
            "-c:a",
            "aac",
            "-shortest",
            str(output),
        ]
    )
    return output


def render_sync(project_json: str, blobs: list[tuple[str, bytes]]) -> dict[str, str]:
    try:
        project = Project(**json.loads(project_json))
        project.validate_file_indexes(len(blobs))
        return {"url": render_project(project, blobs)}
    except (ValueError, KeyError, IndexError, json.JSONDecodeError) as error:
        raise HTTPException(400, f"Invalid project: {error}") from error
    except subprocess.SubprocessError as error:
        raise HTTPException(500, "Video processing failed") from error
