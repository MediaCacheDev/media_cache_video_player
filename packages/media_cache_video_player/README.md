<p align="center">
  <a href="https://mediacache.dev"><img src="https://raw.githubusercontent.com/MediaCacheDev/media-cache/main/website/static/img/mediacache-logo.png" alt="MediaCache" width="220" /></a>
</p>
<p align="center">
  <a href="https://mediacache.dev"><strong>mediacache.dev</strong></a>
</p>
<p align="center">
  <a href="https://pub.dev/packages/media_cache_video_player"><img src="https://img.shields.io/pub/v/media_cache_video_player" alt="pub.dev version" /></a>
  <a href="https://github.com/MediaCacheDev/media_cache_video_player/blob/main/packages/media_cache_video_player/LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license" /></a>
  <a href="https://mediacache.dev/getting-started/quick-start/?platform=flutter"><img src="https://img.shields.io/badge/docs-mediacache.dev-0a7ea4" alt="Documentation" /></a>
  <a href="https://pub.dev/documentation/media_cache_video_player/latest/"><img src="https://img.shields.io/badge/API-reference-0a7ea4" alt="API reference" /></a>
</p>

# media_cache_video_player

**Cached video playback for Flutter's `video_player`, on Android and iOS.**

Videos start playing at once and cache while they play, so the next play comes
from disk, works offline and costs no bandwidth. MP4 and HLS everywhere, and
WebM and DASH on Android, stream through
[MediaCache](https://mediacache.dev) into ExoPlayer and AVPlayer, with
prefetching, partial caching, bitrate caps and every cache policy of
[`media_cache`](https://pub.dev/packages/media_cache): strategies, TTL, eviction,
pinning and tags. And it changes nothing in your player code: the controller is
a real `VideoPlayerController`, so `VideoPlayer`, `chewie` and anything else
built on `video_player` play cached video as they are.

**[Website](https://mediacache.dev/getting-started/quick-start/?platform=flutter)** · **[Full MediaCache documentation on GitHub](https://github.com/MediaCacheDev/media-cache#readme)** · **[API reference](https://pub.dev/documentation/media_cache_video_player/latest/)** · **[Source](https://github.com/MediaCacheDev/media_cache_video_player)**

`CachedVideoPlayerController` is a `VideoPlayerController` that plays through a
[`media_cache`](https://pub.dev/packages/media_cache) cache, on Android
(ExoPlayer) and iOS (AVPlayer):

- `CachedVideoPlayerController.streaming` - **stream-while-caching**. Playback
  starts immediately, and the native player reads through the cache while it
  fills behind the playhead. The next play is served from disk.
- `CachedVideoPlayerController.download` - **download-then-play**. The whole
  file is cached first, then played as a local file. Best for short clips.

It is a real `VideoPlayerController`, so it works with `video_player`'s
`VideoPlayer` widget and with packages built on `video_player`, such as
`chewie`. Plain `VideoPlayerController`s in the same app keep playing uncached.

The cache is reached through two players that replace `video_player`'s own on
each platform, `media_cache_video_player_android` and
`media_cache_video_player_avfoundation`. They are `video_player_android` and
`video_player_avfoundation` with the cache added. Like this package, each is
versioned as the upstream release it is based on plus `+N`: this package
follows `video_player`, the players follow `video_player_android` and
`video_player_avfoundation`. Web and desktop are not supported.

## Install

```yaml
dependencies:
  video_player: ^2.14.1
  media_cache: ^1.0.1
  media_cache_video_player: ^2.14.1
  media_cache_video_player_android: ^2.13.0+2
  media_cache_video_player_avfoundation: ^2.12.1
```

The two players must be direct dependencies of your app: that is what makes
Flutter use them instead of `video_player`'s. Without them,
`CachedVideoPlayerController.initialize()` throws an error naming the missing
package.

It needs Flutter 3.44 or later, and on iOS a minimum deployment target of 15.0;
see [`media_cache`](https://pub.dev/packages/media_cache) for the iOS setup.

## Usage

```dart
import 'package:media_cache/media_cache.dart';
import 'package:media_cache_video_player/media_cache_video_player.dart';
import 'package:video_player/video_player.dart';

final cache = await MediaCache.create();

final controller = CachedVideoPlayerController.streaming(
  cache,
  Uri.parse('https://cdn.example.com/movie.mp4'),
);
await controller.initialize();
await controller.play();

// In your widget tree:
AspectRatio(
  aspectRatio: controller.value.aspectRatio,
  child: VideoPlayer(controller),
);
```

`streaming` takes the same item-level options as the cache's own streaming
calls: `downloadMode`, `cacheStrategy`, `videoEvictionMode`, `formatHint` for
HLS and DASH URLs without an extension, and `getOptions`, which accepts a
`StreamingSessionOptions` for the prefetch and bitrate settings. Anything left
unset uses the cache's configuration.

## Documentation

- **[mediacache.dev](https://mediacache.dev/getting-started/quick-start/?platform=flutter)**,
  with guides for every cache feature.
- **[API reference](https://pub.dev/documentation/media_cache_video_player/latest/)**.
- **[The full MediaCache documentation on GitHub](https://github.com/MediaCacheDev/media-cache#readme)**,
  in one README, including the video player's section.
- **[This package's source](https://github.com/MediaCacheDev/media_cache_video_player)**,
  with the two players and how they track upstream.

## License

MIT, like `media_cache`. The two players are derived from the Flutter project's
`video_player` implementations and keep their BSD 3-Clause licence.
