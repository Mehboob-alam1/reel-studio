import pytest
from pydantic import ValidationError

from app.models import MediaClip, Project, output_size


def sample(**overrides):
    data = {
        "version": 1,
        "ratio": "9:16",
        "resolution": "720p",
        "video": [
            {
                "file": 0,
                "kind": "video",
                "duration": 2.5,
                "sourceStart": 0,
            }
        ],
    }
    data.update(overrides)
    return data


def test_project_accepts_v1():
    project = Project(**sample())
    project.validate_file_indexes(1)
    assert project.video[0].speed == 1


def test_rejects_unknown_version():
    with pytest.raises(ValidationError):
        Project(**sample(version=2))


def test_clip_must_be_long_enough():
    with pytest.raises(ValidationError):
        MediaClip(file=0, duration=0.1)


def test_unsupported_ratio():
    with pytest.raises(ValidationError):
        Project(**sample(ratio="2:1"))


def test_file_index_must_exist():
    project = Project(**sample(video=[{"file": 2, "duration": 1}]))
    with pytest.raises(ValueError, match="out of range"):
        project.validate_file_indexes(1)


def test_1080p_sizes():
    assert output_size("9:16", "1080p") == (1080, 1920)
    assert output_size("1:1", "720p") == (720, 720)
    assert output_size("16:9", "1080p") == (1920, 1080)
