import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_cache/media_cache.dart'
    show CacheStrategy, GetOptions, MediaCache, VideoDownloadMode, VideoShape;
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart'
    show DataSource, VideoPlayerPlatform;

import 'media_cache_source.dart';
import 'player_tickets.dart';

/// A [VideoPlayerController] that plays through a media cache.
///
/// It is the official `video_player` type, so it works wherever a
/// [VideoPlayerController] does: the [VideoPlayer] widget, `chewie`, and other
/// packages built on `video_player`.
///
/// Cached playback needs this package's players: add
/// `media_cache_video_player_android` and `media_cache_video_player_avfoundation`
/// to the app's dependencies. [initialize] throws a [StateError] naming the
/// missing package otherwise.
class CachedVideoPlayerController extends VideoPlayerController {
  /// Streams [url] through [cache] (stream-while-cache).
  ///
  /// The native player reads through the cache, downloading byte ranges on
  /// demand while it plays, so the video becomes a normal cache entry and
  /// replays from disk.
  ///
  /// * [downloadMode]: fetch sequentially from the head
  ///   ([VideoDownloadMode.progressive]) or download the whole file in the
  ///   background ([VideoDownloadMode.full]).
  /// * [cacheStrategy]: cache/network precedence. `null` uses the cache
  ///   default.
  /// * [getOptions]: per-request options (TTL, tags, headers, priority, cache
  ///   key, retry, ...). Pass a `StreamingSessionOptions` for the streaming
  ///   knobs (prefetch, fetch-ahead, bitrate, ...). Request headers go here.
  /// * [videoEvictionMode]: evict the video in chunks or as one unit. `null`
  ///   inherits the cache default.
  /// * [formatHint]: overrides URL-extension sniffing for adaptive streams,
  ///   e.g. a signed HLS URL without `.m3u8`. Only HLS is meaningful on iOS.
  factory CachedVideoPlayerController.streaming(
    MediaCache cache,
    Uri url, {
    VideoDownloadMode downloadMode = VideoDownloadMode.progressive,
    CacheStrategy? cacheStrategy,
    GetOptions? getOptions,
    VideoShape? videoEvictionMode,
    VideoFormat? formatHint,
    Future<ClosedCaptionFile>? closedCaptionFile,
    VideoPlayerOptions? videoPlayerOptions,
    VideoViewType viewType = VideoViewType.textureView,
  }) {
    final MediaCacheSource source = MediaCacheSource.streaming(
      cache: cache,
      downloadMode: downloadMode,
      cacheStrategy: cacheStrategy,
      getOptions: getOptions,
      videoEvictionMode: videoEvictionMode,
    );
    return CachedVideoPlayerController._(
      url,
      source,
      MediaCachePlayerTickets.register(source),
      formatHint: formatHint,
      closedCaptionFile: closedCaptionFile,
      videoPlayerOptions: videoPlayerOptions,
      viewType: viewType,
    );
  }

  /// Downloads [url] into [cache] during [initialize], then plays the local
  /// file (download-then-play).
  ///
  /// The cache is not in the playback path, so seeking is instant and exact.
  /// [getOptions] are passed to `cache.get()`. Not meaningful for HLS/DASH
  /// manifests; use [CachedVideoPlayerController.streaming] for those.
  factory CachedVideoPlayerController.download(
    MediaCache cache,
    Uri url, {
    GetOptions? getOptions,
    Future<ClosedCaptionFile>? closedCaptionFile,
    VideoPlayerOptions? videoPlayerOptions,
    VideoViewType viewType = VideoViewType.textureView,
  }) {
    final MediaCacheSource source = MediaCacheSource.download(
      cache: cache,
      getOptions: getOptions,
    );
    return CachedVideoPlayerController._(
      url,
      source,
      MediaCachePlayerTickets.register(source),
      closedCaptionFile: closedCaptionFile,
      videoPlayerOptions: videoPlayerOptions,
      viewType: viewType,
    );
  }

  CachedVideoPlayerController._(
    Uri url,
    this._source,
    this._ticket, {
    super.formatHint,
    super.closedCaptionFile,
    super.videoPlayerOptions,
    super.viewType,
  }) : super.networkUrl(
         url,
         httpHeaders: <String, String>{MediaCachePlayerTickets.header: _ticket},
       );

  final MediaCacheSource _source;
  final String _ticket;
  bool _disposed = false;

  /// Downloads the file first for the download tier, then opens the player.
  ///
  /// Throws a [StateError] if this package's player isn't the active
  /// `video_player` implementation, and an [UnsupportedError] off Android and
  /// iOS.
  @override
  Future<void> initialize() async {
    _checkPlayer();
    if (_source.isDownload) {
      // The download happens here rather than in the player: a failure inside
      // the player's create call would leave dispose() waiting forever.
      final DataSource file;
      try {
        file = await _source.download(dataSource);
      } catch (e) {
        if (!_disposed) {
          value = VideoPlayerValue.erroneous(e.toString());
        }
        rethrow;
      }
      if (_disposed) {
        return;
      }
      MediaCachePlayerTickets.setDownloaded(_ticket, file);
    }
    return super.initialize();
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    MediaCachePlayerTickets.release(_ticket);
    await super.dispose();
  }

  static void _checkPlayer() {
    if (VideoPlayerPlatform.instance is MediaCacheVideoPlayerPlatform) {
      return;
    }
    final String? package = kIsWeb
        ? null
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => 'media_cache_video_player_android',
            TargetPlatform.iOS => 'media_cache_video_player_avfoundation',
            _ => null,
          };
    if (package == null) {
      throw UnsupportedError(
        'Cache-backed video playback is only supported on Android and iOS. '
        'Use the VideoPlayerController constructors on this platform.',
      );
    }
    throw StateError(
      'CachedVideoPlayerController needs the $package package, but the '
      'active video_player implementation is '
      '${VideoPlayerPlatform.instance.runtimeType}. Add $package to the '
      "dependencies in your app's pubspec.yaml: Flutter selects it only as "
      'a direct dependency.',
    );
  }
}
