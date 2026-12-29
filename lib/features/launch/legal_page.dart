import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'Draft for a lawyer to review. This is not legal advice and it is not a finished policy.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          Text(body),
        ],
      ),
    );
  }
}

const privacyDraft = '''
Reel Studio is a short-video editor. This draft describes the data the current app can handle. A lawyer should review it before it is published.

Account data
If you create an account, Firebase Authentication stores your email address and sign-in provider. The app stores a user document with your email and whether the account is an admin.

Projects and files
Projects you save are stored in Cloud Firestore. Uploaded video, images, voice, and music are stored in Firebase Storage under your user id, when Storage is available. The live Firebase project does not have Storage enabled yet.

Create and render
The API receives the script, voice choices, and files needed to create or export a reel. It may call an AI provider when that provider is configured on the server. The default local setup uses your own script text, the system voice, and estimated caption times. Usage events record the signed-in user, the action, and timing. Dollar cost is left unset until it is measured.

Payments
Web checkout is built for Paddle. Mobile subscriptions must use the App Store or Google Play. Payment providers receive the billing details needed to complete a purchase. Credit limits are not set, and the server is not deducting credits.

Monitoring
If a Sentry DSN is configured, crash reports can be sent to Sentry. The app is set not to send default personal information. No Sentry project is configured in this build.

Who can see data
You can read your own projects, jobs, and usage. An admin account can read user documents, usage, and failed jobs. Other signed-in users cannot read your projects.

Contact and company details
A company name, postal address, and contact email have not been confirmed for this draft. Do not publish this page until those details and the governing law are filled in by a lawyer.
''';

const termsDraft = '''
These draft terms describe the current Reel Studio app. A lawyer should review them before they are published.

The service
Reel Studio lets a signed-in user edit short videos, create a reel from a script or template, and export a video. Some AI features only run when the matching provider and key are set on the server.

Accounts
You are responsible for the account you create and for the files you upload. Do not upload content you do not have the right to use.

Plans and payments
Free and paid plans exist, but monthly credit limits are not set. The server is not charging credits. Web purchases are intended to go through Paddle. Purchases on iOS and Android must use the store billing systems. Those store products are not configured in this build.

Availability
Renders currently run in the API process and are lost if that process restarts. Live file storage is not available until Firebase Storage is enabled.

No legal advice
This draft is not a contract. Company identity, refund rules, liability limits, and governing law are not filled in. A lawyer must complete those sections before launch.
''';
