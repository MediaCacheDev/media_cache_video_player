# media_cache_video_player_avfoundation

The iOS implementation of `video_player` used by
[`media_cache_video_player`](https://pub.dev/packages/media_cache_video_player).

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
