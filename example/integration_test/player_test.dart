/// How CachedVideoPlayerController and our players fit into an app that also
/// uses video_player directly and packages built on it.
///
/// Media comes from media-cache's test server (`node test-server/index.js`).
///
/// Run with:
///   flutter test integration_test/player_test.dart
import 'dart:io';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_cache/media_cache.dart';
import 'package:media_cache_video_player/media_cache_video_player.dart';
import 'package:media_cache_video_player/platform.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

final String _server = Platform.isAndroid ? 'http://10.0.2.2:4567' : 'http://localhost:4567';
Uri get _video => Uri.parse('$_server/media/testvideo-faststart.mp4');

Future<bool> _waitFor(bool Function() done, {WidgetTester? tester}) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 30));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await tester?.pump();
  }
  return done();
}

bool _playedPast(VideoPlayerController c, int seconds) =>
    c.value.position >= Duration(seconds: seconds);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late MediaCache cache;
  late String basePath;

  setUpAll(() async {
    basePath = '${(await getTemporaryDirectory()).path}/mediacache_player_test';
    final dir = Directory(basePath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  setUp(() async {
    cache = await MediaCache.create(
      CacheConfig(basePath: basePath, maxSizeBytes: 100 * 1024 * 1024),
    );
    await cache.clear();
  });

  tearDown(() async {
    await cache.dispose();
  });

  testWidgets('our player replaces video_player\'s', (WidgetTester tester) async {
    expect(VideoPlayerPlatform.instance, isA<MediaCacheVideoPlayerPlatform>());
  });

  testWidgets('a plain VideoPlayerController plays uncached', (WidgetTester tester) async {
    final controller = VideoPlayerController.networkUrl(_video);
    await controller.initialize();
    await controller.setVolume(0);
    await controller.play();
    expect(await _waitFor(() => _playedPast(controller, 1)), isTrue);
    await controller.dispose();

    expect(await cache.has(_video.toString()), isFalse);
  });

  testWidgets('controllers initialised together keep their own options',
      (WidgetTester tester) async {
    final a = CachedVideoPlayerController.streaming(
      cache,
      _video,
      downloadMode: VideoDownloadMode.full,
      getOptions: const StreamingSessionOptions(cacheKey: 'clip-a'),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    final b = CachedVideoPlayerController.streaming(
      cache,
      _video,
      downloadMode: VideoDownloadMode.full,
      getOptions: const StreamingSessionOptions(cacheKey: 'clip-b'),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    await Future.wait(<Future<void>>[a.initialize(), b.initialize()]);
    for (final c in <VideoPlayerController>[a, b]) {
      await c.setVolume(0);
      await c.play();
    }
    expect(await _waitFor(() => _playedPast(a, 1) && _playedPast(b, 1)), isTrue);

    var both = false;
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!both && DateTime.now().isBefore(deadline)) {
      both = await cache.has('clip-a') && await cache.has('clip-b');
      if (!both) await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    expect(both, isTrue, reason: 'each controller should cache under its own key');
    await a.dispose();
    await b.dispose();
  });

  testWidgets('chewie plays a CachedVideoPlayerController', (WidgetTester tester) async {
    final controller = CachedVideoPlayerController.streaming(cache, _video);
    await controller.initialize();
    await controller.setVolume(0);
    final chewie = ChewieController(videoPlayerController: controller, autoPlay: true);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Chewie(controller: chewie))));

    expect(await _waitFor(() => _playedPast(controller, 1), tester: tester), isTrue);
    expect((await cache.bufferedRanges(_video.toString())), isNotEmpty);

    await tester.pumpWidget(const SizedBox());
    chewie.dispose();
    await controller.dispose();
  });

  // Scrolling quickly past HLS players disposes each one while ExoPlayer is
  // still loading segments, which used to crash the app (issue #1).
  testWidgets('HLS players disposed while loading leave the app running',
      (WidgetTester tester) async {
    final hls = Uri.parse('$_server/media/hls/master.m3u8');
    for (var round = 0; round < 12; round++) {
      final controllers = <CachedVideoPlayerController>[
        for (var i = 0; i < 3; i++)
          CachedVideoPlayerController.streaming(
            cache,
            hls,
            getOptions: StreamingSessionOptions(cacheKey: 'scroll-$round-$i'),
          ),
      ];
      if (round.isEven) {
        // Gone before it has even initialised.
        for (final c in controllers) {
          c.initialize().ignore();
        }
      } else {
        await Future.wait(controllers.map((c) => c.initialize()));
        for (final c in controllers) {
          await c.setVolume(0);
          await c.play();
        }
      }
      await Future<void>.delayed(Duration(milliseconds: 25 * round));
      for (final c in controllers) {
        await c.dispose();
      }
    }

    final controller = CachedVideoPlayerController.streaming(cache, hls);
    await controller.initialize();
    await controller.setVolume(0);
    await controller.play();
    expect(await _waitFor(() => _playedPast(controller, 1)), isTrue);
    await controller.dispose();
  });

  testWidgets('a failed download errors the controller', (WidgetTester tester) async {
    final controller = CachedVideoPlayerController.download(
      cache,
      Uri.parse('$_server/does-not-exist.mp4'),
    );
    await expectLater(controller.initialize(), throwsA(anything));
    expect(controller.value.hasError, isTrue);
    await controller.dispose();
  });
}
