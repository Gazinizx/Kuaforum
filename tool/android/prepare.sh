#!/usr/bin/env bash
# Run immediately after flutter create, before either Android build.
set -euo pipefail
main=android/app/src/main
manifest="$main/AndroidManifest.xml"
cp -R tool/android/res/. "$main/res/"
sed -i 's/android:label="kuaforum"/android:label="Kuaförüm"/; s|@mipmap/ic_launcher|@drawable/salon_launcher|' "$manifest"
if ! grep -q android.permission.INTERNET "$manifest"; then
  sed -i '/<manifest/a\    <uses-permission android:name="android.permission.INTERNET"/>' "$manifest"
fi
grep -q 'android:label="Kuaförüm"' "$manifest"
grep -q 'android:icon="@drawable/salon_launcher"' "$manifest"
