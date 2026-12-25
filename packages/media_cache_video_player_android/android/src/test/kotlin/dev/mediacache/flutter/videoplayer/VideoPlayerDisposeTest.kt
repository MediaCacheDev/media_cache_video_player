package dev.mediacache.flutter.videoplayer

import androidx.media3.common.MediaItem
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.view.TextureRegistry.SurfaceProducer
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.inOrder
import org.mockito.Mockito.mock
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The dispose handler closes the asset's media-cache data sources, so it must
 * run after ExoPlayer is released: a load started after the close would fail,
 * and before media-cache 1.0.1 a load already running crashed the app (#1).
 */
// Robolectric needs Java 21 to emulate SDK 36; 35 runs on Java 17 too.
@Config(sdk = [35])
@RunWith(RobolectricTestRunner::class)
class VideoPlayerDisposeTest {

  private class TestVideoPlayer(exoPlayer: ExoPlayer) :
      VideoPlayer(
          mock(VideoPlayerCallbacks::class.java),
          MediaItem.fromUri("https://cdn.example.com/master.m3u8"),
          VideoPlayerOptions(),
          null,
          { exoPlayer }) {
    override fun createExoPlayerEventListener(
        exoPlayer: ExoPlayer,
        surfaceProducer: SurfaceProducer?
    ): ExoPlayerEventListener = mock(ExoPlayerEventListener::class.java)
  }

  @Test
  fun disposeReleasesExoPlayerBeforeTheAssetIsReleased() {
    val exoPlayer = mock(ExoPlayer::class.java)
    val asset = mock(Runnable::class.java)
    val player = TestVideoPlayer(exoPlayer)
    player.setDisposeHandler { asset.run() }

    player.dispose()

    val order = inOrder(exoPlayer, asset)
    order.verify(exoPlayer).release()
    order.verify(asset).run()
  }
}
