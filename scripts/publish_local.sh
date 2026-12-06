#!/usr/bin/env bash
#
# Publishes packages to the local unpub registry that media-cache's tester
# setup runs (`make unpub-start` in media-cache), replacing a version that is
# already there, so the example app installs them as a user would.
#
#   scripts/publish_local.sh [package ...]     # default: all, controller first
#
# unpub keeps metadata in MongoDB and tarballs on disk; both are removed for
# each package before it is published again. Needs mongosh.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REGISTRY_URL="${UNPUB_URL:-http://localhost:4000}"
MONGO_URI="${MONGO_URI:-mongodb://localhost:27017/dart_pub}"
STORAGE_DIR="${UNPUB_STORAGE:-$HOME/code/media-cache/.local-registries/unpub}"

if [ $# -eq 0 ]; then
  set -- media_cache_video_player media_cache_video_player_android \
    media_cache_video_player_avfoundation
fi

curl -sf -o /dev/null "$REGISTRY_URL/api/packages/media_cache" || {
  echo "unpub isn't answering at $REGISTRY_URL (or has no media_cache)." >&2
  echo "Start it from media-cache: make unpub-start && make publish-local-pub" >&2
  exit 1
}
command -v mongosh >/dev/null || { echo "mongosh is needed: brew install mongosh" >&2; exit 1; }

for pkg in "$@"; do
  dir="$ROOT/packages/$pkg"
  [ -f "$dir/pubspec.yaml" ] || { echo "No package $pkg" >&2; exit 1; }
  mongosh "$MONGO_URI" --quiet --eval "db.packages.deleteMany({name: '$pkg'})" >/dev/null
  rm -f "$STORAGE_DIR/$pkg-"*.tar.gz
  echo "Publishing $pkg to $REGISTRY_URL"
  (cd "$dir" && PUB_HOSTED_URL="$REGISTRY_URL" flutter pub publish --force 2>&1 | tail -3)
  # A republished version keeps its number, so pub would keep using the bytes
  # it cached for it, and the lockfile's hash of them.
  rm -rf "${PUB_CACHE:-$HOME/.pub-cache}/hosted/"localhost*"/$pkg-"*
  rm -f "${PUB_CACHE:-$HOME/.pub-cache}/hosted-hashes/"localhost*"/$pkg-"*.sha256
done
rm -f "$ROOT/example/pubspec.lock"
