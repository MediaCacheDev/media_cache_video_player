# media_cache_video_player

Cache-backed video playback for Flutter's `video_player`, built on
[media-cache](https://mediacache.dev).

Apps keep using `video_player`'s `VideoPlayerController` API and widgets.
A `CachedVideoPlayerController` streams through a media-cache cache, or
downloads the whole file first, and plays from the cache when the video is
already there. To use it in an app, see the
[`media_cache_video_player` README](packages/media_cache_video_player/README.md).

## Packages

| Package | What it is | Version |
| :-- | :-- | :-- |
| [`media_cache_video_player`](packages/media_cache_video_player) | `CachedVideoPlayerController`, in pure Dart | 2.14.1+1 |
| [`media_cache_video_player_android`](packages/media_cache_video_player_android) | `video_player_android`, with media-cache in ExoPlayer | 2.13.0+2 |
| [`media_cache_video_player_avfoundation`](packages/media_cache_video_player_avfoundation) | `video_player_avfoundation`, with media-cache in AVPlayer | 2.12.1+1 |

The two players are the official implementations, renamed so they can't
clash with them, plus the cache integration. Each declares
`implements: video_player`, so an app that depends on them directly gets
them instead of the official ones. Every controller still plays through them;
only a `CachedVideoPlayerController` uses the cache.

Every package's version is the upstream release it is based on, plus `+N` for
our releases on that base: `2.13.0+1` is the first release based on
`video_player_android` 2.13.0. The controller's base is the `video_player`
release it extends and is tested with, so an app on `video_player` 2.14 uses
controller 2.14.x.

The players need Flutter 3.44 or later, as the upstream releases they are
based on do.

## How the controller reaches the player

`CachedVideoPlayerController` extends `VideoPlayerController`, so
`video_player` creates the player as usual. The controller registers its
cache configuration under a ticket, which travels to the player in the
`x-media-cache-player` HTTP header. The player claims the ticket in
`createWithOptions`, removes the header, and hands the configuration to the
native side in five extra pigeon `CreationOptions` fields. Without a ticket,
creation is unchanged from upstream.

## Syncing with upstream

`upstream/main` holds only imports of upstream releases, made by
`scripts/import_upstream.py`. The script downloads the release from pub.dev,
renames the packages, Kotlin packages, Obj-C prefix (`FVP` to `MCVP`),
channels and platform-view types, fails if any old name is left, and records
the base in `upstream.json`. `main` adds the cache integration, and takes a
new upstream release by merging `upstream/main`:

```sh
git switch upstream/main
scripts/import_upstream.py android 2.14.0
git commit -am "Import video_player_android 2.14.0"
git switch main
git merge upstream/main
```

A rename the script missed is fixed in the script on `upstream/main` and
re-imported, never by hand on `main`. When upstream's newest releases need a
newer Flutter than `main` supports, they get their own line: an
`upstream/<line>` branch merged into a line branch.

## Development

The `Makefile` is the interface:

| Target | Does |
| :-- | :-- |
| `make get`, `make analyze`, `make test` | pub get, analysis and unit tests of every package |
| `make pigeon` | regenerates the players' pigeon code, formatted as flutter/packages formats it |
| `make publish-local` | publishes the packages to the local unpub registry |
| `make publish-dry-run`, `make publish` | validates the packages for pub.dev, or publishes them there |
| `make e2e-android`, `make e2e-ios` | the example app's integration tests on a device (`DEVICE=…`) |

Each player pins pigeon to the version upstream used, so regenerated code
differs from upstream's only where `pigeons/` does. `make pigeon` downloads
ktfmt 0.46 (about 66 MB) into `.tools/` the first time, to format Kotlin.

The packages and the example resolve dependencies from a registry, as a
user's app does, never from source: the local registries of the
[media-cache](https://github.com/MediaCacheDev/media-cache) repo, so they can be
tested against a media-cache release before it is published:

- `make unpub-start publish-local-pub` in media-cache serves `media_cache` at
  `localhost:4000`, where `make publish-local` here publishes these packages;
- `make build-aar` in media-cache puts the Android SDK in `~/.m2`;
- `make publish-local-spm` in media-cache builds MediaCacheKit, and
  `make e2e-ios` points the example's SwiftPM resolution at it.

The players' `pubspec_overrides.yaml` point them at the controller in this
repo while you work on both. `.pubignore` keeps it out of the published
packages.

The integration tests fetch from media-cache's test server:
`node test-server/index.js` in media-cache, on port 4567.

The example's integration tests cover how the player fits into an app:
that Flutter selects our players, `chewie`, plain uncached controllers,
concurrent controllers and a failed download. The cache playback suite
(progressive, download, HLS, DASH, cache keys, bitrate caps) runs in
media-cache's Flutter tester app, which installs these packages from the
local unpub (`make install-test-app-flutter` there publishes them from a
checkout of this repo beside it). Run it after changing a player.

### Publishing

Releases are published to pub.dev from a maintainer's machine, after
`media_cache` (published from media-cache): `make publish` uploads the
controller, then the two players, and skips any version pub.dev already has.
It needs `dart pub login` once, and refuses to run in CI or with uncommitted
changes. `make publish-dry-run` validates the packages without uploading,
resolving from the local unpub so it works before `media_cache` is released.

## Licence

`media_cache_video_player` is MIT licensed. The two players are derived from
the Flutter project's `video_player` implementations and keep their
BSD 3-Clause licence, which also covers our changes to them. See each
package's `LICENSE`.
