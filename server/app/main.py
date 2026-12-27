from fastapi import FastAPI, File, Form, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from .render import OUT, cancel_job, get_job, render_sync, start_job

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
    return render_sync(project, files)


@app.post("/jobs")
def create_job(project: str = Form(...), files: list[UploadFile] = File(...)):
    return start_job(project, files)


@app.get("/jobs/{job_id}")
def job_status(job_id: str):
    return get_job(job_id)


@app.post("/jobs/{job_id}/cancel")
def job_cancel(job_id: str):
    return cancel_job(job_id)
