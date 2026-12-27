from pathlib import Path

from app.ffmpeg_builder import (
    clip_command,
    clip_filter,
    concat_command,
    concat_list,
    even,
    output_size,
    wrap_caption,
)
from app.models import Clip


def test_even_rounds_down_to_even():
    assert even(720) == 720
    assert even(721) == 720
    assert even(1080.9) == 1080


def test_output_sizes():
    assert output_size("9:16") == (720, 1280)
    assert output_size("1:1") == (720, 720)
    assert output_size("16:9") == (1280, 720)


def test_filter_includes_crop_and_speed():
    clip = Clip(file=0, start=1, end=3, speed=1.5, zoom=2, x=0.25, y=0.75)
    vf = clip_filter(clip, 720, 1280)
    assert "setpts=PTS/1.5" in vf
    assert "scale=1440:2560:force_original_aspect_ratio=increase" in vf
    assert "crop=720:1280:(iw-720)*0.25:(ih-1280)*0.75" in vf
    assert "drawtext" not in vf


def test_caption_adds_drawtext():
    clip = Clip(file=0, start=0, end=2, caption="Hello world")
    vf = clip_filter(
        clip,
        720,
        1280,
        caption_file=Path("/tmp/cap0.txt"),
        font_file="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    )
    assert "drawtext=textfile=/tmp/cap0.txt" in vf
    assert "fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf" in vf


def test_muted_clip_uses_silent_audio():
    clip = Clip(file=0, start=0.5, end=2.5, mute=True)
    cmd = clip_command(
        clip,
        Path("/tmp/src0"),
        Path("/tmp/part0.mp4"),
        width=720,
        height=1280,
        silent=True,
    )
    assert cmd[:8] == ["ffmpeg", "-y", "-ss", "0.5", "-t", "2.0", "-i", "/tmp/src0"]
    assert "anullsrc=r=48000:cl=stereo" in cmd
    assert "-shortest" in cmd
    assert cmd[-1] == "/tmp/part0.mp4"


def test_audible_clip_uses_atempo():
    clip = Clip(file=0, start=0, end=2, speed=0.5)
    cmd = clip_command(
        clip,
        Path("src.mp4"),
        Path("part.mp4"),
        width=1280,
        height=720,
        silent=False,
    )
    assert "atempo=0.5" in cmd
    assert "0:a:0" in cmd


def test_concat_helpers():
    listing = concat_list([Path("/tmp/part0.mp4"), Path("/tmp/part1.mp4")])
    assert listing == "file '/tmp/part0.mp4'\nfile '/tmp/part1.mp4'\n"
    cmd = concat_command(Path("/tmp/list.txt"), Path("/tmp/out.mp4"))
    assert cmd[0] == "ffmpeg"
    assert "concat" in cmd
    assert cmd[-1] == "/tmp/out.mp4"


def test_wrap_caption_narrow_for_720():
    wrapped = wrap_caption("one two three four five six seven", 720)
    assert "\n" in wrapped
