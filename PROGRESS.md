# Progress

## Done

### Phase 0 — starter runs
- Flutter project created for Android, iOS, and web
- App split into `core/` and `features/editor/`
- Web-safe video opening (`dart:io` is not imported on web)
- Riverpod + go_router app shell
- Server split into models, FFmpeg command builder, and render
- Project validation: ratio, clip length, file index
- Tests for the Dart project model and the FFmpeg command builder
- `.env.example` added; no secrets in the repo

## Left

- Phase 1: versioned project JSON, timeline, crop gestures, transitions, music, caption styles, export sizes, preview/export match
- Phase 2: accounts, Firestore, Storage, security rules
- Phase 3: AI script, voice, transcription, Create flow
- Phase 3B: templates and AI visuals
- Phase 4: payments and credits
- Phase 5: launch, monitoring, CI, store guides

## Known problems

- This server has no login, upload limits, or file cleanup. Do not put it on the public internet.
- iOS cannot be built on this machine: Xcode is incomplete.
- CORS currently allows all origins.
- Rendered files stay in `server/out/` until deleted by hand.
- Homebrew FFmpeg/Python builds on this Intel Mac were too slow; local checks used a static FFmpeg 9.1 binary and uv Python 3.12.
