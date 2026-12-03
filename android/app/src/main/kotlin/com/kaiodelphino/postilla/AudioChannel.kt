package com.kaiodelphino.postilla

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.AudioAttributes as SystemAudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * The `audio` channel (ARQ-28, ARQ-73): narration playback with ExoPlayer. Methods on
 * `postilla/audio`: `load(path, title, subtitle)` → duration in ms, `play`, `pause`, `seek(ms)`,
 * `stop`, `position` → ms, `notificationPermission`, `requestNotificationPermission`. Events on
 * `postilla/audio/events`, every 100 ms while playing and on every change: a map of `position`
 * (ms), `playing` and `ended`.
 */
class AudioChannel(
    private val context: Context,
    messenger: BinaryMessenger,
    private val requestPermission: ((Boolean) -> Unit) -> Unit,
) {
    private var player: ExoPlayer? = null
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var focusRequest: AudioFocusRequest? = null
    private var hasFocus = false
    private val artworkBytes: ByteArray? by lazy { loadAppIconBytes() }

    private val tick = object : Runnable {
        override fun run() {
            send()
            if (player?.isPlaying == true) main.postDelayed(this, 100)
        }
    }

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                hasFocus = false
                player?.pause()
                send()
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                player?.volume = 0.25f
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                hasFocus = true
                player?.volume = 1.0f
            }
        }
    }

    init {
        MethodChannel(messenger, "postilla/audio").setMethodCallHandler { call, result ->
            when (call.method) {
                "load" -> load(
                    call.argument<String>("path") ?: "",
                    call.argument<String>("title") ?: "",
                    call.argument<String>("subtitle") ?: "",
                    result,
                )
                "play" -> {
                    play()
                    result.success(null)
                }
                "pause" -> {
                    player?.pause()
                    send()
                    result.success(null)
                }
                "seek" -> {
                    seek((call.argument<Number>("ms") ?: 0).toLong())
                    result.success(null)
                }
                "stop" -> {
                    release()
                    result.success(null)
                }
                "position" -> result.success(player?.currentPosition ?: 0L)
                "notificationPermission" -> result.success(hasNotificationPermission())
                "requestNotificationPermission" -> {
                    if (hasNotificationPermission()) {
                        result.success(true)
                    } else {
                        requestPermission { granted -> result.success(granted) }
                    }
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "postilla/audio/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { sink = events }
            override fun onCancel(arguments: Any?) { sink = null }
        })
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return true
        return ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun load(path: String, title: String, subtitle: String, result: MethodChannel.Result) {
        release()
        if (!File(path).exists()) return result.error("missing", "no file at $path", null)
        val attrs = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_SPEECH)
            .build()
        val p = ExoPlayer.Builder(context)
            .setAudioAttributes(attrs, false)
            .setHandleAudioBecomingNoisy(true)
            .setSeekBackIncrementMs(10_000L)
            .setSeekForwardIncrementMs(10_000L)
            .build()
        player = p
        p.addListener(object : Player.Listener {
            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                if (playWhenReady) {
                    if (requestFocus()) {
                        p.volume = 1.0f
                    } else {
                        p.pause()
                    }
                } else {
                    abandonFocus()
                }
                send()
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                send()
                if (isPlaying) {
                    main.removeCallbacks(tick)
                    main.post(tick)
                } else {
                    main.removeCallbacks(tick)
                }
            }

            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo,
                newPosition: Player.PositionInfo,
                reason: Int,
            ) {
                send()
            }

            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_READY) {
                    pending?.success(p.duration)
                    pending = null
                } else if (state == Player.STATE_ENDED) {
                    p.pause()
                    NarrationService.stop(context)
                    abandonFocus()
                }
                send()
            }

            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                pending?.error("playback", error.message, null)
                pending = null
            }
        })
        pending = result
        val artist = subtitle.ifEmpty { "Postilla" }
        val meta = MediaMetadata.Builder()
            .setTitle(title)
            .setArtist(artist)
            .apply { artworkBytes?.let { setArtworkData(it, MediaMetadata.PICTURE_TYPE_FRONT_COVER) } }
            .build()
        val item = MediaItem.Builder()
            .setUri(File(path).toURI().toString())
            .setMediaMetadata(meta)
            .build()
        p.setMediaItem(item)
        p.prepare()
    }

    private var pending: MethodChannel.Result? = null

    private fun play() {
        val p = player ?: return
        if (!requestFocus()) return
        p.volume = 1.0f
        if (p.playbackState == Player.STATE_IDLE) p.prepare()
        if (p.playbackState == Player.STATE_ENDED) p.seekTo(0L)
        p.play()
        NarrationService.start(context, p)
        send()
    }

    private fun seek(ms: Long) {
        val p = player ?: return
        val dur = p.duration.coerceAtLeast(0L)
        val clamped = ms.coerceIn(0L, dur)
        p.seekTo(clamped)
        send()
    }

    private fun requestFocus(): Boolean {
        if (hasFocus) return true
        val granted = if (Build.VERSION.SDK_INT >= 26) {
            val req = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    SystemAudioAttributes.Builder()
                        .setUsage(SystemAudioAttributes.USAGE_MEDIA)
                        .setContentType(SystemAudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setWillPauseWhenDucked(false)
                .setOnAudioFocusChangeListener(focusListener, main)
                .build()
                .also { focusRequest = it }
            audioManager.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                focusListener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN,
            ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
        hasFocus = granted
        return granted
    }

    private fun abandonFocus() {
        if (!hasFocus) return
        hasFocus = false
        if (Build.VERSION.SDK_INT >= 26) {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(focusListener)
        }
    }

    private fun loadAppIconBytes(): ByteArray? {
        val drawable = ContextCompat.getDrawable(context, R.mipmap.ic_launcher) ?: return null
        val size = 256
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        return ByteArrayOutputStream().use { out ->
            bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
            bmp.recycle()
            out.toByteArray()
        }
    }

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
        NarrationService.stop(context)
        abandonFocus()
        player?.release()
        player = null
    }
}
