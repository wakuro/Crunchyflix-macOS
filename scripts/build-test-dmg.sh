#!/usr/bin/env bash
# Build an ad hoc, non-notarized personal test DMG on the GitHub macOS runner.
set -euo pipefail
umask 077

[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]]
cd "$(dirname "${BASH_SOURCE[0]}")/.."
work="${RUNNER_TEMP:?Runner GitHub macOS requis}/crunchyflix-test-dmg"
mkdir "$work"
mkdir "$work/staging" "$work/delivery" "$work/mounted"
app="$work/build/Build/Products/Release/Crunchyflix.app"
dmg="$work/delivery/Crunchyflix-1.1.0-test-arm64.dmg"

# Homebrew's bottle may require the runner's OS; don't make a macOS 14
# compatibility promise for this private test package.
xcodebuild -project Crunchyflix/Crunchyflix.xcodeproj -scheme Crunchyflix \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$work/build" -onlyUsePackageVersionsFromResolvedFile \
    ARCHS=arm64 MACOSX_DEPLOYMENT_TARGET=26.0 MARKETING_VERSION=1.1.0 CURRENT_PROJECT_VERSION=2 \
    CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= ENABLE_HARDENED_RUNTIME=NO \
    CRUNCHYFLIX_UPDATE_FEED_URL= CRUNCHYFLIX_UPDATE_PUBLIC_ED_KEY= \
    MPV_PREFIX="$(brew --prefix mpv)" \
    'OTHER_LDFLAGS=$(inherited) -lmpv -Wl,-headerpad_max_install_names' build

test "$(/usr/bin/lipo -archs "$app/Contents/MacOS/Crunchyflix")" = arm64
/usr/bin/codesign -d --entitlements :- "$app" > "$work/app.xcent"
python3 -I - "$app" "$work/app.xcent" <<'PY'
import plistlib, sys
from pathlib import Path
app = Path(sys.argv[1])
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
entitlements = plistlib.loads(Path(sys.argv[2]).read_bytes())
assert info['CFBundleIdentifier'] == 'kuro-corp.Crunchyflix'
assert info['CFBundleVersion'] == '2' and info['CFBundleShortVersionString'] == '1.1.0'
assert info['LSMinimumSystemVersion'] == '26.0'
assert not info.get('SUFeedURL') and not info.get('SUPublicEDKey')
assert entitlements['com.apple.security.app-sandbox'] and entitlements['com.apple.security.network.client']
PY
python3 -I scripts/bundle_mpv.py --app "$app" --brew-prefix "$(brew --prefix)"
for library in "$app/Contents/Frameworks/"*.dylib; do
    [[ -f "$library" && ! -L "$library" ]]
    /usr/bin/codesign --force --sign - "$library"
done
/usr/bin/codesign --force --entitlements "$work/app.xcent" --sign - "$app"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$app"

framework="$app/Contents/Frameworks/Sparkle.framework"
test -d "$framework/Versions/Current/XPCServices/Installer.xpc"
/usr/bin/otool -L "$app/Contents/MacOS/Crunchyflix" | grep -F 'Sparkle.framework/'
/usr/bin/ditto "$app" "$work/staging/Crunchyflix.app"
ln -s /Applications "$work/staging/Applications"
/usr/bin/hdiutil create -srcfolder "$work/staging" -volname 'Crunchyflix Test' -format UDZO "$dmg"
/usr/bin/hdiutil verify "$dmg"
mount="$work/mounted"
/usr/bin/hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$dmg"
trap '/usr/bin/hdiutil detach "$mount"' EXIT
/usr/bin/codesign --verify --deep --strict --verbose=2 "$mount/Crunchyflix.app"
test "$(readlink "$mount/Applications")" = /Applications
/usr/bin/hdiutil detach "$mount"
trap - EXIT
(cd "$work/delivery" && /usr/bin/shasum -a 256 ./*.dmg > SHA256SUMS)
