<p align="center">
  <a href="https://mediacache.dev"><img src="https://raw.githubusercontent.com/MediaCacheDev/media-cache/main/website/static/img/mediacache-logo.png" alt="MediaCache" width="220" /></a>
</p>
<p align="center">
  <a href="https://mediacache.dev"><strong>mediacache.dev</strong></a>
</p>
<p align="center">
  <a href="https://pub.dev/packages/media_cache_video_player_avfoundation"><img src="https://img.shields.io/pub/v/media_cache_video_player_avfoundation" alt="pub.dev version" /></a>
  <a href="https://github.com/MediaCacheDev/media_cache_video_player/blob/main/packages/media_cache_video_player_avfoundation/LICENSE"><img src="https://img.shields.io/badge/license-BSD--3--Clause-blue" alt="BSD 3-Clause license" /></a>
  <a href="https://mediacache.dev/getting-started/quick-start/?platform=flutter"><img src="https://img.shields.io/badge/docs-mediacache.dev-0a7ea4" alt="Documentation" /></a>
  <a href="https://pub.dev/documentation/media_cache_video_player/latest/"><img src="https://img.shields.io/badge/API-reference-0a7ea4" alt="API reference" /></a>
</p>

# media_cache_video_player_avfoundation

The iOS implementation of `video_player` used by
[`media_cache_video_player`](https://pub.dev/packages/media_cache_video_player):
it plays video in AVPlayer through a [MediaCache](https://mediacache.dev)
cache, so videos start at once, cache while they play and replay offline, for
MP4 and HLS.

It is [`video_player_avfoundation`](https://pub.dev/packages/video_player_avfoundation)
with one addition: a `CachedVideoPlayerController` plays through its
[`media_cache`](https://pub.dev/packages/media_cache) cache. Every other
controller plays exactly as it would with `video_player_avfoundation`.

The version is the `video_player_avfoundation` release it is based on, plus
`+N` for our releases on that base: 2.12.1+1 is based on 2.12.1.

It needs iOS 15 or later. On macOS, apps keep `video_player_avfoundation`.

## Usage

Add it to your app's dependencies, as described in the
[`media_cache_video_player` README](https://pub.dev/packages/media_cache_video_player).
It has to be a direct dependency: that is what makes Flutter select it instead
of `video_player_avfoundation`.

## Links

**[Website](https://mediacache.dev/getting-started/quick-start/?platform=flutter)** · **[Full MediaCache documentation on GitHub](https://github.com/MediaCacheDev/media-cache#readme)** · **[API reference](https://pub.dev/documentation/media_cache_video_player/latest/)** · **[Source](https://github.com/MediaCacheDev/media_cache_video_player)**

## License

BSD 3-Clause, as `video_player_avfoundation` is: see [LICENSE](LICENSE).
