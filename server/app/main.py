from fastapi import Depends, FastAPI, File, Form, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from .auth import auth_required, current_user
from .cleanup import cleanup_renders, start_cleanup_loop
from .limits import check_rate_limit, read_and_validate_uploads
from .render import OUT, cancel_job, get_job, job_file, render_sync, start_job

app = FastAPI(title="Reel Studio")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)
app.mount("/out", StaticFiles(directory=OUT), name="out")
cleanup_renders(OUT)
start_cleanup_loop(OUT)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/render")
def render(
    project: str = Form(...),
    files: list[UploadFile] = File(...),
    uid: str = Depends(current_user),
):
    check_rate_limit(uid)
    blobs = read_and_validate_uploads(files)
    return render_sync(project, blobs)


@app.post("/jobs")
def create_job(
    project: str = Form(...),
    files: list[UploadFile] = File(...),
    uid: str = Depends(current_user),
):
    check_rate_limit(uid)
    blobs = read_and_validate_uploads(files)
    return start_job(
        project,
        blobs,
        uid=uid,
        private_download=auth_required(),
    )


@app.get("/jobs/{job_id}")
def job_status(job_id: str, uid: str = Depends(current_user)):
    return get_job(job_id, uid)


@app.post("/jobs/{job_id}/cancel")
def job_cancel(job_id: str, uid: str = Depends(current_user)):
    return cancel_job(job_id, uid)


@app.get("/jobs/{job_id}/file")
def job_download(job_id: str, key: str):
    path = job_file(job_id, key)
    return FileResponse(path, media_type="video/mp4", filename=path.name)


@app.post("/maintenance/cleanup")
def maintenance_cleanup(uid: str = Depends(current_user)):
    if auth_required() and uid == "local-user":
        raise HTTPException(403, "Cleanup is not available")
    removed = cleanup_renders(OUT)
    return {"removed": removed}
