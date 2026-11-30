package net.cladonia.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Keeps the connection to the notification service while no UnifiedPush
 * distributor is installed. The connection runs in an engine of its own
 * (`connectionMain` in main.dart), which outlives the app's window.
 */
class ConnectionService : Service() {
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        running = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        showNotice()
        if (engine == null) startEngine()
        return START_STICKY
    }

    override fun onDestroy() {
        running = null
        channel?.setMethodCallHandler(null)
        channel = null
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    private fun startEngine() {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val engine = FlutterEngine(applicationContext)
        engine.localizationPlugin.sendLocalesToFlutter(resources.configuration)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "cladonia/connection").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "received" -> {
                        MainActivity.forward(call.arguments as String)
                        result.success(null)
                    }
                    "stop" -> {
                        result.success(null)
                        // Not from within a call of the engine it destroys.
                        Handler(Looper.getMainLooper()).post { stop(this@ConnectionService) }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "connectionMain")
        )
        this.engine = engine
    }

    private fun showNotice() {
        val preferences = preferences(this)
        val title = preferences.getString(TITLE, null) ?: "Cladonia"
        val text = preferences.getString(TEXT, null)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL,
                preferences.getString(CHANNEL_NAME, null) ?: "Cladonia",
                NotificationManager.IMPORTANCE_MIN,
            ).apply { setShowBadge(false) }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notice = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setContentIntent(open)
            .setOngoing(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTICE, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTICE, notice)
        }
    }

    companion object {
        private const val CHANNEL = "connection"
        private const val NOTICE = 1
        private const val ENABLED = "enabled"
        private const val CHANNEL_NAME = "channel"
        private const val TITLE = "title"
        private const val TEXT = "text"

        private var running: ConnectionService? = null

        /**
         * Starts the service, or makes the running one read the paired keys
         * and the language again. [texts] are in the user's language, kept
         * for a restart after a reboot. Throws [IllegalStateException] while
         * the app is in the background.
         */
        fun start(context: Context, texts: Map<String, String>) {
            preferences(context).edit()
                .putBoolean(ENABLED, true)
                .putString(CHANNEL_NAME, texts[CHANNEL_NAME])
                .putString(TITLE, texts[TITLE])
                .putString(TEXT, texts[TEXT])
                .apply()
            val service = running
            if (service == null) {
                ContextCompat.startForegroundService(context, Intent(context, ConnectionService::class.java))
                return
            }
            service.showNotice()
            service.channel?.invokeMethod("reload", null)
        }

        fun stop(context: Context) {
            preferences(context).edit().putBoolean(ENABLED, false).apply()
            context.stopService(Intent(context, ConnectionService::class.java))
        }

        /** After a reboot or an update, when the service was running. */
        fun resume(context: Context) {
            if (!preferences(context).getBoolean(ENABLED, false)) return
            ContextCompat.startForegroundService(context, Intent(context, ConnectionService::class.java))
        }

        private fun preferences(context: Context) =
            context.getSharedPreferences("connection_service", Context.MODE_PRIVATE)
    }
}
