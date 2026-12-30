# Deploy Reel Studio

These are the steps to deploy. Nothing in this file means a production deploy has already happened. Do not put secret keys in the Flutter app or in git.

## Web — Firebase Hosting

`firebase.json` serves `build/web` and rewrites app routes to `index.html`. Source maps are ignored.

```bash
flutter build web --dart-define=USE_EMULATOR=false --dart-define=API=https://YOUR-API-HOST
firebase deploy --only hosting --project reel-studio-92d42
```

This has not been deployed. The live project is `reel-studio-92d42`.

## API — Railway

The GitHub repo is `https://github.com/Mehboob-alam1/reel-studio`. Railway looks for a `Dockerfile` at the repo root. That file builds the API from `server/` and listens on `0.0.0.0` and Railway's `PORT` variable.

1. In Railway, create a project from the GitHub repo `Mehboob-alam1/reel-studio`.
2. Leave the root directory as `/`. Do not point the service at the Flutter app.
3. After the first deploy, generate a public domain and open `/health`.

Set these on the service, not in git:

- `REEL_AUTH_REQUIRED=1`
- `FIREBASE_PROJECT_ID=reel-studio-92d42`
- `FIREBASE_SERVICE_ACCOUNT_JSON` set to the full Admin service account JSON. Paste the file contents into the Railway variable. Do not commit the JSON.
- `SENTRY_DSN` only if you have a Sentry project
- Paddle, RevenueCat, and OpenAI keys only when those services are actually configured

Generate a public domain, then point the Flutter `API` dart-define at that HTTPS URL.

Live ID-token checks need `FIREBASE_SERVICE_ACCOUNT_JSON` on the Railway service. Keep that JSON out of git and out of the Flutter app.

## Worker

There is no separate render worker yet. Jobs run inside the API process and disappear if that process restarts. Redis is not installed, and `REDIS_URL` is unused. Do not deploy a second Railway service and call it a worker until that queue exists.

## Android — Google Play

```bash
flutter build appbundle --dart-define=USE_EMULATOR=false --dart-define=API=https://YOUR-API-HOST
```

Upload `build/app/outputs/bundle/release/app-release.aab` in Play Console. Digital subscriptions must use Google Play Billing. Store products are not configured, and this machine has not uploaded a Play release. The release build is still signed with the debug key.

## iOS — App Store

```bash
flutter build ipa --dart-define=USE_EMULATOR=false --dart-define=API=https://YOUR-API-HOST
```

This machine cannot build iOS: Xcode is incomplete. Digital unlocks must use In-App Purchase. Sign in with Apple and store products are not set up.

## Backups

Firestore scheduled backups need the Blaze plan. `reel-studio-92d42` is still on Spark, so no backup schedule has been created.

After Blaze is enabled:

```bash
./scripts/create_firestore_backup_schedule.sh
```

## Monitoring

The app and API send errors to Sentry only when `SENTRY_DSN` is set. No Sentry project is configured here. The API writes one JSON log line per request with method, path, status, and duration. It does not log Authorization headers or bodies.

## Admin

An account with `users/{uid}.admin == true` can open `/admin` and read users, usage, and failed jobs. Set that flag with the Admin SDK or `server/seed_templates.py` and `REEL_ADMIN_EMAIL`. Users cannot grant themselves admin.
