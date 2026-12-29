# Cost per finished video

Checked 29 December 2026. Credit limits are not set. This report separates what was measured on this Mac from published provider prices and from costs that were not measured.

## Measured on this Mac

One finished reel was rendered locally with the project pipeline:

- Script: 359 characters, original wording
- Voice: macOS `say` voice Samantha, then FFmpeg AAC
- Visuals: 6 stills, slow zoom, fade transitions
- Captions: highlight preset
- Output: 720×1280, about 18.8 seconds, 394,971 bytes

| Step | Measured result |
| --- | --- |
| System voice wall time | 2.282 seconds |
| Spoken duration | 20.326 seconds |
| FFmpeg render wall time | 17.707 seconds |
| Child-process CPU time for the render | 94.889 seconds |
| API dollar cost of `say` and local FFmpeg | $0. There is no per-call provider invoice for these local tools. |

This machine is an Intel Mac. These times are not a Railway bill. Railway is not deployed here, so host dollars per finished video were not measured.

## Published prices, not live charges

No `OPENAI_API_KEY` is set, so no OpenAI request was sent. The figures below are official list prices checked on 29 December 2026. They are not a measured invoice for this reel.

| Item | Published price | Source |
| --- | --- | --- |
| `gpt-6-luna` short context, Standard | $0.10 input / $0.50 output per 1M tokens | https://developers.openai.com/api/docs/pricing |
| `gpt-image-2.6-flare` | $5 text input, $8 image input, $30 image output per 1M tokens | https://developers.openai.com/api/docs/models/gpt-image-2.6-flare |
| Image guide example | $0.02472 output cost for one 1024×1024 image in the guide calculator example | Image generation guide, checked earlier on 29 December 2026 |
| Six images at that example | $0.14832 output only, if each image matched the example | Arithmetic on the guide example. Text input is extra. This was not generated. |
| `gpt-4o-mini-tts` | $0.60 text input / $12.00 audio output per 1M tokens. Deprecated. | https://developers.openai.com/api/docs/models/gpt-4o-mini-tts |
| `whisper-1` | $0.006 per minute. Deprecated. | https://developers.openai.com/api/docs/models/whisper-1 |
| Whisper on the measured 20.326 s voice | $0.00203 at the published per-minute rate | Rate × measured duration. The audio was not sent to Whisper. |

The speech endpoint used by this project does not return token counts, so a dollar amount for `gpt-4o-mini-tts` cannot be computed from a response even after a live call.

## Not measured

- Live OpenAI script, speech, transcription, or image generation
- Railway CPU, memory, or egress for one finished video
- Paddle or store fees
- A 1080p render of the same reel

## Decision

Monthly credit limits stay unset in the database (`monthlyCredits: null`, `limitsSet: false`). The server does not deduct credits until those limits are written from a complete measured cost. Local `say` and FFmpeg have a measured $0 API cost. A full cost per finished video that includes live AI and hosting is not available yet.
