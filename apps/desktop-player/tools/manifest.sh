#!/usr/bin/env bash
# Writes what installed players and the website need next to the packaged installer, in dist/:
#   player-latest.json                  the update manifest (src/update.rs): version, installer url, sha256, min_version
#   premiere-ecoute-player-setup.exe    the installer under a name that never changes (the "Download" link)
# Run it after tools/package.sh. The installer url points at the GitHub release of TAG.
# usage: tools/manifest.sh <tag>        (MIN_VERSION=0.2.0 forces older players to update at once)
set -euo pipefail
cd "$(dirname "$0")/.."
tag=${1:?usage: tools/manifest.sh <tag>}
name=premiere-ecoute-player
version=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)
setup="dist/$name-$version-setup.exe"
[ -f "$setup" ] || { echo "$setup is missing: run tools/package.sh first" >&2; exit 1; }

sha=$(sha256sum "$setup" | cut -d' ' -f1)
repo=${GITHUB_REPOSITORY:-mjanv/premiere-ecoute}
min=null
if [ -n "${MIN_VERSION:-}" ]; then
  # A minimum above the shipped version can never be met: players would reinstall in a loop.
  [ "$(printf '%s\n%s\n' "$MIN_VERSION" "$version" | sort -V | tail -1)" = "$version" ] \
    || { echo "MIN_VERSION $MIN_VERSION is above this release's version $version" >&2; exit 1; }
  min="\"$MIN_VERSION\""
fi

cat > dist/player-latest.json <<JSON
{"version":"$version","url":"https://github.com/$repo/releases/download/$tag/$name-$version-setup.exe","sha256":"$sha","min_version":$min}
JSON
cp "$setup" "dist/$name-setup.exe"
cat dist/player-latest.json
