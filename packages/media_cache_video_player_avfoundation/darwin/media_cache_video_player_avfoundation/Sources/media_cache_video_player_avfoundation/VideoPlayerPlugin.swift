// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import AVFoundation
import MediaCacheKit

#if os(iOS)
  import Flutter
#elseif os(macOS)
  import FlutterMacOS
#else
  #error("Unsupported platform.")
#endif

#if canImport(media_cache_video_player_avfoundation_objc)
  import media_cache_video_player_avfoundation_objc
#endif

// Protocol for an display link factory. Used for injecting display links in tests.
protocol DisplayLinkFactory {
  func displayLink(
    with viewProvider: MCVPViewProvider,
    callback: @escaping () -> Void
  ) -> MCVPDisplayLink
}

/// Non-test implementation of the display link factory.
final class DefaultDisplayLinkFactory: DisplayLinkFactory {
  func displayLink(
    with viewProvider: MCVPViewProvider,
    callback: @escaping () -> Void
  ) -> MCVPDisplayLink {
    #if os(iOS)
      return MCVPCADisplayLink(viewProvider: viewProvider, callback: callback)
    #elseif os(macOS)
      if #available(macOS 14.0, *) {
        return MCVPCADisplayLink(viewProvider: viewProvider, callback: callback)
      }
      return MCVPCoreVideoDisplayLink(viewProvider: viewProvider, callback: callback)
    #endif
  }
}

/// Non-test implementation of MCVPAssetProvider, wrapping a Flutter plugin
/// registrar.
final class DefaultAssetProvider: NSObject, MCVPAssetProvider {
  private weak var registrar: FlutterPluginRegistrar?

  init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
    super.init()
  }

  func lookupKey(forAsset asset: String) -> String? {
    return registrar?.lookupKey(forAsset: asset)
  }

  func lookupKey(forAsset asset: String, fromPackage package: String) -> String? {
    return registrar?.lookupKey(forAsset: asset, fromPackage: package)
  }
}

public final class VideoPlayerPlugin: NSObject, FlutterPlugin, AVFoundationVideoPlayerApi {
  private let binaryMessenger: FlutterBinaryMessenger
  private let textureRegistry: FlutterTextureRegistry
  private let displayLinkFactory: DisplayLinkFactory
  private let avFactory: MCVPAVFactory
  private let viewProvider: MCVPViewProvider
  private let assetProvider: MCVPAssetProvider
  private var nextPlayerIdentifier: Int64 = 1
  var playersByIdentifier: [Int64: MCVPVideoPlayer] = [:]
  // Releases what a cached player item holds, by player, run when the player is disposed.
  private var cacheReleasesByIdentifier: [Int64: () -> Void] = [:]

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = VideoPlayerPlugin(registrar: registrar)
    // Publish the instance so that it receives detachFromEngine.
    registrar.publish(instance)

    #if os(iOS)
      let messenger = registrar.messenger()
    #else
      let messenger = registrar.messenger
    #endif
    let factory = NativeVideoViewFactory(
      messenger: messenger,
      playerByIdentifierProvider: {
        [weak instance] (playerIdentifier: Int64) -> MCVPVideoPlayer? in
        return instance?.playersByIdentifier[playerIdentifier]
      }
    )
    registrar.register(factory, withId: "plugins.flutter.dev/media_cache_video_player_ios")

    AVFoundationVideoPlayerApiSetup.setUp(binaryMessenger: messenger, api: instance)
  }

  convenience init(registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let messenger = registrar.messenger()
      let textures = registrar.textures()
    #else
      let messenger = registrar.messenger
      let textures = registrar.textures
    #endif
    self.init(
      avFactory: MCVPDefaultAVFactory(),
      displayLinkFactory: DefaultDisplayLinkFactory(),
      binaryMessenger: messenger,
      textureRegistry: textures,
      viewProvider: MCVPDefaultViewProvider(registrar: registrar),
      assetProvider: DefaultAssetProvider(registrar: registrar)
    )
  }

  init(
    avFactory: MCVPAVFactory,
    displayLinkFactory: DisplayLinkFactory,
    binaryMessenger: FlutterBinaryMessenger,
    textureRegistry: FlutterTextureRegistry,
    viewProvider: MCVPViewProvider,
    assetProvider: MCVPAssetProvider
  ) {
    self.binaryMessenger = binaryMessenger
    self.textureRegistry = textureRegistry
    self.assetProvider = assetProvider
    self.viewProvider = viewProvider
    self.displayLinkFactory = displayLinkFactory
    self.avFactory = avFactory
    super.init()
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    for player in playersByIdentifier.values {
      // Remove the channel and texture cleanup, and the event listener, to ensure that the player
      // doesn't message the engine that is no longer connected.
      player.onDisposed = nil
      player.eventListener = nil
      var error: FlutterError?
      player.disposeWithError(&error)
    }
    playersByIdentifier.removeAll()
    // onDisposed was cleared above, so it won't run these.
    for release in cacheReleasesByIdentifier.values {
      release()
    }
    cacheReleasesByIdentifier.removeAll()
    #if os(iOS)
      let messenger = registrar.messenger()
    #else
      let messenger = registrar.messenger
    #endif
    AVFoundationVideoPlayerApiSetup.setUp(binaryMessenger: messenger, api: nil)
  }

  func initialize() throws {
    #if os(iOS)
      // Allow audio playback when the Ring/Silent switch is set to silent
      upgradeAudioSessionCategory(
        session: avFactory.sharedAudioSession(),
        requestedCategory: .playback,
        options: [],
        clearOptions: []
      )
    #endif

    for player in playersByIdentifier.values {
      var error: FlutterError?
      player.disposeWithError(&error)
    }
    playersByIdentifier.removeAll()
  }

  func createPlatformViewPlayer(options params: CreationOptions) throws -> Int64 {
    let (item, cacheRelease) = try playerItem(with: params)
    let player = MCVPVideoPlayer(playerItem: item, avFactory: avFactory, viewProvider: viewProvider)
    return configurePlayer(player, cacheRelease: cacheRelease, extraDisposeHandler: nil)
  }

  func createTexturePlayer(options creationOptions: CreationOptions) throws -> TexturePlayerIds {
    let (item, cacheRelease) = try playerItem(with: creationOptions)
    let frameUpdater = MCVPFrameUpdater(registry: textureRegistry)
    let displayLink = displayLinkFactory.displayLink(with: viewProvider) {
      frameUpdater.displayLinkFired()
    }

    let player = MCVPTextureBasedVideoPlayer(
      playerItem: item,
      frameUpdater: frameUpdater,
      displayLink: displayLink,
      avFactory: avFactory,
      viewProvider: viewProvider
    )

    let textureId = textureRegistry.register(player)
    player.setTextureIdentifier(textureId)

    let playerId = configurePlayer(player, cacheRelease: cacheRelease) { [weak self] in
      self?.textureRegistry.unregisterTexture(textureId)
    }

    return TexturePlayerIds(playerId: playerId, textureId: textureId)
  }

  func setMixWithOthers(_ mixWithOthers: Bool) throws {
    #if os(iOS)
      let session = avFactory.sharedAudioSession()
      if mixWithOthers {
        upgradeAudioSessionCategory(
          session: session,
          requestedCategory: session.category,
          options: .mixWithOthers,
          clearOptions: []
        )
      } else {
        upgradeAudioSessionCategory(
          session: session,
          requestedCategory: session.category,
          options: [],
          clearOptions: .mixWithOthers
        )
      }
    #endif
    // AVAudioSession doesn't exist on macOS, and audio always mixes, so just no-op.
  }

  func fileURLForAsset(name asset: String, package: String?) throws -> String? {
    let resource =
      if let package = package {
        assetProvider.lookupKey(forAsset: asset, fromPackage: package)
      } else {
        assetProvider.lookupKey(forAsset: asset)
      }

    var path = Bundle.main.path(forResource: resource, ofType: nil)
    #if os(macOS)
      // See https://github.com/flutter/flutter/issues/135302
      // TODO(stuartmorgan): Remove this if the asset APIs are adjusted to work better for macOS.
      if path == nil, let resource = resource {
        path = URL(string: resource, relativeTo: Bundle.main.bundleURL)?.path
      }
    #endif

    guard let validPath = path else {
      return nil
    }
    return URL(fileURLWithPath: validPath).absoluteString
  }

  // MARK: - Private

  private func configurePlayer(
    _ player: MCVPVideoPlayer,
    cacheRelease: (() -> Void)?,
    extraDisposeHandler: (() -> Void)?
  ) -> Int64 {
    let playerId = nextPlayerIdentifier
    nextPlayerIdentifier += 1
    playersByIdentifier[playerId] = player
    cacheReleasesByIdentifier[playerId] = cacheRelease

    let channelSuffix = "\(playerId)"
    // Set up the player-specific API handler, and its onDispose unregistration.
    SetUpMCVPVideoPlayerInstanceApiWithSuffix(binaryMessenger, player, channelSuffix)

    player.onDisposed = { [weak self] in
      guard let strongSelf = self else { return }
      SetUpMCVPVideoPlayerInstanceApiWithSuffix(strongSelf.binaryMessenger, nil, channelSuffix)
      extraDisposeHandler?()
      strongSelf.playersByIdentifier.removeValue(forKey: playerId)
      strongSelf.cacheReleasesByIdentifier.removeValue(forKey: playerId)?()
    }

    // Set up the event channel.
    let eventBridge = MCVPEventBridge(
      messenger: binaryMessenger,
      channelName: "dev.mediacache.flutter/videoPlayer/videoEvents\(channelSuffix)"
    )
    player.eventListener = eventBridge

    return playerId
  }

  /// Returns the player item for `options`, and what releases its cache resources, if it plays
  /// through a cache.
  private func playerItem(with options: CreationOptions) throws -> (
    MCVPAVPlayerItem, (() -> Void)?
  ) {
    guard let url = URL(string: options.uri) else {
      throw PigeonError(code: "video_player", message: "Invalid URI", details: nil)
    }
    if let cachePtr = options.cachePtr, cachePtr != 0 {
      return cachedPlayerItem(url: url, cachePtr: cachePtr, options: options)
    }
    let headers = options.httpHeaders
    let itemOptions = headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers]
    let asset = avFactory.urlAsset(with: url, options: itemOptions)
    return (avFactory.playerItem(with: asset), nil)
  }

  /// A player item that streams through the cache at `cachePtr`, which the media_cache plugin
  /// owns: progressive files through the resource loader, HLS through the local proxy.
  private func cachedPlayerItem(url: URL, cachePtr: Int64, options: CreationOptions) -> (
    MCVPAVPlayerItem, (() -> Void)?
  ) {
    guard let handle = UnsafeMutableRawPointer(bitPattern: Int(cachePtr)) else {
      preconditionFailure("cachePtr is not a pointer")
    }
    let kit = MCKitCache(borrowingHandle: handle)
    // A format in the options wins over the extension, which signed manifest URLs often lack.
    // AVPlayer has no DASH support.
    let isHLS: Bool
    if let format = Self.format(fromStreamOptions: options.streamOptionsJson) {
      isHLS = format == "hls"
    } else {
      isHLS = ["m3u8", "m3u"].contains(url.pathExtension.lowercased())
    }
    let item = kit.makePlayerItem(
      forURL: url,
      cacheKey: url.absoluteString,
      isHLS: isHLS,
      strategy: options.cacheStrategy,
      downloadMode: options.downloadMode == 1 ? "full" : "progressive",
      videoEvictionMode: options.videoEvictionMode,
      optionsJSON: options.streamOptionsJson
    )
    // Each HLS item holds a reference on the shared proxy.
    let release: (() -> Void)? = isHLS ? { kit.releaseHlsProxy() } : nil
    return (MCVPDefaultAVPlayerItem(playerItem: item), release)
  }

  private static func format(fromStreamOptions json: String?) -> String? {
    guard let data = json?.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let format = object["format"] as? String, !format.isEmpty
    else {
      return nil
    }
    return format.lowercased()
  }
}

#if os(iOS)
  // This function, although slightly modified, is also in camera_avfoundation.
  // Both need to do the same thing and run on the same thread (for example main thread).
  // Do not overwrite PlayAndRecord with Playback which causes inability to record
  // audio, do not overwrite all options.
  // Only change category if it is considered an upgrade which means it can only enable
  // ability to play in silent mode or ability to record audio but never disables it,
  // that could affect other plugins which depend on this global state. Only change
  // category or options if there is change to prevent unnecessary lags and silence.
  private func upgradeAudioSessionCategory(
    session: MCVPAVAudioSession,
    requestedCategory: AVAudioSession.Category,
    options: AVAudioSession.CategoryOptions,
    clearOptions: AVAudioSession.CategoryOptions
  ) {
    let playCategories: Set<AVAudioSession.Category> = [.playback, .playAndRecord]
    let recordCategories: Set<AVAudioSession.Category> = [.record, .playAndRecord]
    let requiredCategories: Set<AVAudioSession.Category> = [requestedCategory, session.category]

    let requiresPlay = !requiredCategories.isDisjoint(with: playCategories)
    let requiresRecord = !requiredCategories.isDisjoint(with: recordCategories)

    var finalCategory = requestedCategory
    if requiresPlay && requiresRecord {
      finalCategory = .playAndRecord
    } else if requiresPlay {
      finalCategory = .playback
    } else if requiresRecord {
      finalCategory = .record
    }

    let newOptions = session.categoryOptions.subtracting(clearOptions).union(options)

    if finalCategory == session.category && newOptions == session.categoryOptions {
      return
    }

    try? session.setCategory(finalCategory, with: newOptions)
  }
#endif
