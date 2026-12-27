from pathlib import Path

from app.ffmpeg_builder import (
    clip_filter,
    concat_command,
    concat_list,
    even,
    image_command,
    size_for,
    video_command,
    xfade_command,
)
from app.models import MediaClip


def test_even_rounds_down_to_even():
    assert even(720) == 720
    assert even(721) == 720


def test_output_sizes():
    assert size_for("9:16", "720p") == (720, 1280)
    assert size_for("16:9", "1080p") == (1920, 1080)


def test_filter_includes_crop_speed_rotate_flip():
    clip = MediaClip(
        file=0,
        duration=2,
        speed=1.5,
        zoom=2,
        x=0.25,
        y=0.75,
        rotate=90,
        flipH=True,
    )
    vf = clip_filter(clip, 720, 1280)
    assert "setpts=PTS/1.5" in vf
    assert "hflip" in vf
    assert "transpose=1" in vf
    assert "crop=720:1280:(iw-720)*0.25:(ih-1280)*0.75" in vf


def test_image_command_loops():
    clip = MediaClip(file=0, kind="image", duration=3)
    cmd = image_command(clip, Path("/tmp/pic.jpg"), Path("/tmp/part.mp4"), 720, 1280)
    assert "-loop" in cmd
    assert "anullsrc=r=48000:cl=stereo" in cmd


def test_video_command_trims_source():
    clip = MediaClip(file=0, duration=2, sourceStart=1.5, speed=1, volume=0.5)
    cmd = video_command(
        clip,
        Path("/tmp/src.mp4"),
        Path("/tmp/part.mp4"),
        width=720,
        height=1280,
        silent=False,
    )
    assert cmd[2:6] == ["-ss", "1.500", "-t", "2.000"]
    assert any(part == "volume=0.5" or part.endswith("volume=0.5") or "volume=0.5" in part for part in cmd)


def test_xfade_and_concat_helpers():
    cmd = xfade_command(
        Path("/tmp/a.mp4"),
        Path("/tmp/b.mp4"),
        Path("/tmp/out.mp4"),
        transition="slide",
        offset=1.6,
    )
    assert "xfade=transition=slideleft" in cmd[cmd.index("-filter_complex") + 1]
    listing = concat_list([Path("/tmp/part0.mp4"), Path("/tmp/part1.mp4")])
    assert listing == "file '/tmp/part0.mp4'\nfile '/tmp/part1.mp4'\n"
    assert concat_command(Path("/tmp/list.txt"), Path("/tmp/out.mp4"))[-1] == "/tmp/out.mp4"
