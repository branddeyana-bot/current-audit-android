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
# plugins built against an older compileSdk (file_picker) fail AAR checks of newer AndroidX: compile every
# plugin against 36 (does not change minSdk / targetSdk, so the devices it installs on are the same)
G=android/build.gradle.kts
if [ -f "$G" ] && ! grep -q "CA_COMPILE_SDK" "$G"; then
  cat - "$G" > "$G.new" <<'KTS'
// CA_COMPILE_SDK: added by tool/prepare_android.sh
subprojects {
    if (name != "app") {
        afterEvaluate {
            extensions.findByName("android")?.let { ext ->
                ext.javaClass.methods.firstOrNull {
                    it.name == "setCompileSdk" && it.parameterTypes.size == 1 &&
                        it.parameterTypes[0] == Int::class.javaObjectType
                }?.invoke(ext, 36)
            }
        }
    }
}

KTS
  mv "$G.new" "$G"
fi
echo "android/ ready"
