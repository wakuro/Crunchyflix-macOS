#!/usr/bin/env bash
# Runs only on an explicit version tag. The private key never reaches this runner.
set -euo pipefail
umask 077
repo="${GITHUB_REPOSITORY:?}"
[[ "$repo" == wakuro/Crunchyflix-macOS && "${GITHUB_EVENT_NAME:?}" == push && "${GITHUB_REF:?}" == refs/tags/* ]]
tag="${GITHUB_REF#refs/tags/}"
meta=releases/sparkle
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
work="$(mktemp -d "${RUNNER_TEMP:?}/sparkle-publication.XXXXXXXX")"
python3 -I - "$meta" "$tag" > "$work/manifest" <<'PY'
import json, re, sys
from pathlib import Path
meta, tag = Path(sys.argv[1]), sys.argv[2]
manifest = json.loads((meta / 'manifest.json').read_bytes())
assert set(manifest) == {'run', 'source_sha', 'tag', 'build'} and manifest['tag'] == tag
assert type(manifest['run']) is int and manifest['run'] > 0
assert type(manifest['build']) is int and manifest['build'] > 3
assert re.fullmatch(r'[0-9a-f]{40}', manifest['source_sha'])
config = json.loads(Path('scripts/sparkle-test-channel.json').read_bytes())
assert config['version'] == tag[1:] and config['build'] == manifest['build']
expected = {'appcast.xml', f'Crunchyflix-{tag[1:]}-test-arm64.dmg',
            f'Crunchyflix-{tag[1:]}-{manifest["build"]}.zip'}
names = []
for line in (meta / 'SHA256SUMS').read_text(encoding='ascii').splitlines():
    m = re.fullmatch(r'[0-9a-f]{64}  ([A-Za-z0-9.-]+)', line)
    assert m, 'Empreinte invalide'
    names.append(m[1])
assert set(names) == expected and len(names) == len(expected)
print(manifest['run']); print(manifest['source_sha']); print(manifest['build'])
PY
{
    IFS= read -r run
    IFS= read -r sha
    IFS= read -r build
} < "$work/manifest"
gh api "repos/$repo/actions/runs/$run" > "$work/run.json"
python3 -I - "$work/run.json" "$sha" <<'PY'
import json, sys
from pathlib import Path
run = json.loads(Path(sys.argv[1]).read_bytes())
assert run['head_sha'] == sys.argv[2] and run['head_branch'] == 'ci/crunchyflix-dmg-obsidian'
assert run['event'] == 'push' and run['path'].split('@', 1)[0] == '.github/workflows/macos.yml'
assert run['status'] == 'completed' and run['conclusion'] == 'success'
PY
gh run download "$run" --repo "$repo" --name Crunchyflix-sparkle-arm64 --dir "$work/files"
version="${tag#v}"
dmg="Crunchyflix-$version-test-arm64.dmg"
zip="Crunchyflix-$version-$build.zip"
cp -- "$meta/appcast.xml" "$meta/SHA256SUMS" "$work/files/"
(cd "$work/files" && sha256sum --strict -c SHA256SUMS)
if gh release view "$tag" --repo "$repo" >/dev/null 2>&1; then
    printf 'La release %s existe déjà. Aucune modification ni écrasement.\n' "$tag" >&2
    exit 1
fi
gh release create "$tag" --repo "$repo" --verify-tag --draft \
    --title "Crunchyflix $version — Apple Silicon" --notes-file "$meta/notes.md" \
    "$work/files/$dmg" "$work/files/$zip" "$work/files/appcast.xml" "$work/files/SHA256SUMS"
gh release view "$tag" --repo "$repo" --json isDraft,assets > "$work/draft.json"
python3 -I - "$work/draft.json" "$work/files" "$dmg" "$zip" <<'PY'
import json, sys
from pathlib import Path
release = json.loads(Path(sys.argv[1]).read_bytes())
assert release['isDraft']
folder = Path(sys.argv[2])
assets = {a['name']: a['size'] for a in release['assets']}
expected = {name: (folder / name).stat().st_size for name in (*sys.argv[3:], 'appcast.xml', 'SHA256SUMS')}
assert assets == expected, 'Le brouillon ne contient pas les quatre fichiers attendus.'
PY
gh release edit "$tag" --repo "$repo" --draft=false --latest
