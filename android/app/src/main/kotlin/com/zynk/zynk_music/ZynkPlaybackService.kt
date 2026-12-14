package com.zynk.zynk_music

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.IBinder
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.media.app.NotificationCompat as MediaStyleCompat
import java.net.URL

class ZynkPlaybackService : Service() {

    private val CHANNEL_ID = "zynk_playback"
    private val NOTIF_ID = 0x5A4B

    private lateinit var session: MediaSessionCompat
    private var isPlaying = false
    private var currentTitle = "Zynk Music"
    private var currentArtist = "Pronto para tocar"
    private var currentArtworkUrl: String? = null
    private var currentArtworkBitmap: Bitmap? = null

    inner class LocalBinder : android.os.Binder() {
        fun getService(): ZynkPlaybackService = this@ZynkPlaybackService
    }
    private val binder = LocalBinder()

    override fun onCreate() {
        super.onCreate()
        createChannel()

        session = MediaSessionCompat(this, "ZynkMusic").apply {
            setCallback(object : MediaSessionCompat.Callback() {
                override fun onPlay() { sendAction("play") }
                override fun onPause() { sendAction("pause") }
                override fun onSkipToNext() { sendAction("next") }
                override fun onSkipToPrevious() { sendAction("prev") }
            })
            isActive = true
        }

        startForeground(NOTIF_ID, buildNotification())
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIF_ID, buildNotification())
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder = binder

    fun updateMetadata(title: String, artist: String, artworkUrl: String?, playing: Boolean) {
        val artworkChanged = artworkUrl != currentArtworkUrl
        currentTitle = title
        currentArtist = artist
        currentArtworkUrl = artworkUrl
        if (artworkChanged) currentArtworkBitmap = null
        isPlaying = playing

        val metadataBuilder = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, artist)
        currentArtworkBitmap?.let {
            metadataBuilder.putBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART, it)
        }

        session.setMetadata(metadataBuilder.build())
        updatePlaybackState(isPlaying)

        if (artworkChanged && artworkUrl != null && artworkUrl.startsWith("http")) {
            val targetUrl = artworkUrl
            Thread {
                try {
                    val bmp = BitmapFactory.decodeStream(URL(targetUrl).openConnection().getInputStream())
                    if (bmp != null && currentArtworkUrl == targetUrl) {
                        currentArtworkBitmap = bmp
                        val withArt = MediaMetadataCompat.Builder()
                            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, currentTitle)
                            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, currentArtist)
                            .putBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART, bmp)
                            .build()
                        session.setMetadata(withArt)
                        getSystemService(NotificationManager::class.java)
                            .notify(NOTIF_ID, buildNotification())
                    }
                } catch (e: Exception) {
                    Log.e("ZYNK", "Erro ao baixar capa: ${e.message}")
                }
            }.start()
        }
    }

    fun updatePlaybackState(isPlayingNow: Boolean = isPlaying) {
        isPlaying = isPlayingNow
        val state = if (isPlaying) {
            PlaybackStateCompat.STATE_PLAYING
        } else {
            PlaybackStateCompat.STATE_PAUSED
        }
        val playbackState = PlaybackStateCompat.Builder()
            .setActions(
                PlaybackStateCompat.ACTION_PLAY or
                    PlaybackStateCompat.ACTION_PAUSE or
                    PlaybackStateCompat.ACTION_PLAY_PAUSE or
                    PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                    PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS
            )
            .setState(state, PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN, 1.0f)
            .build()
        session.setPlaybackState(playbackState)
        getSystemService(NotificationManager::class.java).notify(NOTIF_ID, buildNotification())
    }

    private fun sendAction(action: String) {
        val intent = Intent("com.zynk.zynk_music.PLAYBACK_ACTION").apply {
            setPackage(packageName)
            putExtra("action", action)
        }
        sendBroadcast(intent)
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Reprodução Zynk Music",
                NotificationManager.IMPORTANCE_LOW
            )
            ch.setShowBadge(false)
            getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
        }
    }

    private fun buildNotification(): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val playPauseAction = if (isPlaying) {
            NotificationCompat.Action.Builder(
                android.R.drawable.ic_media_pause,
                "Pausar",
                getPendingIntent("pause", 1)
            ).build()
        } else {
            NotificationCompat.Action.Builder(
                android.R.drawable.ic_media_play,
                "Tocar",
                getPendingIntent("play", 1)
            ).build()
        }

        val prevAction = NotificationCompat.Action.Builder(
            android.R.drawable.ic_media_previous,
            "Anterior",
            getPendingIntent("prev", 2)
        ).build()
        val nextAction = NotificationCompat.Action.Builder(
            android.R.drawable.ic_media_next,
            "Próxima",
            getPendingIntent("next", 3)
        ).build()

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(currentTitle)
            .setContentText(currentArtist)
            .setContentIntent(contentPendingIntent)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setOngoing(isPlaying)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .addAction(prevAction)
            .addAction(playPauseAction)
            .addAction(nextAction)
            .setStyle(
                MediaStyleCompat.MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
        currentArtworkBitmap?.let { builder.setLargeIcon(it) }
        return builder.build()
    }

    private fun getPendingIntent(action: String, reqCode: Int): PendingIntent {
        val intent = Intent("com.zynk.zynk_music.PLAYBACK_ACTION").apply {
            setPackage(packageName)
            putExtra("action", action)
        }
        return PendingIntent.getBroadcast(
            this,
            reqCode,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    override fun onDestroy() {
        try {
            session.isActive = false
            session.release()
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
