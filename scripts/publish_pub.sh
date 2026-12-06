#!/usr/bin/env bash
#
# Publishes the packages to pub.dev: the controller first, then the two
# players, which depend on it.
#
#   scripts/publish_pub.sh                       # publish all three
#   scripts/publish_pub.sh --dry-run             # validate, upload nothing
#   scripts/publish_pub.sh [--dry-run] pkg ...   # only these, in the order given
#
# media_cache is published from media-cache, and must be on pub.dev first:
# pub.dev only accepts a package whose dependencies it can resolve. A dry run
# resolves from PUB_HOSTED_URL instead (the Makefile points it at the local
# unpub registry), so it works before media_cache is released.
#
# Versions pub.dev already has are skipped, so a failed run can be re-run.
# Publishing happens on a maintainer's machine, never in CI. One-time setup:
# `dart pub login`.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PUB_DEV=https://pub.dev
DRY_RUN=0

if [ "${1:-}" = "--dry-run" ]; then DRY_RUN=1; shift; fi
if [ $# -eq 0 ]; then
  set -- media_cache_video_player media_cache_video_player_android \
    media_cache_video_player_avfoundation
fi

if [ -n "${CI:-}" ] || [ -n "${GITHUB_ACTIONS:-}" ]; then
  echo "Publishing runs on a maintainer's machine, not in CI (CI or GITHUB_ACTIONS is set)." >&2
  exit 1
fi

version_of() { sed -n 's/^version:[[:space:]]*//p' "$ROOT/packages/$1/pubspec.yaml"; }

on_pub_dev() {
  curl -sf -o /dev/null --max-time 10 "$PUB_DEV/api/packages/$1/versions/${2//+/%2B}"
}

if [ "$DRY_RUN" -eq 0 ]; then
  export PUB_HOSTED_URL="$PUB_DEV"
  if [ -n "$(git -C "$ROOT" status --porcelain)" ]; then
    echo "The working tree has uncommitted changes; publish from a clean checkout." >&2
    exit 1
  fi
  media_cache_floor="$(sed -n 's/^  media_cache:[[:space:]]*\^//p' \
    "$ROOT/packages/media_cache_video_player/pubspec.yaml")"
  on_pub_dev media_cache "$media_cache_floor" || {
    echo "media_cache $media_cache_floor isn't on pub.dev yet. Publish it from media-cache first." >&2
    exit 1
  }
fi

for pkg in "$@"; do
  [ -f "$ROOT/packages/$pkg/pubspec.yaml" ] || { echo "No package $pkg" >&2; exit 1; }
  version="$(version_of "$pkg")"

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "Validating $pkg $version"
    (cd "$ROOT/packages/$pkg" && flutter pub publish --dry-run)
    continue
  fi

  if on_pub_dev "$pkg" "$version"; then
    echo "$pkg $version is already on pub.dev, skipping"
    continue
  fi
  echo "Publishing $pkg $version to pub.dev"
  (cd "$ROOT/packages/$pkg" && flutter pub publish --force)

  # The players' pub.dev analysis resolves the controller just published.
  for _ in $(seq 1 30); do
    on_pub_dev "$pkg" "$version" && break
    sleep 5
  done
  on_pub_dev "$pkg" "$version" || echo "$pkg $version isn't visible on pub.dev yet; continuing." >&2
done
