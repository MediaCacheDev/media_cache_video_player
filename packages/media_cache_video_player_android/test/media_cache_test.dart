// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_cache/media_cache.dart';
import 'package:media_cache_video_player/media_cache_video_player.dart';
import 'package:media_cache_video_player/platform.dart';
import 'package:media_cache_video_player_android/media_cache_video_player_android.dart';
import 'package:media_cache_video_player_android/src/messages.g.dart';
import 'package:mockito/mockito.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'android_video_player_test.mocks.dart';

final Uri _url = Uri.parse('https://cdn.test/clip.m3u8');

class _FakeCache extends Fake implements MediaCache {
  @override
  int get nativePointerAddress => 0x5eed;

  @override
  Future<CachedMedia?> get(String url, {GetOptions? options}) async =>
      CachedMedia(src: '/data/cache/clip.mp4', fromCache: true, sizeBytes: 1, cacheKey: url);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockAndroidVideoPlayerApi api;
  late List<CreationOptions> created;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    api = MockAndroidVideoPlayerApi();
    created = <CreationOptions>[];
    var nextId = 1;
    when(api.createForTextureView(any)).thenAnswer((Invocation invocation) async {
      created.add(invocation.positionalArguments.single as CreationOptions);
      final int id = nextId++;
      return TexturePlayerIds(playerId: id, textureId: id);
    });
    when(api.createForPlatformView(any)).thenAnswer((Invocation invocation) async {
      created.add(invocation.positionalArguments.single as CreationOptions);
      return nextId++;
    });
    VideoPlayerPlatform.instance = MediaCacheAndroidVideoPlayer(
      pluginApi: api,
      playerApiProvider: (_) => MockVideoPlayerInstanceApi(),
      videoEventStreamProvider: (_) => const Stream<PlatformVideoEvent>.empty(),
    );
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  // Starts initialize() without waiting for the native player to report ready,
  // which the mocked API never does.
  Future<void> startInitialize(VideoPlayerController controller) async {
    unawaited(controller.initialize().then((_) {}, onError: (_) {}));
    await pumpEventQueue();
  }

  test('is a media-cache player', () {
    expect(VideoPlayerPlatform.instance, isA<MediaCacheVideoPlayerPlatform>());
  });

  test('streams through the cache, without the ticket header', () async {
    final controller = CachedVideoPlayerController.streaming(
      _FakeCache(),
      _url,
      downloadMode: VideoDownloadMode.full,
      cacheStrategy: CacheStrategy.networkFirst,
      videoEvictionMode: VideoShape.chunk,
      formatHint: VideoFormat.hls,
      getOptions: const StreamingSessionOptions(bitrate: 'lowest'),
    );
    await startInitialize(controller);

    final CreationOptions options = created.single;
    expect(options.uri, _url.toString());
    expect(options.formatHint, PlatformVideoFormat.hls);
    expect(options.httpHeaders, isEmpty);
    expect(options.cachePtr, 0x5eed);
    expect(options.downloadMode, VideoDownloadMode.full.value);
    expect(options.cacheStrategy, 'network-first');
    expect(options.videoEvictionMode, 'chunk');
    final Map<String, dynamic> json = jsonDecode(options.streamOptionsJson!) as Map<String, dynamic>;
    expect(json['bitrate'], 'lowest');
    expect(json['format'], 'hls');
    await controller.dispose();
  });

  test('uses the view type the controller asked for', () async {
    final controller = CachedVideoPlayerController.streaming(
      _FakeCache(),
      _url,
      viewType: VideoViewType.platformView,
    );
    await startInitialize(controller);

    verify(api.createForPlatformView(any)).called(1);
    verifyNever(api.createForTextureView(any));
    expect(created.single.cachePtr, 0x5eed);
    await controller.dispose();
  });

  test('plays a download from the local file', () async {
    final controller = CachedVideoPlayerController.download(_FakeCache(), _url);
    await startInitialize(controller);

    final CreationOptions options = created.single;
    expect(options.uri, 'file:///data/cache/clip.mp4');
    expect(options.cachePtr, isNull);
    expect(options.httpHeaders, isEmpty);
    await controller.dispose();
  });

  test('a plain controller after a cached one plays uncached', () async {
    final cached = CachedVideoPlayerController.streaming(_FakeCache(), _url);
    await startInitialize(cached);
    final plain = VideoPlayerController.networkUrl(
      _url,
      httpHeaders: const <String, String>{'x-user': 'kept'},
    );
    await startInitialize(plain);

    expect(created.first.cachePtr, 0x5eed);
    expect(created.last.cachePtr, isNull);
    expect(created.last.streamOptionsJson, isNull);
    expect(created.last.httpHeaders, <String, String>{'x-user': 'kept'});
    await cached.dispose();
    await plain.dispose();
  });
}
