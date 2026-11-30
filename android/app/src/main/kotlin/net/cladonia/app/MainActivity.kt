package net.cladonia.app

import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Intent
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cladonia/background")
            .setMethodCallHandler { call, result ->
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
                    else -> result.notImplemented()
                }
            }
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

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SCAN_REQUEST) return super.onActivityResult(requestCode, resultCode, data)
        val text = if (resultCode == RESULT_OK) data?.getStringExtra(ScannerActivity.EXTRA_TEXT) else null
        pendingScan?.success(text)
        pendingScan = null
    }

    private companion object {
        const val SCAN_REQUEST = 7301
    }
}
