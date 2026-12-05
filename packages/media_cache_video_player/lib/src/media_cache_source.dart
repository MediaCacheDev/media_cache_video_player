import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:media_cache/media_cache.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Where a cache-backed controller gets its bytes from.
///
/// * streaming (stream-while-cache): the native player reads through the
///   cache data source (Android) / resource loader (iOS), downloading ranges
///   on demand while it plays.
/// * download (download-then-play): `cache.get()` fully downloads the file,
///   then the player plays the local file with no cache in the playback path.
@immutable
class MediaCacheSource {
  /// Stream-while-cache through [cache].
  const MediaCacheSource.streaming({
    required this.cache,
    this.downloadMode = VideoDownloadMode.progressive,
    this.cacheStrategy,
    this.getOptions,
    this.videoEvictionMode,
  }) : isDownload = false;

  /// Download into [cache] first, then play the local file.
  const MediaCacheSource.download({required this.cache, this.getOptions})
    : isDownload = true,
      downloadMode = VideoDownloadMode.full,
      cacheStrategy = null,
      videoEvictionMode = null;

  /// The cache the video is read from / downloaded into.
  final MediaCache cache;

  /// Whether this is the download-then-play tier.
  final bool isDownload;

  /// Sequential head-first vs whole-file download while streaming.
  final VideoDownloadMode downloadMode;

  /// Cache/network precedence for the streaming session. `null` uses the
  /// cache default.
  final CacheStrategy? cacheStrategy;

  /// Per-request options. The download tier passes them to `cache.get()`; the
  /// streaming tier forwards them to the native cache session so the streamed
  /// video is a normal cache entry (TTL, tags, headers, priority, ...).
  final GetOptions? getOptions;

  /// Per-call eviction unit for the streaming tier. `null` inherits the cache
  /// default, which is not the same as an explicit [VideoShape.whole].
  final VideoShape? videoEvictionMode;

  /// Downloads [url] into the cache and returns a data source for the local
  /// file. Only valid for the download tier.
  Future<DataSource> download(String url) async {
    assert(isDownload, 'download() is only for the download tier');
    final CachedMedia? media = await cache.get(url, options: getOptions);
    final String? src = media?.src;
    if (src == null || src.isEmpty) {
      throw StateError('Download produced no local file for $url');
    }
    return DataSource(
      sourceType: DataSourceType.file,
      uri: src.contains('://') ? src : Uri.file(src).toString(),
    );
  }

  /// Android reads the format from the Pigeon `formatHint`; iOS reads it from
  /// the stream options JSON.
  static String? formatName(VideoFormat? format) => switch (format) {
    VideoFormat.hls => 'hls',
    VideoFormat.dash => 'dash',
    VideoFormat.other => 'progressive',
    VideoFormat.ss || null => null,
  };

  /// Serializes [opts] into the JSON bundle the native players parse into a
  /// cache `GetOptions` / `mc_get_options_t`. Returns `null` when there is
  /// nothing to send, so the native side takes the narrow (downloadMode +
  /// strategy) path. Keys mirror the `media_cache` MethodChannel `get()`
  /// payload. `resolveSignedUrl` is omitted: a callback can't cross the player
  /// boundary, so resolve signed URLs in Dart and pass the resolved URL.
  static String? serializeStreamOptions(
    GetOptions? opts,
    String? format,
    VideoShape? videoEvictionMode,
  ) {
    if (opts == null &&
        (format == null || format.isEmpty) &&
        videoEvictionMode == null) {
      return null;
    }
    // The eviction unit travels inside the bundle on Android (the data source
    // factory reads it off the parsed session options).
    final VideoShape? shape =
        videoEvictionMode ??
        (opts is StreamingSessionOptions ? opts.videoEvictionMode : null);
    final map = <String, dynamic>{
      if (shape != null) 'videoEvictionMode': shape.wireValue,
      if (format != null && format.isNotEmpty) 'format': format,
      if (opts != null) ...{
        if (opts.strategy case final strategy?)
          'strategy': strategy.config.isEmpty
              ? strategy.type
              : {...strategy.config, 'type': strategy.type},
        'ttl': opts.ttl ?? -1,
        if (opts.cacheKey != null) 'cacheKey': opts.cacheKey,
        'ignoreServerHeaders': opts.ignoreServerHeaders ? 1 : 0,
        if (opts.tags.isNotEmpty) 'tags': opts.tags,
        if (opts.headers.isNotEmpty) 'headerKeys': opts.headers.keys.toList(),
        if (opts.headers.isNotEmpty)
          'headerValues': opts.headers.values.toList(),
        'pinned': opts.pinned,
        'priority': opts.priority.value,
        if (opts.includeQueryString != null)
          'includeQueryString': opts.includeQueryString,
        if (opts.retry != null)
          'retryConfigJson': jsonEncode(opts.retry!.toJson()),
        if (opts.timeouts != null) 'timeouts': opts.timeouts!.toJson(),
        if (opts.maxInMemoryBodyBytes != null)
          'maxInMemoryBodyBytes': opts.maxInMemoryBodyBytes,
        if (opts is StreamingSessionOptions) ...{
          if (opts.prefetchBytes != 0) 'prefetchBytes': opts.prefetchBytes,
          if (opts.prefetchSeconds != 0)
            'prefetchSeconds': opts.prefetchSeconds,
          if (opts.fetchAheadSeconds != 0)
            'fetchAheadSeconds': opts.fetchAheadSeconds,
          if (opts.videoStorageMode != null)
            'videoStorageMode': opts.videoStorageMode!.wireValue,
          if (opts.chunkSizeBytes != 0) 'chunkSizeBytes': opts.chunkSizeBytes,
          if (opts.bitrate != null && opts.bitrate!.isNotEmpty)
            'bitrate': opts.bitrate,
        },
      },
    };
    return jsonEncode(map);
  }
}
