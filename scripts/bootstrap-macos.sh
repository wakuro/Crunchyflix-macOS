#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dependencies="$root/Crunchyflix/Dependencies"
scratch="$(mktemp -d "$dependencies/.bootstrap.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT

vlcui_revision=9850f460ce5f4154979d17aeae92674c1632ff53
vlckit_sha=019afdae4e2e2d0f3ac325fac8f7ba0af25dca70b9d157df7d60db88e0be8e5d

if [[ $# -gt 1 ]]; then
    echo "Usage: $0 [local VLCKit archive]" >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    cp "$1" "$scratch/vlckit.tar.xz"
else
    curl --fail --silent --show-error --location --retry 3 --max-time 300 \
        --proto '=https' --proto-redir '=https' \
        'https://download.videolan.org/pub/cocoapods/prod/VLCKit-3.7.3-319ed2c0-79128878.tar.xz' \
        --output "$scratch/vlckit.tar.xz"
fi
(cd "$scratch" && printf '%s  vlckit.tar.xz\n' "$vlckit_sha" | shasum -a 256 -c -)

git -C "$scratch" init -q upstream
git -C "$scratch/upstream" fetch -q --depth=1 https://github.com/LePips/VLCUI.git "$vlcui_revision"
test "$(git -C "$scratch/upstream" rev-parse FETCH_HEAD)" = "$vlcui_revision"

mkdir "$scratch/vlcui"
git -C "$scratch/upstream" archive FETCH_HEAD Sources LICENSE | tar -xf - -C "$scratch/vlcui"
tar -xJf "$scratch/vlckit.tar.xz" -C "$scratch" 'VLCKit - binary package/VLCKit.xcframework'
mv "$scratch/VLCKit - binary package/VLCKit.xcframework" "$scratch/vlcui/"
cp "$dependencies/VLCUI.Package.swift" "$scratch/vlcui/Package.swift"

if [[ -e "$dependencies/VLCUI" ]]; then
    mv "$dependencies/VLCUI" "$scratch/previous"
fi
if ! mv "$scratch/vlcui" "$dependencies/VLCUI"; then
    if [[ -d "$scratch/previous" ]]; then
        mv "$scratch/previous" "$dependencies/VLCUI"
    fi
    exit 1
fi
