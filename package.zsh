#!/bin/zsh
set -eu
cd "${0:A:h}"
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw Info.plist)"
if [[ "${GITHUB_REF_TYPE:-}" == tag && "${GITHUB_REF_NAME:-}" != "v$version" ]]; then
    print -u2 -- "Expected the tag v$version to match Info.plist."
    exit 1
fi

build="$(/usr/bin/mktemp -d "${TMPDIR%/}/DisplayDock.XXXXXXXX")"
/bin/zsh build.zsh "$build"
/bin/mkdir -p dist
archive="DisplayDock-$version-macos-arm64.zip"
/usr/bin/ditto -c -k --norsrc --noextattr --noqtn --keepParent "$build/DisplayDock.app" "$build/$archive"
# Check the signed application as it will be extracted from the download.
/usr/bin/ditto -x -k "$build/$archive" "$build/extracted"
/usr/bin/codesign --verify --strict --verbose=2 "$build/extracted/DisplayDock.app"
/usr/bin/lipo -verify_arch arm64 "$build/extracted/DisplayDock.app/Contents/MacOS/DisplayDock"
/bin/mv "$build/$archive" "dist/$archive"
cd dist
/usr/bin/shasum -a 256 "$archive" > "$archive.sha256"
/usr/bin/shasum -a 256 -c "$archive.sha256"
