# Reel Studio

Faceless short-video editor for Android, iOS, and web.

## Prerequisites

- Flutter 3.47 or later
- Python 3.12
- FFmpeg and FFprobe on `PATH`
- Firebase CLI for the local Auth, Firestore, and Storage emulators
- JDK 25 or later is required by current Firestore emulator docs. This machine's Firebase CLI 14.23 started the emulator on JDK 23; upgrade Java if a newer CLI refuses to start.

## Live Firebase

The live project is `reel-studio-92d42` (project number `845841250391`). Web, Android (`com.reelstudio.reel_studio`), and iOS (`com.reelstudio.reelStudio`) apps are registered. Email/password and Google sign-in are enabled. Firestore is created in `asia-south1`, and the repo rules are deployed.

Cloud Storage needs the Blaze plan before a default bucket can be created. This project is still on Spark, so live uploads will fail until Blaze is enabled and Storage is started.

The Admin service account stays on the server. Never put that JSON in the Flutter app or in git.

To run the app against the live project:

```bash
flutter run -d chrome --dart-define=USE_EMULATOR=false
```

Local development still defaults to the emulators.

## Local emulators

Reel Studio uses the demo project `demo-reel-studio`. That keeps emulator traffic off any live Firebase project.

```bash
firebase emulators:start --only auth,firestore,storage --project demo-reel-studio
```

Auth: `127.0.0.1:9099`  
Firestore: `127.0.0.1:8081`  
Storage: `127.0.0.1:9199`  
Emulator UI: `http://127.0.0.1:4000`

## Server

```bash
cd server
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
export REEL_AUTH_REQUIRED=1
export FIREBASE_PROJECT_ID=demo-reel-studio
export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
uvicorn main:app --host 0.0.0.0 --port 8000
```

Health check: `curl http://localhost:8000/health`

For editor-only local work without sign-in, set `REEL_AUTH_REQUIRED=0`. Do not use that on a public server.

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

The app talks to the Firebase emulators by default (`USE_EMULATOR=true`). Pass `--dart-define=USE_EMULATOR=false` to use `reel-studio-92d42`.

Phones need your machine address:

```bash
flutter run --dart-define=API=http://192.168.1.10:8000 --dart-define=EMULATOR_HOST=192.168.1.10
```

Android emulator: API `http://10.0.2.2:8000`. The Firebase emulator host is mapped automatically.

Local HTTP is enabled for development (`usesCleartextTraffic` on Android, `NSAllowsLocalNetworking` on iOS). Use HTTPS in production.

The editor uses project JSON version 1. Export starts a job at `POST /jobs` and polls `GET /jobs/{id}`. Signed-in requests send a Firebase ID token.

Google sign-in is enabled on `reel-studio-92d42`. The live web build uses the generated web client ID. Sign in with Apple needs a paid Apple Developer capability and a full Xcode install. Email and password work against the Auth emulator, and a live Auth signup was verified against `reel-studio-92d42`.

## Create reel

Signed-in users can open **Create reel**. The server splits your own text into scenes unless `SCRIPT_PROVIDER=openai` and `OPENAI_API_KEY` are set. On this Mac the default voice is the system `say` command. OpenAI speech and Whisper word timestamps need a server key and are not the default. Captions from `TRANSCRIPTION_PROVIDER=align` are estimated from the script, not recognised from the audio. Stock images come from Wikimedia Commons and are kept only when the licence allows commercial use. Each AI call and render is logged for the signed-in user.

## Templates

Templates live in Firestore, not in the app code. After the emulator is running:

```bash
cd server
FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 FIREBASE_PROJECT_ID=demo-reel-studio .venv/bin/python render_samples.py
FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 FIREBASE_PROJECT_ID=demo-reel-studio .venv/bin/python seed_templates.py
```

Set `REEL_ADMIN_EMAIL` and `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099` before seeding if that account should edit templates. The gallery lists enabled templates from `GET /templates`, which reads Firestore. Sample videos are served by the API from `server/samples`. Image generation needs `IMAGE_PROVIDER=openai` and `OPENAI_API_KEY` on the server. The app shows an estimated output cost before generating. Credits are not charged yet.

The API process needs `FIRESTORE_EMULATOR_HOST=127.0.0.1:8081` so `GET /templates` reads the same Firestore data.

## Plans and credits

`COST_REPORT.md` records the measured local render and the published AI prices. Monthly credit limits stay unset, and the server does not deduct credits.

Web checkout uses Paddle when `PADDLE_CLIENT_TOKEN` and `PADDLE_PRICE_ID` are set. The billing portal needs `PADDLE_API_KEY`. Paddle webhooks must include a valid `Paddle-Signature`. On iOS and Android, paid plans must use store in-app purchase. The RevenueCat webhook is ready, but store products and keys are not configured here, and iOS cannot be built on this machine.

## Launch

Signed-out visitors see a landing page with links to the privacy and terms drafts in `docs/`. Those drafts are for a lawyer to review. They are not published policies.

An admin account can open **Admin** to see users, usage, and failed jobs from the API. Error monitoring stays off until `SENTRY_DSN` is set. Deploy steps are in `DEPLOY.md`. The GitHub repo is `https://github.com/Mehboob-alam1/reel-studio`. Railway can deploy the API from the root `Dockerfile`.

## Tests

```bash
flutter analyze
flutter test
cd server && source .venv/bin/activate && pytest
firebase emulators:exec --only auth,firestore,storage --project demo-reel-studio \
  "cd server && FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 FIRESTORE_EMULATOR_HOST=127.0.0.1:8081 FIREBASE_STORAGE_EMULATOR_HOST=127.0.0.1:9199 FIREBASE_PROJECT_ID=demo-reel-studio .venv/bin/pytest tests/test_rules.py"
```

## Secrets

Copy `.env.example` when you add keys. Never put secret keys in the Flutter app or in git. The Firebase Admin service account belongs only in server environment variables.
