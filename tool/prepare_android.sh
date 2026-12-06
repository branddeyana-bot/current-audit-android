#!/usr/bin/env bash
# Creates the android/ project (not kept in git) and applies CURRENT AUDIT's settings.
set -euo pipefail
flutter create --platforms=android --org com.cyberbutterfly --project-name current_audit_mobile . >/dev/null
rm -f test/widget_test.dart
M=android/app/src/main/AndroidManifest.xml
# app name, LAN http (office server has no certificate on the local network), camera for the QR code
sed -i 's/android:label="[^"]*"/android:label="CURRENT AUDIT"/' "$M"
grep -q usesCleartextTraffic "$M" || sed -i 's/<application/<application android:usesCleartextTraffic="true"/' "$M"
grep -q 'android.permission.INTERNET' "$M" || sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.CAMERA"/>\n    <application#' "$M"
if [ -f assets/icon.png ]; then
  for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do cp assets/icon.png "android/app/src/main/res/mipmap-$d/ic_launcher.png"; done
fi
echo "android/ ready"
