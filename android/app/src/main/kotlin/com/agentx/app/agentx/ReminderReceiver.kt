package com.agentx.app.agentx

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Fires when a task's deadline passes. Re-reads local state before notifying so
 * completed or deleted tasks never trigger an overdue alert.
 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val taskId = intent.getStringExtra("taskId") ?: return
        val taskTitle = intent.getStringExtra("taskTitle") ?: "Scheduled task"
        val missionTitle = intent.getStringExtra("missionTitle") ?: "AgentX"
        val customTitle = intent.getStringExtra("notifTitle")?.trim().orEmpty()
        val customBody = intent.getStringExtra("notifBody")?.trim().orEmpty()
        val isTest = intent.getBooleanExtra("isTest", false)

        if (!isTest && isTaskAlreadyCompletedOrDeleted(context, taskId)) {
            return
        }

        val finalTitle = if (customTitle.isNotEmpty()) {
            customTitle
        } else {
            "Reminder: $missionTitle"
        }
        val finalBody = if (customBody.isNotEmpty()) {
            customBody
        } else {
            "\"$taskTitle\" has reached its scheduled time. Open AgentX to continue."
        }

        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "agentx_reminders"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                "Task Reminders",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Timely alerts when a scheduled task reaches its deadline."
            }
            manager.createNotificationChannel(channel)
        }

        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPending = PendingIntent.getActivity(
            context,
            taskId.hashCode(),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_stat_agentx)
            .setColor(0xFF4F9D7A.toInt())
            .setContentTitle(finalTitle)
            .setContentText(finalBody)
            .setStyle(NotificationCompat.BigTextStyle().bigText(finalBody))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(contentPending)
            .build()

        manager.notify(taskId.hashCode(), notification)
    }

    private fun isTaskAlreadyCompletedOrDeleted(context: Context, taskId: String): Boolean {
        return try {
            val stateFile = File(context.filesDir, "agentx_state.json")
            if (!stateFile.exists()) return true
            val root = JSONObject(stateFile.readText(Charsets.UTF_8))
            val missions = root.optJSONArray("missions") ?: JSONArray()
            for (i in 0 until missions.length()) {
                val m = missions.optJSONObject(i) ?: continue
                val tasks = m.optJSONArray("tasks") ?: continue
                for (j in 0 until tasks.length()) {
                    val t = tasks.optJSONObject(j) ?: continue
                    if (t.optString("id") == taskId) {
                        return t.optString("status") == "verified"
                    }
                }
            }
            true // Task was deleted
        } catch (_: Exception) {
            false
        }
    }
}
