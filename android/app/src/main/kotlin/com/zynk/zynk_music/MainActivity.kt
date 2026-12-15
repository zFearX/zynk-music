package com.zynk.zynk_music

import android.app.PictureInPictureParams
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.ServiceConnection
import android.content.res.Configuration
import android.os.Build
import android.os.IBinder
import android.util.Log
import android.util.Rational
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CHANNEL = "zynk/playback"
    private var downloads: NativeYoutubeDownloads? = null
    private lateinit var receiver: BroadcastReceiver
    private var channel: MethodChannel? = null
    private var playbackService: ZynkPlaybackService? = null
    private var isBound = false
    private var isCurrentlyPlaying = false

    private val serviceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            val binder = service as ZynkPlaybackService.LocalBinder
            playbackService = binder.getService()
            isBound = true
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            playbackService = null
            isBound = false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        downloads = NativeYoutubeDownloads(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        val i = Intent(this, ZynkPlaybackService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(i)
        } else {
            startService(i)
        }
        bindService(i, serviceConnection, Context.BIND_AUTO_CREATE)

        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "startService" -> {
                        val intent = Intent(this, ZynkPlaybackService::class.java)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    }
                    "updateMetadata" -> {
                        val title = call.argument<String>("title") ?: "Zynk Music"
                        val artist = call.argument<String>("artist") ?: "Artista"
                        val artworkUrl = call.argument<String>("artworkUrl")
                        val isPlaying = call.argument<Boolean>("isPlaying") ?: true
                        isCurrentlyPlaying = isPlaying

                        playbackService?.updateMetadata(title, artist, artworkUrl, isPlaying)
                        result.success(true)
                    }
                    "updatePlaybackState" -> {
                        val isPlaying = call.argument<Boolean>("isPlaying") ?: true
                        isCurrentlyPlaying = isPlaying
                        playbackService?.updatePlaybackState(isPlaying)
                        result.success(true)
                    }
                    "enterPip" -> {
                        result.success(tryEnterPip())
                    }
                    "setKeepScreenOn" -> {
                        val keepOn = call.argument<Boolean>("keepOn") ?: false
                        runOnUiThread {
                            if (keepOn) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        receiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context?, intent: Intent?) {
                val action = intent?.getStringExtra("action") ?: return
                Log.d("ZYNK", "MainActivity recebeu broadcast: $action")
                channel?.invokeMethod("onAction", action)
            }
        }
        val filter = IntentFilter("com.zynk.zynk_music.PLAYBACK_ACTION")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }
    }

    private fun tryEnterPip(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
                .build()
            enterPictureInPictureMode(params)
        } catch (e: Exception) {
            Log.e("ZYNK", "Falha ao entrar em PiP: ${e.message}")
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (isCurrentlyPlaying && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            tryEnterPip()
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("onPipChanged", isInPictureInPictureMode)
    }

    override fun onDestroy() {
        downloads?.close()
        try { unregisterReceiver(receiver) } catch (_: Exception) {}
        if (isBound) {
            try { unbindService(serviceConnection) } catch (_: Exception) {}
            isBound = false
        }
        super.onDestroy()
    }
}
