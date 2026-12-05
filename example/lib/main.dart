import 'package:flutter/material.dart';
import 'package:media_cache/media_cache.dart';
import 'package:media_cache_video_player/media_cache_video_player.dart';
import 'package:video_player/video_player.dart';

const String _defaultUrl =
    'https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4';

void main() => runApp(const MaterialApp(home: PlayerScreen()));

enum _Mode { streaming, download, uncached }

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final TextEditingController _url = TextEditingController(text: _defaultUrl);
  MediaCache? _cache;
  VideoPlayerController? _controller;
  _Mode _mode = _Mode.streaming;
  String _status = 'Idle';

  @override
  void initState() {
    super.initState();
    MediaCache.create().then((MediaCache cache) => setState(() => _cache = cache));
  }

  Future<void> _play() async {
    final MediaCache? cache = _cache;
    if (cache == null) return;
    await _controller?.dispose();
    final Uri url = Uri.parse(_url.text.trim());
    final VideoPlayerController controller = switch (_mode) {
      _Mode.streaming => CachedVideoPlayerController.streaming(cache, url),
      _Mode.download => CachedVideoPlayerController.download(cache, url),
      _Mode.uncached => VideoPlayerController.networkUrl(url),
    };
    setState(() {
      _controller = controller;
      _status = 'Loading';
    });
    try {
      await controller.initialize();
      await controller.play();
      setState(() => _status = 'Playing (${_mode.name})');
    } catch (e) {
      setState(() => _status = 'Error: $e');
    }
  }

  Future<void> _clear() async {
    await _cache?.clear();
    setState(() => _status = 'Cache cleared');
  }

  @override
  void dispose() {
    _controller?.dispose();
    _cache?.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    return Scaffold(
      appBar: AppBar(title: const Text('media_cache_video_player')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          TextField(controller: _url, decoration: const InputDecoration(labelText: 'URL')),
          const SizedBox(height: 12),
          SegmentedButton<_Mode>(
            segments: const <ButtonSegment<_Mode>>[
              ButtonSegment<_Mode>(value: _Mode.streaming, label: Text('Streaming')),
              ButtonSegment<_Mode>(value: _Mode.download, label: Text('Download')),
              ButtonSegment<_Mode>(value: _Mode.uncached, label: Text('Uncached')),
            ],
            selected: <_Mode>{_mode},
            onSelectionChanged: (Set<_Mode> s) => setState(() => _mode = s.single),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              FilledButton(onPressed: _cache == null ? null : _play, child: const Text('Play')),
              const SizedBox(width: 12),
              OutlinedButton(onPressed: _clear, child: const Text('Clear cache')),
            ],
          ),
          const SizedBox(height: 12),
          Text(_status),
          const SizedBox(height: 12),
          if (controller != null && controller.value.isInitialized)
            AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
        ],
      ),
    );
  }
}
