/// Cache-backed controllers for `video_player`.
///
/// Use [CachedVideoPlayerController] where you'd use a `VideoPlayerController`.
/// The app also depends on `video_player`, `media_cache`, and this package's
/// two players, `media_cache_video_player_android` and
/// `media_cache_video_player_avfoundation`.
library;

export 'package:media_cache/media_cache.dart'
    show
        CacheStrategy,
        CachedMedia,
        DownloadPriority,
        GetOptions,
        NetworkFirst,
        StreamingSessionOptions,
        VideoDownloadMode,
        VideoShape;

export 'src/cached_video_player_controller.dart';
