# Privacy policy draft

Draft for a lawyer to review. This is not legal advice and it is not a finished policy.

Reel Studio is a short-video editor. This draft describes the data the current app can handle.

## Account data

If you create an account, Firebase Authentication stores your email address and sign-in provider. The app stores a user document with your email and whether the account is an admin.

## Projects and files

Projects you save are stored in Cloud Firestore. Uploaded video, images, voice, and music are stored in Firebase Storage under your user id, when Storage is available. The live Firebase project does not have Storage enabled yet.

## Create and render

The API receives the script, voice choices, and files needed to create or export a reel. It may call an AI provider when that provider is configured on the server. The default local setup uses your own script text, the system voice, and estimated caption times. Usage events record the signed-in user, the action, and timing. Dollar cost is left unset until it is measured.

## Payments

Web checkout is built for Paddle. Mobile subscriptions must use the App Store or Google Play. Payment providers receive the billing details needed to complete a purchase. Credit limits are not set, and the server is not deducting credits.

## Monitoring

If a Sentry DSN is configured, crash reports can be sent to Sentry. The app is set not to send default personal information. No Sentry project is configured in this build.

## Who can see data

You can read your own projects, jobs, and usage. An admin account can read user documents, usage, and failed jobs. Other signed-in users cannot read your projects.

## Contact and company details

A company name, postal address, and contact email have not been confirmed for this draft. Do not publish this page until those details and the governing law are filled in by a lawyer.
