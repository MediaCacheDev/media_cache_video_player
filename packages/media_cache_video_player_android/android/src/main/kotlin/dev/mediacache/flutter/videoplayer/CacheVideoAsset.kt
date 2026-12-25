// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.
package dev.mediacache.flutter.videoplayer

import android.content.Context
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import dev.mediacache.CacheStrategy
import dev.mediacache.MediaCache
import dev.mediacache.MediaCacheDataSourceFactory
import dev.mediacache.NativeBridge
import dev.mediacache.StreamingSessionOptions
import dev.mediacache.VideoDownloadMode
import dev.mediacache.VideoMemberDataSourceFactory
import dev.mediacache.VideoMemberStoreConfig
import dev.mediacache.VideoShape
import java.util.Locale

/**
 * A remote video streamed through a media-cache cache: progressive files through a streaming
 * session, HLS and DASH through a per-video member store (one cache entry per video).
 */
internal class CacheVideoAsset(
    uri: String,
    private val cachePtr: Long,
    private val downloadMode: VideoDownloadMode,
    // Strategy type; null uses the cache's.
    private val cacheStrategy: String?,
    // The item-level options for the streamed entry; null inherits the cache's.
    private val streamOptions: StreamingSessionOptions?,
    // Arrives beside the options rather than inside them, and wins over theirs. null is
    // "unset", which the core treats differently from an explicit "whole".
    private val videoEvictionMode: VideoShape?,
    // "hls" | "dash" from the format hint; wins over the URL extension, which signed
    // manifest URLs often lack.
    private val formatOverride: String?,
    // The resolved cache key: an explicit cacheKey, else the normalised URL.
    private val cacheKey: String?
) : VideoAsset(uri) {
  private var dataSourceFactory: MediaCacheDataSourceFactory? = null
  private var memberDataSourceFactory: VideoMemberDataSourceFactory? = null

  override val mediaItem: MediaItem
    get() = MediaItem.Builder().setUri(assetUrl).build()

  override val bitrate: String?
    get() = streamOptions?.bitrate

  @OptIn(UnstableApi::class)
  override fun getMediaSourceFactory(context: Context): MediaSource.Factory {
    val url = checkNotNull(assetUrl)
    val strategy =
        CacheStrategy.fromType(
            if (cacheStrategy.isNullOrEmpty()) NativeBridge.getStrategy(cachePtr) else cacheStrategy)
    val evictionMode = videoEvictionMode ?: streamOptions?.videoEvictionMode
    val chunkSize = streamOptions?.chunkSizeBytes ?: 0L

    val adaptiveFormat = formatOverride ?: detectAdaptiveFormat(url)
    if (adaptiveFormat != null) {
      // Every manifest, segment and key fetch goes through the member store.
      // DefaultMediaSourceFactory tells HLS from DASH by the URI.
      val config =
          VideoMemberStoreConfig.forPlayer(
              streamOptions?.request, strategy, adaptiveFormat, cacheKey, evictionMode, chunkSize)
      val factory = MediaCache.videoMemberDataSourceFactoryFromPtr(cachePtr, config)
      memberDataSourceFactory = factory
      return DefaultMediaSourceFactory(factory)
    }

    val sessionOptions =
        streamOptions?.copy(downloadMode = downloadMode, videoEvictionMode = evictionMode)
    val factory =
        MediaCacheDataSourceFactory(cachePtr, downloadMode, strategy, sessionOptions, cacheKey)
    dataSourceFactory = factory
    return ProgressiveMediaSource.Factory(factory)
  }

  // Called after ExoPlayer.release(), whose loader threads may still be inside
  // one of these factories; media-cache makes closing under them safe.
  override fun release() {
    dataSourceFactory?.close()
    dataSourceFactory = null
    memberDataSourceFactory?.close()
    memberDataSourceFactory = null
  }

  companion object {
    /** "hls" for `.m3u8`/`.m3u`, "dash" for `.mpd`, ignoring the query and fragment. */
    internal fun detectAdaptiveFormat(url: String): String? {
      val path = url.substringBefore('?').substringBefore('#').lowercase(Locale.ROOT)
      return when {
        path.endsWith(".m3u8") || path.endsWith(".m3u") -> "hls"
        path.endsWith(".mpd") -> "dash"
        else -> null
      }
    }
  }
}
