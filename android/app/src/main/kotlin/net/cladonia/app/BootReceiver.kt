package net.cladonia.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/** Starts the connection again after a reboot or an update of the app. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
            intent.action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) return
        try {
            ConnectionService.resume(context)
        } catch (error: IllegalStateException) {
            Log.w("Cladonia", "cannot start the connection: ${error.message}")
        }
    }
}
