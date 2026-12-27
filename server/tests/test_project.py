import pytest
from pydantic import ValidationError

from app.models import Clip, Project


def test_project_accepts_valid_clip():
    project = Project(
        ratio="9:16",
        clips=[{"file": 0, "start": 0, "end": 2.5, "caption": "Hi"}],
    )
    assert project.clips[0].speed == 1
    project.validate_file_indexes(1)


def test_end_must_be_after_start():
    with pytest.raises(ValidationError):
        Clip(file=0, start=3, end=3)


def test_clip_must_be_long_enough():
    with pytest.raises(ValidationError):
        Clip(file=0, start=0, end=0.1)


def test_unsupported_ratio():
    with pytest.raises(ValidationError):
        Project(ratio="2:1", clips=[{"file": 0, "start": 0, "end": 1}])


def test_file_index_must_exist():
    project = Project(ratio="1:1", clips=[{"file": 2, "start": 0, "end": 1}])
    with pytest.raises(ValueError, match="out of range"):
        project.validate_file_indexes(1)


def test_speed_bounds():
    with pytest.raises(ValidationError):
        Clip(file=0, start=0, end=1, speed=3)
