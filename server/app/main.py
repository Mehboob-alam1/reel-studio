from fastapi import FastAPI, File, Form, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from .render import OUT, render_project

app = FastAPI(title="Reel Studio")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/out", StaticFiles(directory=OUT), name="out")


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/render")
def render(project: str = Form(...), files: list[UploadFile] = File(...)):
    return render_project(project, files)
