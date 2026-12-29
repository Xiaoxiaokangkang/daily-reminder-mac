#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
name=每日提醒社区版
id=org.dailyreminder.community
flags=(-D LOCAL)
root="$PWD"
if [[ ${1:-} == --test ]]; then
  root=$(mktemp -d /private/tmp/paper.XXXXXXXX)
  id="$id.test.$(uuidgen)"
  flags=(-D SMOKE)
fi
app="$root/$name.app"
if [[ -e "$app/Contents/Info.plist" || -e "$app/Contents/MacOS/Paper" ]] && [[ $(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null) != "$id" ]]; then
  echo "目标已存在且标识不同，停止构建" >&2
  exit 1
fi
mkdir -p "$app/Contents/"{MacOS,Resources}
swiftc -swift-version 6 -module-cache-path "${TMPDIR:-/tmp}/daily-swift-cache" -O "${flags[@]}" macos/main.swift macos/TaskStore.swift macos/DataMenu.swift -o "$app/Contents/MacOS/Paper"
cp assets/AppIcon.icns desktop-sidebar.html "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleExecutable</key><string>Paper</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>0.3</string>

<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify "$app"
if [[ ${1:-} == --test ]]; then
  for step in write read; do
    "$app/Contents/MacOS/Paper" "$step"
  done
fi
