import 'package:flutter/foundation.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'media_cache_source.dart';

/// Marks a `VideoPlayerPlatform` that plays cache-backed controllers.
///
/// `CachedVideoPlayerController.initialize()` checks for it, so a controller
/// never reaches a player that would ignore its cache.
abstract interface class MediaCacheVideoPlayerPlatform {}

/// The cache configuration a streaming player is created with.
///
/// The fields map one to one onto the native players' creation options.
@immutable
class MediaCacheStreamConfig {
  /// Creates a stream configuration.
  const MediaCacheStreamConfig({
    required this.cachePtr,
    required this.downloadMode,
    this.cacheStrategy,
    this.streamOptionsJson,
    this.videoEvictionMode,
  });

  /// The address of the native cache, which the media_cache plugin owns.
  final int cachePtr;

  /// `0` for progressive, `1` for full.
  final int downloadMode;

  /// A cache strategy type. `null` uses the cache's own.
  final String? cacheStrategy;

  /// The per-request option bundle, or `null` when there is nothing to send.
  final String? streamOptionsJson;

  /// `"whole"` or `"chunk"`. `null` inherits the cache default.
  final String? videoEvictionMode;
}

/// What a player creates: the data source to open and, for the streaming
/// tier, the cache to read it through.
@immutable
class MediaCachePlayerClaim {
  /// Creates a claim.
  const MediaCachePlayerClaim(this.dataSource, [this.stream]);

  /// The data source to open: the original without the ticket header, or the
  /// downloaded file.
  final DataSource dataSource;

  /// The cache to stream through, or `null` for a plain player.
  final MediaCacheStreamConfig? stream;
}

class _Ticket {
  _Ticket(this.source);

  final MediaCacheSource source;
  DataSource? downloaded;
}

/// The table that carries each cache-backed controller's configuration to the
/// player created for it.
///
/// `createWithOptions` receives only a `DataSource`, so a controller registers
/// its configuration here and puts the ticket in a reserved header. The player
/// calls [claim] with the data source it was given. Binding the configuration
/// to the player this way, rather than to "the next player created", keeps
/// controllers that initialize at the same time from swapping configurations.
abstract final class MediaCachePlayerTickets {
  /// The reserved header that carries a ticket. [claim] removes it, so it
  /// never reaches the network.
  static const String header = 'x-media-cache-player';

  static final Map<String, _Ticket> _tickets = <String, _Ticket>{};
  static int _next = 0;

  /// Registers [source] and returns its ticket.
  @internal
  static String register(MediaCacheSource source) {
    final String id = '${++_next}';
    _tickets[id] = _Ticket(source);
    return id;
  }

  /// Records the downloaded file for a download-tier [ticket].
  @internal
  static void setDownloaded(String ticket, DataSource file) {
    _tickets[ticket]?.downloaded = file;
  }

  /// Forgets [ticket]. Safe to call for a ticket that was already claimed.
  @internal
  static void release(String ticket) {
    _tickets.remove(ticket);
  }

  /// The number of registered, unclaimed tickets.
  @visibleForTesting
  static int get pendingCount => _tickets.length;

  /// Resolves the player for [dataSource].
  ///
  /// Without a ticket header, returns [dataSource] unchanged: a plain
  /// `VideoPlayerController`, played as upstream would. With one, the ticket
  /// is consumed: a download-tier ticket yields its local file; a streaming
  /// one yields the data source without the header, and the cache to stream
  /// it through.
  static MediaCachePlayerClaim claim(DataSource dataSource) {
    final String? id = dataSource.httpHeaders[header];
    if (id == null) {
      return MediaCachePlayerClaim(dataSource);
    }
    final _Ticket? ticket = _tickets.remove(id);
    if (ticket == null) {
      throw StateError(
        'No cache configuration for media-cache player ticket $id. '
        'A CachedVideoPlayerController can be initialized once, before it is '
        'disposed.',
      );
    }
    final MediaCacheSource source = ticket.source;
    if (source.isDownload) {
      final DataSource? file = ticket.downloaded;
      if (file == null) {
        throw StateError('The download for media-cache player ticket $id has '
            'not finished.');
      }
      return MediaCachePlayerClaim(file);
    }
    final DataSource stripped = DataSource(
      sourceType: dataSource.sourceType,
      uri: dataSource.uri,
      formatHint: dataSource.formatHint,
      asset: dataSource.asset,
      package: dataSource.package,
      httpHeaders: Map<String, String>.of(dataSource.httpHeaders)
        ..remove(header),
    );
    return MediaCachePlayerClaim(
      stripped,
      MediaCacheStreamConfig(
        cachePtr: source.cache.nativePointerAddress,
        downloadMode: source.downloadMode.value,
        cacheStrategy: source.cacheStrategy?.type,
        streamOptionsJson: MediaCacheSource.serializeStreamOptions(
          source.getOptions,
          MediaCacheSource.formatName(dataSource.formatHint),
          source.videoEvictionMode,
        ),
        videoEvictionMode: source.videoEvictionMode?.wireValue,
      ),
    );
  }
}
