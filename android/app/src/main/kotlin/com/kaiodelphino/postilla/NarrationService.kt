package com.kaiodelphino.postilla

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.annotation.OptIn
import androidx.core.content.ContextCompat
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.CommandButton
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService

@OptIn(UnstableApi::class)
class NarrationService : MediaSessionService() {
    private var mediaSession: MediaSession? = null
    private var boundPlayer: Player? = null

    override fun onCreate() {
        super.onCreate()
        val provider = DefaultMediaNotificationProvider.Builder(this)
            .setChannelName(R.string.narration_channel_name)
            .build()
        provider.setSmallIcon(R.drawable.ic_launcher_monochrome)
        setMediaNotificationProvider(provider)
        ensureSession()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureSession()
        if (mediaSession == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        return super.onStartCommand(intent, flags, startId)
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? {
        ensureSession()
        return mediaSession
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = mediaSession?.player
        if (player == null || !player.playWhenReady || player.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        releaseSession()
        super.onDestroy()
    }

    private fun ensureSession() {
        val player = activePlayer ?: return
        if (mediaSession != null && boundPlayer === player) return
        releaseSession()
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val activityPending = launchIntent?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val builder = MediaSession.Builder(this, player)
            .setMediaButtonPreferences(listOf(
                CommandButton.Builder(CommandButton.ICON_SKIP_BACK_10)
                    .setPlayerCommand(Player.COMMAND_SEEK_BACK)
                    .setDisplayName(getString(androidx.media3.session.R.string.media3_controls_seek_back_description))
                    .build(),
                CommandButton.Builder(CommandButton.ICON_SKIP_FORWARD_10)
                    .setPlayerCommand(Player.COMMAND_SEEK_FORWARD)
                    .setDisplayName(getString(androidx.media3.session.R.string.media3_controls_seek_forward_description))
                    .build(),
            ))
            .setCallback(object : MediaSession.Callback {
                override fun onConnect(
                    session: MediaSession,
                    controller: MediaSession.ControllerInfo,
                ): MediaSession.ConnectionResult {
                    val accepted = MediaSession.ConnectionResult.AcceptedResultBuilder(session, controller).build()
                    return MediaSession.ConnectionResult.accept(
                        accepted.availableSessionCommands,
                        accepted.availablePlayerCommands.buildUpon()
                            .removeAll(Player.COMMAND_SEEK_TO_PREVIOUS, Player.COMMAND_SEEK_TO_NEXT)
                            .build(),
                    )
                }
            })
        if (activityPending != null) builder.setSessionActivity(activityPending)
        val session = builder.build()
        mediaSession = session
        boundPlayer = player
        addSession(session)
    }

    private fun releaseSession() {
        mediaSession?.let {
            removeSession(it)
            it.release()
        }
        mediaSession = null
        boundPlayer = null
    }

    companion object {
        @Volatile
        private var activePlayer: Player? = null

        fun start(context: Context, player: Player) {
            activePlayer = player
            ContextCompat.startForegroundService(context, Intent(context, NarrationService::class.java))
        }

        fun stop(context: Context) {
            activePlayer = null
            context.stopService(Intent(context, NarrationService::class.java))
        }
    }
}
