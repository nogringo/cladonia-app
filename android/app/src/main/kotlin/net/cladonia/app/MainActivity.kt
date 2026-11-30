package net.cladonia.app

import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingScan: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cladonia/scanner")
            .setMethodCallHandler { call, result ->
                if (call.method != "scan") return@setMethodCallHandler result.notImplemented()
                if (pendingScan != null) return@setMethodCallHandler result.success(null)
                pendingScan = result
                @Suppress("UNCHECKED_CAST")
                val strings = call.arguments as? Map<String, String> ?: emptyMap()
                startActivityForResult(ScannerActivity.intent(this, strings), SCAN_REQUEST)
            }
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cladonia/background")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startConnection" -> try {
                    @Suppress("UNCHECKED_CAST")
                    ConnectionService.start(this, call.arguments as? Map<String, String> ?: emptyMap())
                    result.success(null)
                } catch (error: IllegalStateException) {
                    result.error("not_allowed", error.message, null)
                }
                "stopConnection" -> {
                    ConnectionService.stop(this)
                    result.success(null)
                }
                "batteryOptimized" -> result.success(
                    !getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)
                )
                "allowInBackground" -> {
                    allowInBackground()
                    result.success(null)
                }
                "appName" -> result.success(appName(call.arguments as String))
                else -> result.notImplemented()
            }
        }
        background = channel
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        background?.setMethodCallHandler(null)
        background = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    // Asking directly is allowed on Zapstore and F-Droid; a Play Store build
    // would have to open the settings list instead.
    @SuppressLint("BatteryLife")
    private fun allowInBackground() {
        val request = Intent(
            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
            Uri.parse("package:$packageName"),
        )
        try {
            startActivity(request)
        } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    // Distributors are visible through the UnifiedPush connector's <queries>.
    private fun appName(packageName: String): String? = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(packageName, 0)).toString()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SCAN_REQUEST) return super.onActivityResult(requestCode, resultCode, data)
        val text = if (resultCode == RESULT_OK) data?.getStringExtra(ScannerActivity.EXTRA_TEXT) else null
        pendingScan?.success(text)
        pendingScan = null
    }

    companion object {
        private const val SCAN_REQUEST = 7301

        /** The window's channel, while it is open. */
        private var background: MethodChannel? = null

        /** What the connection's engine showed, for the window's list. */
        fun forward(payload: String) {
            background?.invokeMethod("received", payload)
        }
    }
}
