import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_cache/media_cache.dart';
import 'package:media_cache_video_player/media_cache_video_player.dart';
import 'package:media_cache_video_player/platform.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

final Uri _url = Uri.parse('https://cdn.test/clip.mp4');

class _FakeCache extends Fake implements MediaCache {
  _FakeCache({
    this.pointer = 0x5eed,
    this.src = '/data/cache/clip.mp4',
    this.getError,
  });

  final int pointer;
  final String src;
  final Object? getError;
  final List<(String, GetOptions?)> gets = <(String, GetOptions?)>[];
  Completer<void>? getGate;

  @override
  int get nativePointerAddress => pointer;

  @override
  Future<CachedMedia?> get(String url, {GetOptions? options}) async {
    gets.add((url, options));
    await getGate?.future;
    if (getError != null) {
      throw getError!;
    }
    return CachedMedia(src: src, fromCache: false, sizeBytes: 1, cacheKey: url);
  }
}

/// A player that claims tickets as the real ones do, and records the result.
class _ClaimingPlatform extends VideoPlayerPlatform
    implements MediaCacheVideoPlayerPlatform {
  final List<MediaCachePlayerClaim> claims = <MediaCachePlayerClaim>[];
  final List<String> calls = <String>[];
  final Map<int, StreamController<VideoEvent>> _events =
      <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {
    calls.add('setMixWithOthers');
    // Lets another controller's initialize() run in between, as the platform
    // channel round trip does on a device.
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    claims.add(MediaCachePlayerTickets.claim(options.dataSource));
    final int id = claims.length;
    final controller = StreamController<VideoEvent>();
    _events[id] = controller;
    scheduleMicrotask(
      () => controller.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 1),
          size: const Size(16, 9),
        ),
      ),
    );
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    await _events.remove(playerId)?.close();
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> seekTo(int playerId, Duration position) async {}
}

/// Any implementation other than ours, as the official one would be.
class _OtherPlatform extends VideoPlayerPlatform {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _ClaimingPlatform platform;

  setUp(() {
    platform = _ClaimingPlatform();
    VideoPlayerPlatform.instance = platform;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('streaming', () {
    test('creates the player with the cache configuration', () async {
      final controller = CachedVideoPlayerController.streaming(
        _FakeCache(),
        _url,
        downloadMode: VideoDownloadMode.full,
        cacheStrategy: CacheStrategy.networkOnly,
        videoEvictionMode: VideoShape.chunk,
        formatHint: VideoFormat.hls,
        getOptions: const StreamingSessionOptions(
          cacheKey: 'clip',
          prefetchBytes: 1024,
        ),
      );
      await controller.initialize();

      final MediaCachePlayerClaim claim = platform.claims.single;
      expect(claim.dataSource.uri, _url.toString());
      expect(claim.dataSource.formatHint, VideoFormat.hls);
      expect(claim.dataSource.httpHeaders, isEmpty);
      final MediaCacheStreamConfig stream = claim.stream!;
      expect(stream.cachePtr, 0x5eed);
      expect(stream.downloadMode, VideoDownloadMode.full.value);
      expect(stream.cacheStrategy, 'network-only');
      expect(stream.videoEvictionMode, 'chunk');
      final Map<String, dynamic> json =
          jsonDecode(stream.streamOptionsJson!) as Map<String, dynamic>;
      expect(json['cacheKey'], 'clip');
      expect(json['prefetchBytes'], 1024);
      expect(json['videoEvictionMode'], 'chunk');
      expect(json['format'], 'hls');
      await controller.dispose();
    });

    test('defaults to progressive with no options to send', () async {
      final controller = CachedVideoPlayerController.streaming(
        _FakeCache(),
        _url,
      );
      await controller.initialize();

      final MediaCacheStreamConfig stream = platform.claims.single.stream!;
      expect(stream.downloadMode, VideoDownloadMode.progressive.value);
      expect(stream.cacheStrategy, isNull);
      expect(stream.streamOptionsJson, isNull);
      expect(stream.videoEvictionMode, isNull);
      await controller.dispose();
    });

    test('a later plain controller plays uncached', () async {
      final cached = CachedVideoPlayerController.streaming(_FakeCache(), _url);
      await cached.initialize();
      final plain = VideoPlayerController.networkUrl(
        _url,
        httpHeaders: const <String, String>{'x-user': 'kept'},
      );
      await plain.initialize();

      expect(platform.claims.first.stream, isNotNull);
      expect(platform.claims.last.stream, isNull);
      expect(platform.claims.last.dataSource.httpHeaders, <String, String>{
        'x-user': 'kept',
      });
      await cached.dispose();
      await plain.dispose();
    });

    test('controllers initialized together keep their own configuration',
        () async {
      final a = CachedVideoPlayerController.streaming(
        _FakeCache(pointer: 0xa),
        _url,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      final b = CachedVideoPlayerController.streaming(
        _FakeCache(pointer: 0xb),
        _url,
        downloadMode: VideoDownloadMode.full,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await Future.wait(<Future<void>>[a.initialize(), b.initialize()]);

      expect(platform.calls, <String>['setMixWithOthers', 'setMixWithOthers']);
      final Map<int, int> modeByCache = <int, int>{
        for (final MediaCachePlayerClaim claim in platform.claims)
          claim.stream!.cachePtr: claim.stream!.downloadMode,
      };
      expect(modeByCache, <int, int>{
        0xa: VideoDownloadMode.progressive.value,
        0xb: VideoDownloadMode.full.value,
      });
      await a.dispose();
      await b.dispose();
    });
  });

  group('download', () {
    test('downloads, then plays the local file', () async {
      final cache = _FakeCache(src: '/data/cache/my clip.mp4');
      const getOptions = GetOptions(cacheKey: 'clip');
      final controller = CachedVideoPlayerController.download(
        cache,
        _url,
        getOptions: getOptions,
      );
      await controller.initialize();

      expect(cache.gets.single.$1, _url.toString());
      expect(cache.gets.single.$2, same(getOptions));
      final MediaCachePlayerClaim claim = platform.claims.single;
      expect(claim.dataSource.sourceType, DataSourceType.file);
      expect(claim.dataSource.uri, 'file:///data/cache/my%20clip.mp4');
      expect(claim.stream, isNull);
      await controller.dispose();
    });

    test('passes an already-schemed src through', () async {
      final controller = CachedVideoPlayerController.download(
        _FakeCache(src: 'content://media/clip'),
        _url,
      );
      await controller.initialize();

      expect(platform.claims.single.dataSource.uri, 'content://media/clip');
      await controller.dispose();
    });

    test('a failed download errors the controller', () async {
      final controller = CachedVideoPlayerController.download(
        _FakeCache(getError: StateError('offline')),
        _url,
      );

      await expectLater(controller.initialize(), throwsStateError);
      expect(controller.value.hasError, isTrue);
      expect(controller.value.errorDescription, contains('offline'));
      expect(platform.claims, isEmpty);
      await controller.dispose().timeout(const Duration(seconds: 1));
    });

    test('disposing during the download creates no player', () async {
      final cache = _FakeCache()..getGate = Completer<void>();
      final controller = CachedVideoPlayerController.download(cache, _url);
      final Future<void> initializing = controller.initialize();
      await pumpEventQueue();
      await controller.dispose();
      cache.getGate!.complete();
      await initializing;

      expect(platform.claims, isEmpty);
    });
  });

  group('player selection', () {
    test('names the missing Android package', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      VideoPlayerPlatform.instance = _OtherPlatform();
      final controller = CachedVideoPlayerController.streaming(
        _FakeCache(),
        _url,
      );

      await expectLater(
        controller.initialize(),
        throwsA(
          isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            contains('media_cache_video_player_android'),
          ),
        ),
      );
      await controller.dispose();
    });

    test('names the missing iOS package', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      VideoPlayerPlatform.instance = _OtherPlatform();
      final controller = CachedVideoPlayerController.download(
        _FakeCache(),
        _url,
      );

      await expectLater(
        controller.initialize(),
        throwsA(
          isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            contains('media_cache_video_player_avfoundation'),
          ),
        ),
      );
      await controller.dispose();
    });

    test('is unsupported off Android and iOS', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      VideoPlayerPlatform.instance = _OtherPlatform();
      final controller = CachedVideoPlayerController.streaming(
        _FakeCache(),
        _url,
      );

      await expectLater(controller.initialize(), throwsUnsupportedError);
      await controller.dispose();
    });
  });

  group('tickets', () {
    test('are released by dispose, initialized or not', () async {
      final int before = MediaCachePlayerTickets.pendingCount;
      final unused = CachedVideoPlayerController.streaming(_FakeCache(), _url);
      final used = CachedVideoPlayerController.streaming(_FakeCache(), _url);
      expect(MediaCachePlayerTickets.pendingCount, before + 2);

      await used.initialize();
      expect(MediaCachePlayerTickets.pendingCount, before + 1);
      await unused.dispose();
      await used.dispose();
      expect(MediaCachePlayerTickets.pendingCount, before);
    });

    test('a data source without a ticket is returned unchanged', () {
      final source = DataSource(
        sourceType: DataSourceType.network,
        uri: _url.toString(),
        httpHeaders: const <String, String>{'x-user': 'kept'},
      );

      final MediaCachePlayerClaim claim = MediaCachePlayerTickets.claim(source);
      expect(claim.dataSource, same(source));
      expect(claim.stream, isNull);
    });

    test('an unknown ticket is an error', () {
      final source = DataSource(
        sourceType: DataSourceType.network,
        uri: _url.toString(),
        httpHeaders: const <String, String>{
          MediaCachePlayerTickets.header: 'missing',
        },
      );

      expect(() => MediaCachePlayerTickets.claim(source), throwsStateError);
    });
  });
}
