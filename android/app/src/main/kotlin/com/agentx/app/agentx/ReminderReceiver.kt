package com.agentx.app.agentx

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

/**
 * Fires when a task's deadline passes and provides shared notification helpers
 * used directly by MainActivity (for instant test alerts & pre-created channels)
 * and BootReceiver (to reschedule pending alarms after device restarts).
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

        postNotification(
            context = context,
            taskId = taskId,
            title = finalTitle,
            body = finalBody
        )
    }

    companion object {
        const val CHANNEL_ID = "agentx_reminders_v2"
        private const val TAG = "AgentXReminder"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return

            val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            val audioAttrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            val channel = NotificationChannel(
                CHANNEL_ID,
                "Task Reminders",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Timely alerts when a scheduled task reaches its deadline."
                enableVibration(true)
                enableLights(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(soundUri, audioAttrs)
            }
            manager.createNotificationChannel(channel)
        }

        fun postNotification(
            context: Context,
            taskId: String,
            title: String,
            body: String
        ): Boolean {
            return try {
                ensureChannel(context)
                val openIntent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    putExtra("open_action", "open_task")
                    putExtra("open_task_id", taskId)
                }
                val contentPending = PendingIntent.getActivity(
                    context,
                    taskId.hashCode(),
                    openIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )

                val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                    .setSmallIcon(R.drawable.ic_stat_agentx)
                    .setColor(0xFF4F9D7A.toInt())
                    .setContentTitle(title)
                    .setContentText(body)
                    .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                    .setCategory(NotificationCompat.CATEGORY_REMINDER)
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                    .setDefaults(NotificationCompat.DEFAULT_ALL)
                    .setAutoCancel(true)
                    .setContentIntent(contentPending)
                    .build()

                NotificationManagerCompat.from(context).notify(taskId.hashCode(), notification)
                true
            } catch (e: Exception) {
                Log.e(TAG, "Failed to post notification: ${e.message}", e)
                false
            }
        }

        fun cancelAlarm(context: Context, taskId: String) {
            if (taskId.isEmpty()) return
            try {
                val intent = Intent(context, ReminderReceiver::class.java)
                val pending = PendingIntent.getBroadcast(
                    context,
                    taskId.hashCode(),
                    intent,
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                )
                if (pending != null) {
                    val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    alarmManager.cancel(pending)
                    pending.cancel()
                }
                NotificationManagerCompat.from(context).cancel(taskId.hashCode())
            } catch (_: Exception) {
                // Safe no-op
            }
        }

        /**
         * Schedules an alarm and returns "exact", "inexact", or "past".
         */
        fun scheduleAlarm(
            context: Context,
            taskId: String,
            taskTitle: String,
            missionTitle: String,
            triggerAtMs: Long,
            notifTitle: String? = null,
            notifBody: String? = null
        ): String {
            if (taskId.isEmpty() || triggerAtMs <= System.currentTimeMillis() + 500L) {
                return "past"
            }
            ensureChannel(context)

            val alarmIntent = Intent(context, ReminderReceiver::class.java).apply {
                putExtra("taskId", taskId)
                putExtra("taskTitle", taskTitle)
                putExtra("missionTitle", missionTitle)
                if (!notifTitle.isNullOrBlank()) putExtra("notifTitle", notifTitle)
                if (!notifBody.isNullOrBlank()) putExtra("notifBody", notifBody)
            }
            val pending = PendingIntent.getBroadcast(
                context,
                taskId.hashCode(),
                alarmIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

            return try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pending)
                    "inexact"
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    val showIntent = Intent(context, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    }
                    val showPending = PendingIntent.getActivity(
                        context,
                        taskId.hashCode() + 7,
                        showIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                    alarmManager.setAlarmClock(
                        AlarmManager.AlarmClockInfo(triggerAtMs, showPending),
                        pending
                    )
                    "exact"
                } else {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pending)
                    "exact"
                }
            } catch (e: SecurityException) {
                Log.w(TAG, "Exact alarm denied, falling back to inexact: ${e.message}")
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pending)
                "inexact"
            }
        }

        fun rescheduleAllPending(context: Context) {
            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                val missions = root.optJSONArray("missions") ?: JSONArray()
                val nowMs = System.currentTimeMillis()
                for (i in 0 until missions.length()) {
                    val m = missions.optJSONObject(i) ?: continue
                    val missionTitle = m.optString("title", "AgentX")
                    val tasks = m.optJSONArray("tasks") ?: continue
                    for (j in 0 until tasks.length()) {
                        val t = tasks.optJSONObject(j) ?: continue
                        if (t.optString("status") == "verified") continue
                        val iso = t.optString("dueAtIso", "")
                        if (iso.isBlank()) continue
                        val triggerMs = parseIsoToMillis(iso) ?: continue
                        if (triggerMs <= nowMs + 1000L) continue
                        scheduleAlarm(
                            context = context,
                            taskId = t.optString("id"),
                            taskTitle = t.optString("title", "Scheduled task"),
                            missionTitle = missionTitle,
                            triggerAtMs = triggerMs,
                            notifTitle = t.optString("reminderTitle").takeIf { it.isNotBlank() },
                            notifBody = t.optString("reminderBody").takeIf { it.isNotBlank() }
                        )
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to reschedule reminders: ${e.message}", e)
            }
        }

        private fun parseIsoToMillis(iso: String): Long? {
            val cleaned = iso.trim()
            val patterns = listOf(
                "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
                "yyyy-MM-dd'T'HH:mm:ss'Z'",
                "yyyy-MM-dd'T'HH:mm:ss.SSS",
                "yyyy-MM-dd'T'HH:mm:ss"
            )
            for (p in patterns) {
                try {
                    val sdf = SimpleDateFormat(p, Locale.US)
                    if (p.endsWith("'Z'")) {
                        sdf.timeZone = TimeZone.getTimeZone("UTC")
                    }
                    val trimmed = if (cleaned.length > 23 && cleaned.contains('.')) {
                        val dot = cleaned.indexOf('.')
                        val zSuffix = if (cleaned.endsWith("Z")) "Z" else ""
                        cleaned.substring(0, minOf(dot + 4, cleaned.length)) + zSuffix
                    } else {
                        cleaned
                    }
                    val parsed = sdf.parse(trimmed)
                    if (parsed != null) return parsed.time
                } catch (_: Exception) {}
            }
            return null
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
                true
            } catch (_: Exception) {
                false
            }
        }
    }
}
