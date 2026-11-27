package com.kaiodelphino.postilla

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The `audio` channel (ARQ-28, ARQ-73): narration playback with ExoPlayer. Methods on
 * `postilla/audio`: `load(path)` → duration in ms, `play`, `pause`, `seek(ms)`, `stop`, `position` → ms. Events on
 * `postilla/audio/events`, every 100 ms while playing and on every change: a map of `position`
 * (ms), `playing` and `ended`.
 */
class AudioChannel(private val context: Context, messenger: BinaryMessenger) {
    private var player: ExoPlayer? = null
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            send()
            if (player?.isPlaying == true) main.postDelayed(this, 100)
        }
    }

    init {
        MethodChannel(messenger, "postilla/audio").setMethodCallHandler { call, result ->
            when (call.method) {
                "load" -> load(call.argument<String>("path") ?: "", result)
                "play" -> { player?.play(); result.success(null) }
                "pause" -> { player?.pause(); send(); result.success(null) }
                "seek" -> { player?.seekTo((call.argument<Number>("ms") ?: 0).toLong()); send(); result.success(null) }
                "stop" -> { release(); result.success(null) }
                "position" -> result.success(player?.currentPosition ?: 0L)
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "postilla/audio/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { sink = events }
            override fun onCancel(arguments: Any?) { sink = null }
        })
    }

    private fun load(path: String, result: MethodChannel.Result) {
        release()
        if (!File(path).exists()) return result.error("missing", "no file at $path", null)
        val p = ExoPlayer.Builder(context).build()
        player = p
        p.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                send()
                if (isPlaying) main.post(tick)
            }
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_READY) {
                    pending?.success(p.duration)
                    pending = null
                }
                send()
            }
            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                pending?.error("playback", error.message, null)
                pending = null
            }
        })
        pending = result
        p.setMediaItem(MediaItem.fromUri(File(path).toURI().toString()))
        p.prepare()
    }

    private var pending: MethodChannel.Result? = null

    private fun send() {
        val p = player ?: return
        sink?.success(mapOf(
            "position" to p.currentPosition,
            "playing" to p.isPlaying,
            "ended" to (p.playbackState == Player.STATE_ENDED),
        ))
    }

    private fun release() {
        main.removeCallbacks(tick)
        player?.release()
        player = null
    }
}
