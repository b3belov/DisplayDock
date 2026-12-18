#!/bin/zsh
set -eu
out="${1:-$(/usr/bin/mktemp -d "${TMPDIR%/}/DisplayDock.XXXXXXXX")}"
out="${out:a}"
cd "${0:A:h}"
app="$out/DisplayDock.app"
icons="$out/DisplayDock.iconset"
cache="$out/ModuleCache"
/bin/mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
/usr/bin/plutil -lint Info.plist
/bin/cp Info.plist "$app/Contents/Info.plist"
/usr/bin/swift -module-cache-path "$cache" AppIcon.swift "$icons"
/usr/bin/iconutil -c icns "$icons" -o "$app/Contents/Resources/DisplayDock.icns"
/usr/bin/swiftc -module-cache-path "$cache" -O -parse-as-library -warnings-as-errors \
    -target arm64-apple-macos14.0 DisplayDock.swift DisplayControl.swift StatusBar.swift \
    -o "$app/Contents/MacOS/DisplayDock"
/usr/bin/codesign --force --sign - --timestamp=none "$app"
/usr/bin/codesign --verify --strict --verbose=2 "$app"
print -r -- "$app"
