/// The contract between `CachedVideoPlayerController` and the players that
/// play it. For `video_player` implementations; apps don't need it.
///
/// A player implements [MediaCacheVideoPlayerPlatform], and its
/// `createWithOptions` passes the data source it was given to
/// [MediaCachePlayerTickets.claim], then opens the returned data source,
/// through the returned stream configuration if there is one.
library;

export 'src/player_tickets.dart'
    show
        MediaCachePlayerClaim,
        MediaCachePlayerTickets,
        MediaCacheStreamConfig,
        MediaCacheVideoPlayerPlatform;
