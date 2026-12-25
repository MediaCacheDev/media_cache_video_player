## 2.13.0+2

- Fixes a crash (SIGSEGV) when a player is disposed while a segment is still
  loading, most often seen when scrolling quickly past several HLS or DASH
  players ([#1](https://github.com/MediaCacheDev/media_cache_video_player/issues/1)).
  The player now releases ExoPlayer before closing its cache data sources, and
  requires media-cache 1.0.1, which makes closing them safe while ExoPlayer's
  loader threads are still inside them.
- Disposing a progressive (MP4) player in full-download mode now stops its
  background download for good, so a loader thread still finishing cannot
  start it again.

## 2.13.0+1

- First release, based on `video_player_android` 2.13.0. Plays
  `CachedVideoPlayerController`s through their `media_cache` cache.
