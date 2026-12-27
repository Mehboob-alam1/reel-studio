# Reel Studio

Faceless short-video editor for Android, iOS, and web.

## Prerequisites

- Flutter 3.47 or later
- Python 3.12
- FFmpeg and FFprobe on `PATH`

## Server

```bash
cd server
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

Health check: `curl http://localhost:8000/health`

Docker:

```bash
cd server
docker build -t reel .
docker run -p 8000:8000 reel
```

## App

```bash
flutter pub get
flutter run -d chrome
```

Phones need your machine address:

```bash
flutter run --dart-define=API=http://192.168.1.10:8000
```

Android emulator: `http://10.0.2.2:8000`.

Local HTTP is enabled for development (`usesCleartextTraffic` on Android, `NSAllowsLocalNetworking` on iOS). Use HTTPS in production.

The editor uses project JSON version 1. Export starts a job at `POST /jobs` and polls `GET /jobs/{id}`.

## Tests

```bash
flutter analyze
flutter test
cd server && source .venv/bin/activate && pytest
```

## Secrets

Copy `.env.example` when you add keys. Never put secret keys in the Flutter app or in git.
