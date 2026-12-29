from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator

RATIOS = ("9:16", "1:1", "16:9")
RESOLUTIONS = ("720p", "1080p")
TRANSITIONS = ("cut", "fade", "crossfade", "slide")


def output_size(ratio: str, resolution: str) -> tuple[int, int]:
    scale = 1.5 if resolution == "1080p" else 1.0
    base = {"9:16": (720, 1280), "1:1": (720, 720), "16:9": (1280, 720)}[ratio]
    return int(base[0] * scale), int(base[1] * scale)


CAPTION_PRESETS = (
    "highlight",
    "line",
    "stack",
    "karaoke",
    "punch",
    "banner",
    "outline",
    "soft",
    "rtl",
)


class CaptionStyle(BaseModel):
    font: str = "Noto Sans"
    color: str = "#FFFFFF"
    highlightColor: str = "#FFE14A"
    position: Literal["top", "center", "bottom"] = "bottom"
    fontSize: float = Field(48, ge=12, le=120)
    wordHighlight: bool = True
    preset: str = "highlight"

    @field_validator("preset")
    @classmethod
    def preset_supported(cls, value: str) -> str:
        if value not in CAPTION_PRESETS:
            raise ValueError(f"unsupported caption preset: {value}")
        return value


class TextWord(BaseModel):
    text: str
    start: float = Field(ge=0)
    end: float = Field(gt=0)


class AssetSource(BaseModel):
    provider: str
    url: str = ""
    pageUrl: str = ""
    author: str = ""
    license: str = ""
    licenseUrl: str = ""
    title: str = ""


class MediaClip(BaseModel):
    id: str = ""
    kind: Literal["video", "image"] = "video"
    file: int = Field(ge=0)
    source: AssetSource | None = None
    timelineStart: float = Field(0, ge=0)
    duration: float = Field(gt=0)
    sourceStart: float = Field(0, ge=0)
    sourceLength: float = Field(0, ge=0)
    speed: float = Field(1, ge=0.5, le=2)
    zoom: float = Field(1, ge=1, le=3)
    x: float = Field(0.5, ge=0, le=1)
    y: float = Field(0.5, ge=0, le=1)
    rotate: int = 0
    flipH: bool = False
    flipV: bool = False
    volume: float = Field(1, ge=0, le=2)
    transition: Literal["cut", "fade", "crossfade", "slide"] = "cut"
    motion: Literal["none", "zoom", "pan"] = "none"

    @field_validator("rotate")
    @classmethod
    def rotate_right_angle(cls, value: int) -> int:
        if value not in (0, 90, 180, 270):
            raise ValueError("rotate must be 0, 90, 180 or 270")
        return value

    @model_validator(mode="after")
    def duration_ok(self):
        if self.duration < 0.2:
            raise ValueError("clip must be at least 0.2 seconds")
        return self


class TextClip(BaseModel):
    id: str = ""
    text: str = Field("", max_length=500)
    timelineStart: float = Field(0, ge=0)
    duration: float = Field(2, gt=0)
    style: CaptionStyle = Field(default_factory=CaptionStyle)
    words: list[TextWord] = Field(default_factory=list)


class AudioClip(BaseModel):
    id: str = ""
    file: int = Field(ge=0)
    role: Literal["voice", "music"] = "music"
    timelineStart: float = Field(0, ge=0)
    duration: float = Field(gt=0)
    sourceStart: float = Field(0, ge=0)
    sourceLength: float = Field(0, ge=0)
    volume: float = Field(1, ge=0, le=2)
    loop: bool = False
    fadeIn: float = Field(0, ge=0)
    fadeOut: float = Field(0, ge=0)
    duckUnderVoice: bool = False


class Project(BaseModel):
    version: int = 1
    ratio: str
    resolution: str = "720p"
    video: list[MediaClip] = Field(min_length=1, max_length=40)
    text: list[TextClip] = Field(default_factory=list)
    voice: list[AudioClip] = Field(default_factory=list)
    music: list[AudioClip] = Field(default_factory=list)

    @field_validator("version")
    @classmethod
    def version_supported(cls, value: int) -> int:
        if value != 1:
            raise ValueError(f"unsupported project version: {value}")
        return value

    @field_validator("ratio")
    @classmethod
    def ratio_supported(cls, value: str) -> str:
        if value not in RATIOS:
            raise ValueError(f"unsupported ratio: {value}")
        return value

    @field_validator("resolution")
    @classmethod
    def resolution_supported(cls, value: str) -> str:
        if value not in RESOLUTIONS:
            raise ValueError(f"unsupported resolution: {value}")
        return value

    def validate_file_indexes(self, file_count: int) -> None:
        for clip in [*self.video, *self.voice, *self.music]:
            if clip.file >= file_count:
                raise ValueError(
                    f"file index {clip.file} is out of range for {file_count} files"
                )

    @property
    def duration(self) -> float:
        ends = [clip.timelineStart + clip.duration for clip in self.video]
        ends += [clip.timelineStart + clip.duration for clip in self.text]
        ends += [clip.timelineStart + clip.duration for clip in self.voice]
        ends += [clip.timelineStart + clip.duration for clip in self.music]
        return max(ends) if ends else 0
