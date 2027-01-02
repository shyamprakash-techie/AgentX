package com.agentx.app.agentx

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-schedules pending AgentX task reminders and hourly backups after a device
 * reboot or app update.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            ReminderReceiver.rescheduleAllPending(context)
            BackupReceiver.scheduleHourly(context)
        }
    }
}
