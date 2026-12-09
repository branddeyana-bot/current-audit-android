#!/usr/bin/env bash
# Turns the prepared android/ project into CURRENT AUDIT Viewer (edition 5): own name and application id, so it
# installs beside the office companion app. Run after prepare_android.sh and the companion build.
set -euo pipefail
M=android/app/src/main/AndroidManifest.xml
sed -i 's/android:label="[^"]*"/android:label="CURRENT AUDIT Viewer"/' "$M"
for g in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$g" ] && sed -i 's/com\.cyberbutterfly\.current_audit_mobile"/com.cyberbutterfly.current_audit_viewer"/' "$g"
done
grep -rq current_audit_viewer android/app/build.gradle* || { echo "applicationId not changed" >&2; exit 1; }
echo "viewer android/ ready"
