import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_cache/media_cache.dart';
import 'package:media_cache_video_player/src/media_cache_source.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart'
    show VideoFormat;

void main() {
  test('returns null when there is nothing to send', () {
    expect(MediaCacheSource.serializeStreamOptions(null, null, null), isNull);
    expect(MediaCacheSource.serializeStreamOptions(null, '', null), isNull);
  });

  test('carries request and streaming options', () {
    final String? json = MediaCacheSource.serializeStreamOptions(
      const StreamingSessionOptions(
        ttl: 60,
        tags: <String>['a'],
        headers: <String, String>{'Authorization': 'Bearer x'},
        pinned: true,
        includeQueryString: false,
        prefetchSeconds: 3,
        bitrate: 'lowest',
        videoEvictionMode: VideoShape.chunk,
        maxInMemoryBodyBytes: 4096,
      ),
      'dash',
      null,
    );
    final map = jsonDecode(json!) as Map<String, dynamic>;
    expect(map['ttl'], 60);
    expect(map['maxInMemoryBodyBytes'], 4096);
    expect(map['tags'], <String>['a']);
    expect(map['headerKeys'], <String>['Authorization']);
    expect(map['headerValues'], <String>['Bearer x']);
    expect(map['pinned'], true);
    expect(map['includeQueryString'], false);
    expect(map['prefetchSeconds'], 3);
    expect(map['bitrate'], 'lowest');
    expect(map['videoEvictionMode'], 'chunk');
    expect(map['format'], 'dash');
    expect(map.containsKey('prefetchBytes'), isFalse);
    expect(map.containsKey('strategy'), isFalse);
  });

  test('carries the strategy as a type or a descriptor', () {
    Object? strategyOf(CacheStrategy strategy) => (jsonDecode(
          MediaCacheSource.serializeStreamOptions(
            GetOptions(strategy: strategy),
            null,
            null,
          )!,
        ) as Map<String, dynamic>)['strategy'];
    expect(strategyOf(CacheStrategy.cacheOnly), 'cache-only');
    expect(strategyOf(const NetworkFirst(fallbackAfterMs: 400)), {
      'type': 'network-first',
      'fallbackAfterMs': 400,
    });
  });

  test('carries only the timeouts that are set', () {
    Map<String, dynamic> mapOf(GetOptions opts) => jsonDecode(
          MediaCacheSource.serializeStreamOptions(opts, null, null)!,
        ) as Map<String, dynamic>;
    expect(
      mapOf(const GetOptions(timeouts: TransportTimeouts(stallMs: 60000)))[
          'timeouts'],
      {'stallMs': 60000},
    );
    expect(mapOf(const GetOptions()).containsKey('timeouts'), isFalse);
  });

  test('an explicit eviction mode wins over the options one', () {
    final String? json = MediaCacheSource.serializeStreamOptions(
      const StreamingSessionOptions(videoEvictionMode: VideoShape.chunk),
      null,
      VideoShape.whole,
    );
    expect(
      (jsonDecode(json!) as Map<String, dynamic>)['videoEvictionMode'],
      'whole',
    );
  });

  test('maps format hints to the names the players read', () {
    expect(MediaCacheSource.formatName(VideoFormat.hls), 'hls');
    expect(MediaCacheSource.formatName(VideoFormat.dash), 'dash');
    expect(MediaCacheSource.formatName(VideoFormat.other), 'progressive');
    expect(MediaCacheSource.formatName(VideoFormat.ss), isNull);
    expect(MediaCacheSource.formatName(null), isNull);
  });
}
