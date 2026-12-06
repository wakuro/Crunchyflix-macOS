#!/usr/bin/env bash
# This script only prepares GitHub Actions artifacts. It never publishes an update.
set -euo pipefail
umask 077

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="${RUNNER_TEMP:?Runner GitHub macOS requis}/crunchyflix-release"
project="$root/Crunchyflix/Crunchyflix.xcodeproj"
keychain="$work/release.keychain-db"
app="$work/derived/Build/Products/Release/Crunchyflix.app"
output="$work/delivery"
account=crunchyflix-release
sparkle_version=2.10.1
sparkle_archive_sha256=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27

fail() { printf '%s\n' "$1" >&2; exit 1; }
notarize() {
    xcrun notarytool submit "$1" --key "$notary_key" \
        --key-id "$APPLE_NOTARY_KEY_ID" --issuer "$APPLE_NOTARY_ISSUER" \
        --wait --timeout 20m --output-format json > "$work/notary-result.json"
    python3 -I - "$work/notary-result.json" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    result = json.load(f)
if result.get('status') != 'Accepted':
    raise SystemExit(f"Notarisation non acceptée : {result.get('status')} (id {result.get('id')})")
PY
}

[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || fail 'Runner macOS Apple Silicon requis.'
cd "$root"

case "${1:-}" in
preflight)
    mkdir "$work" "$output"
    python3 -I - "$root" "$work" "$sparkle_version" <<'PY'
import base64, json, os, re, sys
from pathlib import Path
from urllib.parse import urlsplit
root, work = map(Path, sys.argv[1:3])
version = os.environ.get('RELEASE_VERSION', '')
build = os.environ.get('RELEASE_BUILD', '')
notes = os.environ.get('RELEASE_NOTES', '').strip()
url = os.environ.get('UPDATE_BASE_URL', '')
parts = urlsplit(url)
assert re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,2}', version), 'Version visible invalide.'
assert re.fullmatch(r'[1-9][0-9]{0,8}', build) and int(build) > 1, 'Build invalide.'
assert notes, 'Notes de version requises.'
assert parts.scheme == 'https' and parts.hostname and parts.username is None and parts.password is None and not re.search(r'[\s\x00-\x1f?#\\]', url), 'URL de canal invalide.'
assert len(base64.b64decode(os.environ.get('UPDATE_PUBLIC_ED_KEY', ''), validate=True)) == 32, 'Clé publique Ed25519 invalide.'
assert re.fullmatch(r'[A-Z0-9]{10}', os.environ.get('APPLE_TEAM_ID', '')), 'Apple Team ID requis.'
lock = root / 'Crunchyflix/Crunchyflix.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved'
project = root / 'Crunchyflix/Crunchyflix.xcodeproj/project.pbxproj'
assert any(p.get('identity') == 'sparkle' and p.get('state', {}).get('version') == sys.argv[3] and p.get('state', {}).get('revision') == 'ab7d71291238df6e0492143b120c9b696a35f603' for p in json.loads(lock.read_text())['pins']), 'Sparkle doit être intégré et épinglé à la révision approuvée.'
assert 'productName = Sparkle;' in project.read_text(), 'Sparkle doit être lié à la cible app.'
(work / 'notes.txt').write_text(notes, encoding='utf-8')
PY
    if [[ "$FIRST_RELEASE" == true ]]; then
        http="$(/usr/bin/curl --silent --show-error --proto '=https' --max-time 30 --output /dev/null --write-out '%{http_code}' "${UPDATE_BASE_URL%/}/appcast.xml")"
        [[ "$http" == 404 ]] || fail 'Le premier flux exige un retour HTTPS 404 pour appcast.xml.'
    else
        /usr/bin/curl --fail --silent --show-error --proto '=https' --max-time 30 --max-filesize 5242880 \
            --output "$work/previous-appcast.xml" "${UPDATE_BASE_URL%/}/appcast.xml"
    fi
    ;;
import-certificate)
    [[ -n "${DEVELOPER_ID_P12_BASE64:-}" && -n "${DEVELOPER_ID_P12_PASSWORD:-}" ]] || fail 'Certificat Developer ID et mot de passe manquants.'
    p12="$work/developer-id.p12"
    trap 'rm -f -- "$p12"' EXIT
    printf '%s' "$DEVELOPER_ID_P12_BASE64" | /usr/bin/base64 -D > "$p12"
    password="$(/usr/bin/openssl rand -hex 32)"
    /usr/bin/security create-keychain -p "$password" "$keychain"
    /usr/bin/security set-keychain-settings -lut 7200 "$keychain"
    /usr/bin/security unlock-keychain -p "$password" "$keychain"
    /usr/bin/security list-keychains -d user -s "$keychain"
    /usr/bin/security import "$p12" -k "$keychain" -P "$DEVELOPER_ID_P12_PASSWORD" -T /usr/bin/codesign
    /usr/bin/security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
    /usr/bin/security find-identity -v -p codesigning "$keychain" | python3 -I -c '
import re,sys
matches=re.findall(r"\b([0-9A-F]{40}) +\"Developer ID Application:[^\"\n]*\(" + re.escape(sys.argv[1]) + r"\)\"", sys.stdin.read())
if len(matches) != 1: sys.exit("Il faut une identité Developer ID Application unique pour cette équipe.")
print(matches[0])' "$APPLE_TEAM_ID" > "$work/identity"
    ;;
build)
    identity="$(<"$work/identity")"
    xcodebuild -project "$project" -scheme Crunchyflix -destination 'platform=macOS,arch=arm64' \
        -derivedDataPath "$work/tests" -parallel-testing-enabled NO -onlyUsePackageVersionsFromResolvedFile \
        CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= MPV_PREFIX="$(brew --prefix mpv)" test
    xcodebuild -project "$project" -scheme Crunchyflix -configuration Release \
        -destination 'platform=macOS,arch=arm64' -derivedDataPath "$work/derived" \
        -onlyUsePackageVersionsFromResolvedFile CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$identity" \
        DEVELOPMENT_TEAM="$APPLE_TEAM_ID" ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS="--timestamp --keychain $keychain" \
        MPV_PREFIX="$(brew --prefix mpv)" 'OTHER_LDFLAGS=$(inherited) -lmpv -Wl,-headerpad_max_install_names' \
        MARKETING_VERSION="$RELEASE_VERSION" CURRENT_PROJECT_VERSION="$RELEASE_BUILD" \
        CRUNCHYFLIX_UPDATE_FEED_URL="${UPDATE_BASE_URL%/}/appcast.xml" CRUNCHYFLIX_UPDATE_PUBLIC_ED_KEY="$UPDATE_PUBLIC_ED_KEY" build
    /usr/bin/codesign -d --entitlements :- "$app" > "$work/app.xcent"
    /usr/bin/plutil -lint "$work/app.xcent"
    python3 -I scripts/bundle_mpv.py --app "$app" --brew-prefix "$(brew --prefix)"
    for lib in "$app/Contents/Frameworks/"*.dylib; do
        [[ -f "$lib" ]] || fail 'Bibliothèques de lecture absentes.'
        [[ ! -L "$lib" ]] || continue
        /usr/bin/codesign --force --timestamp --options runtime --keychain "$keychain" --sign "$identity" "$lib"
    done
    /usr/bin/codesign --force --timestamp --options runtime --keychain "$keychain" --entitlements "$work/app.xcent" --sign "$identity" "$app"
    /usr/bin/codesign --verify --deep --strict "$app"
    /usr/bin/codesign --verify --strict -R "anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"$APPLE_TEAM_ID\" and identifier \"kuro-corp.Crunchyflix\"" "$app"
    ;;
notarize)
    [[ -n "${APPLE_NOTARY_KEY_BASE64:-}" && -n "${APPLE_NOTARY_KEY_ID:-}" && -n "${APPLE_NOTARY_ISSUER:-}" ]] || fail 'Identifiants Apple de notarisation manquants.'
    identity="$(<"$work/identity")"
    notary_key="$work/notary.p8"
    trap 'rm -f -- "$notary_key"' EXIT
    printf '%s' "$APPLE_NOTARY_KEY_BASE64" | /usr/bin/base64 -D > "$notary_key"
    /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$work/notary-app.zip"
    notarize "$work/notary-app.zip"
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    /usr/sbin/spctl --assess --type execute "$app"
    mkdir "$work/disk-image"
    /usr/bin/ditto "$app" "$work/disk-image/Crunchyflix.app"
    ln -s /Applications "$work/disk-image/Applications"
    dmg="$output/Crunchyflix-$RELEASE_VERSION-$RELEASE_BUILD-arm64.dmg"
    /usr/bin/hdiutil create -srcfolder "$work/disk-image" -volname Crunchyflix -format UDZO "$dmg"
    /usr/bin/codesign --timestamp --keychain "$keychain" --sign "$identity" "$dmg"
    notarize "$dmg"
    xcrun stapler staple "$dmg"
    xcrun stapler validate "$dmg"
    /usr/bin/hdiutil verify "$dmg"
    /usr/sbin/spctl --assess --type open --context context:primary-signature "$dmg"
    ;;
update)
    [[ -n "${SPARKLE_PRIVATE_ED_KEY:-}" ]] || fail 'Clé privée Sparkle manquante.'
    tools="$work/sparkle-tools"
    archive="$work/Sparkle-$sparkle_version.tar.xz"
    private="$work/sparkle.key"
    trap 'rm -f -- "$private"' EXIT
    mkdir "$tools"
    /usr/bin/curl --fail --silent --show-error --location --retry 3 --max-time 120 \
        --proto '=https' --proto-redir '=https' --output "$archive" \
        "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
    printf '%s  %s\n' "$sparkle_archive_sha256" "$archive" | /usr/bin/shasum -a 256 -c -
    /usr/bin/tar -xf "$archive" -C "$tools"
    printf '%s' "$SPARKLE_PRIVATE_ED_KEY" > "$private"
    unset SPARKLE_PRIVATE_ED_KEY
    /usr/bin/security default-keychain -d user -s "$keychain"
    "$tools/bin/generate_keys" --account "$account" -f "$private"
    rm -f -- "$private"
    if [[ "$FIRST_RELEASE" == true ]]; then
        baseline=(--first-release)
    else
        baseline=(--previous-appcast "$work/previous-appcast.xml")
    fi
    python3 -I scripts/prepare_update.py --app "$app" --tools "$tools/bin" \
        --account "$account" --base-url "$UPDATE_BASE_URL" --notes "$work/notes.txt" \
        --output "$output/update" "${baseline[@]}"
    (cd "$output" && /usr/bin/shasum -a 256 ./*.dmg update/*.zip update/appcast.xml > SHA256SUMS)
    ;;
*) fail 'Usage : release-macos.sh {preflight|import-certificate|build|notarize|update}' ;;
esac
