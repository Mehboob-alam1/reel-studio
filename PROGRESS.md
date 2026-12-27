# Progress

## Done

### Phase 0 — starter runs
- Flutter project for Android, iOS, and web
- Feature folders, Riverpod, go_router
- Project model and FFmpeg command builder tests

### Phase 1 — editor and export
- Versioned project JSON (`version: 1`) shared by app and server
- Timeline tracks for video/images, text, voice, and music
- Drag to move, drag edges to trim, scroll to zoom, snapping
- Preview drag/pinch to crop and position; rotate and flip
- Split, duplicate, delete, speed, per-clip volume, undo/redo
- Images as clips
- Transitions: cut, fade, crossfade, slide
- Music import, trim fields, loop, fade, duck under voice
- Caption font, colour, position, RTL/Urdu text direction
- Export 720p/1080p in 9:16, 1:1, 16:9 with progress, cancel, retry
- Rendered tests check duration, size, and audio

## Left

- Phase 2: accounts, Firestore, Storage, security rules
- Phase 3: AI script, voice, transcription, Create flow
- Phase 3B: templates and AI visuals
- Phase 4: payments and credits
- Phase 5: launch, monitoring, CI, store guides

## Known problems

- Preview is a close approximation of the export, not a frame-accurate match. Transitions and mixed audio are applied on the server.
- Timeline zoom is scroll-wheel only; pinch-to-zoom on the timeline is not in yet.
- Voice clips can be stored and rendered, but there is no voice recorder in the editor yet.
- Word-level caption highlighting is rendered on export when word timings exist; the live preview shows the full caption.
- Export jobs live in server memory and disappear if the process restarts.
- No login, upload limits, or file cleanup. Do not put the server on the public internet.
- iOS cannot be built on this machine: Xcode is incomplete.
- Noto Nastaliq Urdu is bundled as a variable font; some FFmpeg builds may fall back to Noto Sans for Urdu captions.
