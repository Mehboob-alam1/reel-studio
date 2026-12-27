from pydantic import BaseModel, Field, field_validator, model_validator

SIZES = {"9:16": (720, 1280), "1:1": (720, 720), "16:9": (1280, 720)}


class Clip(BaseModel):
    file: int = Field(ge=0)
    start: float = Field(ge=0)
    end: float = Field(gt=0)
    speed: float = Field(1, ge=0.5, le=2)
    zoom: float = Field(1, ge=1, le=3)
    x: float = Field(0.5, ge=0, le=1)
    y: float = Field(0.5, ge=0, le=1)
    mute: bool = False
    caption: str = Field("", max_length=200)

    @model_validator(mode="after")
    def end_after_start(self):
        if self.end <= self.start:
            raise ValueError("end must be greater than start")
        if self.end - self.start < 0.2:
            raise ValueError("clip must be at least 0.2 seconds")
        return self


class Project(BaseModel):
    ratio: str
    clips: list[Clip] = Field(min_length=1, max_length=30)

    @field_validator("ratio")
    @classmethod
    def ratio_supported(cls, value: str) -> str:
        if value not in SIZES:
            raise ValueError(f"unsupported ratio: {value}")
        return value

    def validate_file_indexes(self, file_count: int) -> None:
        for clip in self.clips:
            if clip.file >= file_count:
                raise ValueError(
                    f"clip file index {clip.file} is out of range for {file_count} files"
                )
