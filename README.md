# CURRENT AUDIT for Android

Companion app for the CURRENT AUDIT desktop office server (Intermediate / Final editions), by Cyber Butterfly Overseas LLP.

* Pair: on the office PC, Configuration → LAN Server → Start server → **Pair a phone…**, then scan the QR code.
* Sign in with your CURRENT AUDIT user (two-step code when asked; always from the internet).
* Dashboard, ledgers with statements, Trial Balance, Profit & Loss, Balance Sheet, Day Book, Cash / Bank Book.
* Quick receipts and payments. With no connection they wait on the phone and are sent later (never twice).

Talks to the server's phone API (`/m1`, AES-256-GCM, key from the office pairing key). Needs desktop v0.16.0 or later.

## CURRENT AUDIT Viewer (edition 5)
Built from the same code with `--dart-define=CA_VIEWER=true` (installs as its own app). Read-only view of an
encrypted desktop backup (desktop v0.19.0+: Backup & Restore → Encrypt backups with a password + phone view):
* **Fetch from PC (same Wi-Fi)**: on the PC, Backup & Restore → Share with phone (Wi-Fi), scan the code.
* **Open a backup file**: pick the `.cabak` from Google Drive (keep the PC's backup folder in Google Drive for
  desktop) or Downloads.
* The backup password is asked each time and never saved. Dashboard, ledgers + statements, Trial Balance, P&L,
  Balance Sheet, Day Book, Cash / Bank Book, from the start of the financial year to the backup date.

## Build
GitHub Actions builds the APK on every push (Actions → Android APK → artifact). Tag `v0.19.0` to publish a release. The artifact has both APKs.
Local: `bash tool/prepare_android.sh && flutter build apk --release`.
The APK is signed with the debug key until a release key is added (do this before the Play Store).
