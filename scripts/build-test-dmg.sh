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
python3 -I - scripts/sparkle-test-channel.json > "$work/channel" <<'PYCONFIG'
import base64, json, re, sys
from pathlib import Path
c = json.loads(Path(sys.argv[1]).read_bytes())
assert re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', c['version'])
assert type(c['build']) is int and 3 < c['build'] < 1_000_000_000
assert c['feed'] == 'https://github.com/wakuro/Crunchyflix-macOS/releases/latest/download/appcast.xml'
assert len(base64.b64decode(c['public_key'], validate=True)) == 32
for p in ('version', 'build', 'feed', 'public_key'):
    print(c[p])
PYCONFIG
{
    IFS= read -r version
    IFS= read -r build
    IFS= read -r feed
    IFS= read -r public_key
} < "$work/channel"
dmg="$work/delivery/Crunchyflix-$version-test-arm64.dmg"
zip="$work/delivery/Crunchyflix-$version-$build.zip"

# Homebrew's bottle may require the runner's OS; don't make a macOS 14
# compatibility promise for this private test package.
xcodebuild -project Crunchyflix/Crunchyflix.xcodeproj -scheme Crunchyflix \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$work/build" -onlyUsePackageVersionsFromResolvedFile \
    ARCHS=arm64 MACOSX_DEPLOYMENT_TARGET=26.0 MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" \
    CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= ENABLE_HARDENED_RUNTIME=NO \
    CRUNCHYFLIX_UPDATE_FEED_URL="$feed" CRUNCHYFLIX_UPDATE_PUBLIC_ED_KEY="$public_key" \
    MPV_PREFIX="$(brew --prefix mpv)" \
    'OTHER_LDFLAGS=$(inherited) -lmpv -Wl,-headerpad_max_install_names' build

test "$(/usr/bin/lipo -archs "$app/Contents/MacOS/Crunchyflix")" = arm64
/usr/bin/codesign -d --entitlements :- "$app" > "$work/app.xcent"
python3 -I - "$app" "$work/app.xcent" "$work/channel" <<'PY'
import plistlib, sys
from pathlib import Path
app = Path(sys.argv[1])
info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
entitlements = plistlib.loads(Path(sys.argv[2]).read_bytes())
assert info['CFBundleIdentifier'] == 'kuro-corp.Crunchyflix'
version, build, feed, public_key = Path(sys.argv[3]).read_text().splitlines()
assert info['CFBundleVersion'] == build and info['CFBundleShortVersionString'] == version
assert info['LSMinimumSystemVersion'] == '26.0'
assert info['SUFeedURL'] == feed and info['SUPublicEDKey'] == public_key
assert info['SUVerifyUpdateBeforeExtraction'] and info['SURequireSignedFeed'] and not info['SUAllowsAutomaticUpdates']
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
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$zip"
(cd "$work/delivery" && /usr/bin/shasum -a 256 ./*.dmg ./*.zip > SHA256SUMS)
