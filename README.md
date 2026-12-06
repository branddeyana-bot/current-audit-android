# CURRENT AUDIT for Android

Companion app for the CURRENT AUDIT desktop office server (Intermediate / Final editions), by Cyber Butterfly Overseas LLP.

* Pair: on the office PC, Configuration → LAN Server → Start server → **Pair a phone…**, then scan the QR code.
* Sign in with your CURRENT AUDIT user (two-step code when asked; always from the internet).
* Dashboard, ledgers with statements, Trial Balance, Profit & Loss, Balance Sheet, Day Book, Cash / Bank Book.
* Quick receipts and payments. With no connection they wait on the phone and are sent later (never twice).

Talks to the server's phone API (`/m1`, AES-256-GCM, key from the office pairing key). Needs desktop v0.16.0 or later.

## Build
GitHub Actions builds the APK on every push (Actions → Android APK → artifact). Tag `v0.16.0` to publish a release.
Local: `bash tool/prepare_android.sh && flutter build apk --release`.
The APK is signed with the debug key until a release key is added (do this before the Play Store).
