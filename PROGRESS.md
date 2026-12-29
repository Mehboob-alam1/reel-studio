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

### Phase 2 — accounts, storage, and rules
- Email/password sign-in, account creation, password reset, sign-out, and delete account against the Firebase Auth emulator
- Project dashboard with create, reopen, autosave, and delete
- Direct resumable uploads to private Storage paths `users/{uid}/...`
- Firestore and Storage rules: a user can read and write only their own documents and files
- Emulator tests prove one user cannot read another user's projects or files
- API verifies a Firebase ID token when `REEL_AUTH_REQUIRED=1`
- Upload checks for file type, 200 MB size, and 10 minute source length
- Per-user export rate limit and cleanup of renders older than 24 hours

### Phase 3 — create flow
- Create reel: topic or your own script, language, tone, and length
- Local script provider splits your text into editable scenes. It does not invent new wording.
- OpenAI script provider is wired behind `SCRIPT_PROVIDER=openai` and was tested with a mocked API response
- Voice per scene with a voice choice and playback. On this Mac the default is the system `say` voice.
- OpenAI speech is wired and was not called live because no API key is set
- Captions get word times. The default timing is estimated from the script, not recognised from the audio.
- Whisper word timestamps are wired behind `TRANSCRIPTION_PROVIDER=openai` and were not called live
- Visuals can be a user upload or a Wikimedia Commons image whose licence allows commercial use. Author and licence are stored on the clip.
- No music is bundled
- Prompt moderation uses a local check, and OpenAI moderation when that provider is selected
- Each script, voice, stock, and render call is logged for the signed-in user. Render dollar cost is left unset until a measured cost report exists.

### Phase 3B — templates and AI visuals
- Twelve starter templates live in Firestore: name, niche, script prompt and structure, art style, voice, caption style, music mood, pacing, transition, motion, and aspect ratio
- Gallery filters by niche and plays a sample video made with this project's drawings, system voice, and FFmpeg pipeline. Those samples are not AI images.
- Use template opens Create with the script prompt, voice, caption style, motion, transition, ratio, and pacing filled in
- Nine original caption styles, plus slow zoom or pan on still images
- One image per scene is behind an image provider. The app shows the estimated output cost and asks before generating. A single scene can be regenerated.
- Admin can add, edit, and disable templates. Disabled templates stay hidden from other signed-in users.
- No music files are bundled. Fonts remain SIL OFL Noto Sans and Noto Nastaliq Urdu.

### Phase 4 — payments and credits
- `COST_REPORT.md` records a measured local render and published AI prices. Live OpenAI, Railway, Paddle, and store fees were not measured.
- Free and paid plans live in the database. Monthly credit limits stay unset, and the server does not deduct credits.
- The Plans page shows the current plan and says limits are not set. Web upgrade and the billing portal need Paddle keys on the server.
- Paddle and RevenueCat webhooks reject bad signatures or auth headers and ignore a repeated event id.
- Failed or cancelled renders refund a credit charge when limits are set. Limits are not set yet, so no charge is made.
- On iOS and Android the upgrade button does not open Paddle. Store in-app purchase is not configured in this build.

### Phase 5 — launch
- Error monitoring stays off until `SENTRY_DSN` is set. The Flutter app and the API do not send default personal information.
- The API writes one JSON log line per request with method, path, status, and duration. It does not log Authorization headers or bodies.
- Firestore backup schedule commands are documented. No schedule was created because `reel-studio-92d42` is still on Spark, and backups need Blaze.
- An admin account can open Admin and see users, usage, and failed jobs. Other signed-in users cannot.
- Privacy and terms drafts are in `docs/` and in the app. They are labeled for a lawyer to review.
- Signed-out visitors see a landing page with Sign in, Privacy, and Terms.
- CI runs Flutter analyze, Flutter tests, a web build, and server tests. This repo has no remote, so the workflow has not run.
- `DEPLOY.md` covers Firebase Hosting, the Railway API, the missing worker, Google Play, and the App Store. Hosting, Railway, and the stores were not deployed from here.
- Android startup now reuses an existing Firebase app instead of failing when the native SDK has already initialized it.

## Left

- Nothing after Phase 5.

## Known problems

- Preview is a close approximation of the export, not a frame-accurate match. Transitions and mixed audio are applied on the server.
- Timeline zoom is scroll-wheel only; pinch-to-zoom on the timeline is not in yet.
- Voice clips can be stored and rendered, but there is no voice recorder in the editor yet.
- Word-level caption highlighting is rendered on export when word timings exist; the live preview shows the full caption.
- Export jobs live in server memory and disappear if the process restarts. Redis is not installed, so there is no separate job queue yet.
- Google sign-in is enabled on `reel-studio-92d42`. The live web sign-in page showed the Google button. A full Google account sign-in was not completed here.
- Sign in with Apple is shown only on iOS and was not verified: Xcode is incomplete and the paid Apple capability is not set up.
- iOS cannot be built on this machine: Xcode is incomplete.
- Noto Nastaliq Urdu is bundled as a variable font; some FFmpeg builds may fall back to Noto Sans for Urdu captions.
- Current Firestore emulator docs ask for JDK 25. This machine's Firebase CLI 14.23 started the emulator on JDK 23.
- Live Firebase project `reel-studio-92d42` is connected for Auth and Firestore. Local app runs still default to the `demo-reel-studio` emulators. Cloud Storage is not created yet because the project is on the Spark plan, and Firebase Storage requires Blaze. The API still needs a server service account before it can verify live ID tokens.
- Autosave re-uploads project files on each save. There is no background upload queue yet.
- No OpenAI key is set, so live script drafting, AI speech, Whisper captions, and image generation were not run. The visuals step says generation needs `IMAGE_PROVIDER=openai` and `OPENAI_API_KEY`.
- Wikimedia Commons connections from this machine were reset, so a live stock search returned “Stock search failed”. The licence filter is covered by tests with a mocked Commons response.
- The Phase 3 browser check reached topic, scenes, and voice playback. Image upload and the caption step were not finished then because the file picker cannot be driven here and stock search could not reach Commons.
- The Phase 3B browser check signed in, filtered the gallery, played a sample, opened Create from a template, reviewed scenes, spoke both scenes, showed the image-cost note, and used admin to disable and re-enable a template. Live AI image generation was not run.
- `gpt-4o-mini-tts` and `whisper-1` are deprecated by OpenAI and scheduled to shut down in early 2027. Word timestamps still depend on `whisper-1` until a current model returns them.
- Credits are not charged. A complete measured cost per finished video is still missing: live OpenAI, Railway hosting, and payment fees were not measured.
- Paddle checkout and the billing portal were not run live because no Paddle keys are set.
- Store in-app purchase is not configured. RevenueCat keys and store products are missing, and iOS cannot be built on this machine.
- The Phase 4 browser check signed in, opened Plans, saw unset credit limits, and saw the missing Paddle key messages for upgrade and the billing portal.
- The Phase 5 browser check opened the landing page, the privacy draft, and the terms draft, then signed in as an emulator admin and saw users, usage, and a failed job.
- No Sentry DSN is set, so crash reports are not being sent.
- A debug APK built earlier missed the image picker provider class after a failed Gradle retry. The rebuilt APK includes that class, and the connected phone opened the sign-in screen.
- Live admin lists need the Admin service account on the API. That account is still not configured.
