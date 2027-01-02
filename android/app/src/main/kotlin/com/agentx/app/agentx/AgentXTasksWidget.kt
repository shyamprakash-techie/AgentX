package com.agentx.app.agentx

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Widget 2 (Interactive): Focused view of ONE specific mission's progress and
 * next 3 pending tasks. Tap any task row to mark it completed directly from the
 * home screen, or tap "Next ›" to cycle which mission is displayed.
 */
class AgentXTasksWidget : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_CYCLE_MISSION -> {
                val widgetId = intent.getIntExtra(
                    AppWidgetManager.EXTRA_APPWIDGET_ID,
                    AppWidgetManager.INVALID_APPWIDGET_ID
                )
                if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    cycleMission(context, widgetId)
                    updateWidget(context, AppWidgetManager.getInstance(context), widgetId)
                }
            }
            ACTION_COMPLETE_TASK -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: return
                val missionId = intent.getStringExtra(EXTRA_MISSION_ID) ?: ""
                if (completeTaskInState(context, missionId, taskId)) {
                    ReminderReceiver.cancelAlarm(context, taskId)
                    AgentXMissionsWidget.updateAll(context)
                    updateAll(context)
                }
            }
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        for (id in appWidgetIds) {
            prefs.remove("$KEY_MISSION_PREFIX$id")
        }
        prefs.apply()
    }

    companion object {
        private const val ACTION_CYCLE_MISSION = "com.agentx.app.agentx.ACTION_CYCLE_MISSION"
        private const val ACTION_COMPLETE_TASK = "com.agentx.app.agentx.ACTION_COMPLETE_TASK"
        private const val EXTRA_TASK_ID = "task_id"
        private const val EXTRA_MISSION_ID = "mission_id"
        private const val PREFS = "agentx_tasks_widget_prefs"
        private const val KEY_MISSION_PREFIX = "mission_id_"

        fun updateAll(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val component = ComponentName(context, AgentXTasksWidget::class.java)
                val ids = manager.getAppWidgetIds(component)
                for (id in ids) {
                    updateWidget(context, manager, id)
                }
            } catch (_: Exception) {
                // Safe no-op if launcher doesn't host widgets
            }
        }

        private fun nowIsoUtc(): String {
            val sdf = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            sdf.timeZone = TimeZone.getTimeZone("UTC")
            return sdf.format(Date())
        }

        private fun completeTaskInState(context: Context, missionId: String, taskId: String): Boolean {
            return try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return false
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                val missions = root.optJSONArray("missions") ?: return false
                var changed = false

                for (i in 0 until missions.length()) {
                    val m = missions.optJSONObject(i) ?: continue
                    if (missionId.isNotEmpty() && m.optString("id") != missionId) continue
                    val tasks = m.optJSONArray("tasks") ?: continue
                    for (j in 0 until tasks.length()) {
                        val t = tasks.optJSONObject(j) ?: continue
                        if (t.optString("id") == taskId) {
                            t.put("status", "verified")
                            t.put("attempts", t.optInt("attempts", 0) + 1)
                            t.put(
                                "verification",
                                JSONObject().apply {
                                    put("verified", true)
                                    put("summary", "Completed from AgentX home screen widget.")
                                    put(
                                        "checks",
                                        JSONArray().put(
                                            JSONObject().apply {
                                                put("name", "Home Widget Check")
                                                put("passed", true)
                                                put("detail", "Marked done directly from widget.")
                                            }
                                        )
                                    )
                                    put("checkedAt", nowIsoUtc())
                                }
                            )
                            val logs = m.optJSONArray("logs") ?: JSONArray()
                            val stamp = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())
                            logs.put(
                                0,
                                JSONObject().apply {
                                    put("id", "log_w_${System.currentTimeMillis()}")
                                    put("stage", "VERIFY")
                                    put("timestamp", stamp)
                                    put("message", "Completed from home widget: ${t.optString("title", "Task")}")
                                }
                            )
                            m.put("logs", logs)
                            changed = true
                            break
                        }
                    }
                    if (changed) break
                }

                if (changed) {
                    stateFile.writeText(root.toString(), Charsets.UTF_8)
                }
                changed
            } catch (_: Exception) {
                false
            }
        }

        private fun cycleMission(context: Context, appWidgetId: Int) {
            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                val missions = root.optJSONArray("missions") ?: JSONArray()
                if (missions.length() <= 1) return

                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                val currentId = prefs.getString("$KEY_MISSION_PREFIX$appWidgetId", "") ?: ""
                var idx = 0
                for (i in 0 until missions.length()) {
                    if (missions.optJSONObject(i)?.optString("id") == currentId) {
                        idx = i
                        break
                    }
                }
                val next = missions.optJSONObject((idx + 1) % missions.length()) ?: return
                prefs.edit().putString("$KEY_MISSION_PREFIX$appWidgetId", next.optString("id")).apply()
            } catch (_: Exception) {
                // Ignore safely
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_agentx_tasks)

            var themeId = "dark"
            var missionCount = 0
            var activeId = ""
            var activeTitle = ""
            var percent = 0
            val pendingTasks = mutableListOf<Triple<String, String, String>>() // id, title, day

            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (stateFile.exists()) {
                    val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                    themeId = root.optString("themeMode", "dark")
                    val defaultSelectedId = root.optString("selectedMissionId", "")
                    val pinnedId = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                        .getString("$KEY_MISSION_PREFIX$appWidgetId", null)
                    val targetId = if (!pinnedId.isNullOrEmpty()) pinnedId else defaultSelectedId

                    val missions = root.optJSONArray("missions") ?: JSONArray()
                    missionCount = missions.length()
                    if (missionCount > 0) {
                        var active = missions.optJSONObject(0)
                        for (i in 0 until missionCount) {
                            val candidate = missions.optJSONObject(i) ?: continue
                            if (candidate.optString("id") == targetId) {
                                active = candidate
                                break
                            }
                        }
                        if (active != null) {
                            activeId = active.optString("id", "")
                            activeTitle = active.optString("title", "Mission")
                            val tasks = active.optJSONArray("tasks") ?: JSONArray()
                            val total = tasks.length()
                            var done = 0
                            for (i in 0 until total) {
                                val t = tasks.optJSONObject(i) ?: continue
                                val st = t.optString("status", "pending")
                                if (st == "verified" || st == "completed") {
                                    done++
                                } else if (pendingTasks.size < 3) {
                                    val tId = t.optString("id", "")
                                    val title = t.optString("title", "").trim()
                                    val day = t.optString("dayLabel", "").trim()
                                    if (tId.isNotEmpty() && title.isNotEmpty()) {
                                        pendingTasks.add(Triple(tId, title, day))
                                    }
                                }
                            }
                            percent = if (total == 0) 0 else ((done * 100f) / total).toInt().coerceIn(0, 100)
                        }
                    }
                }
            } catch (_: Exception) {
                // Fall back gracefully to empty state
            }

            val palette = agentXWidgetPaletteFor(themeId)
            views.setInt(R.id.tasks_widget_root, "setBackgroundResource", palette.bgRes)
            views.setImageViewResource(R.id.tasks_widget_dot_header, palette.dotRes)
            views.setTextColor(R.id.tasks_widget_brand, palette.accent)
            views.setTextColor(R.id.tasks_widget_switch, palette.textSecondary)
            views.setViewVisibility(
                R.id.tasks_widget_switch,
                if (missionCount > 1) View.VISIBLE else View.GONE
            )

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColorStateList(
                    R.id.tasks_widget_progress,
                    "setProgressTintList",
                    ColorStateList.valueOf(palette.accent)
                )
                views.setColorStateList(
                    R.id.tasks_widget_progress,
                    "setProgressBackgroundTintList",
                    ColorStateList.valueOf(palette.track)
                )
            }

            if (missionCount == 0) {
                views.setViewVisibility(R.id.tasks_widget_content, View.GONE)
                views.setViewVisibility(R.id.tasks_widget_empty, View.VISIBLE)
                views.setTextColor(R.id.tasks_widget_empty_title, palette.textPrimary)
                views.setTextColor(R.id.tasks_widget_empty_sub, palette.textSecondary)
            } else {
                views.setViewVisibility(R.id.tasks_widget_empty, View.GONE)
                views.setViewVisibility(R.id.tasks_widget_content, View.VISIBLE)
                views.setTextViewText(R.id.tasks_widget_mission_title, activeTitle)
                views.setTextColor(R.id.tasks_widget_mission_title, palette.textPrimary)
                views.setTextViewText(R.id.tasks_widget_percent, "$percent%")
                views.setTextColor(R.id.tasks_widget_percent, palette.accent)
                views.setProgressBar(R.id.tasks_widget_progress, 100, percent, false)

                val rowIds = arrayOf(
                    intArrayOf(R.id.tasks_widget_t1_row, R.id.tasks_widget_t1_dot, R.id.tasks_widget_t1_title, R.id.tasks_widget_t1_meta),
                    intArrayOf(R.id.tasks_widget_t2_row, R.id.tasks_widget_t2_dot, R.id.tasks_widget_t2_title, R.id.tasks_widget_t2_meta),
                    intArrayOf(R.id.tasks_widget_t3_row, R.id.tasks_widget_t3_dot, R.id.tasks_widget_t3_title, R.id.tasks_widget_t3_meta),
                )
                for (i in rowIds.indices) {
                    val ids = rowIds[i]
                    if (i < pendingTasks.size) {
                        val (taskId, title, meta) = pendingTasks[i]
                        views.setViewVisibility(ids[0], View.VISIBLE)
                        views.setImageViewResource(ids[1], palette.dotRes)
                        views.setTextViewText(ids[2], title)
                        views.setTextColor(ids[2], if (i == 0) palette.textPrimary else palette.textSecondary)
                        views.setTextViewText(ids[3], meta.ifEmpty { "Tap ✓" })
                        views.setTextColor(ids[3], palette.textMuted)

                        // Tap task row to mark DONE directly without opening the app!
                        val completeIntent = Intent(context, AgentXTasksWidget::class.java).apply {
                            action = ACTION_COMPLETE_TASK
                            putExtra(EXTRA_MISSION_ID, activeId)
                            putExtra(EXTRA_TASK_ID, taskId)
                        }
                        val completePending = PendingIntent.getBroadcast(
                            context,
                            (appWidgetId * 31) + i + 30000,
                            completeIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                        views.setOnClickPendingIntent(ids[0], completePending)
                    } else if (i == 0 && pendingTasks.isEmpty()) {
                        views.setViewVisibility(ids[0], View.VISIBLE)
                        views.setImageViewResource(ids[1], palette.dotRes)
                        views.setTextViewText(ids[2], "All tasks completed")
                        views.setTextColor(ids[2], palette.accent)
                        views.setTextViewText(ids[3], "Done")
                        views.setTextColor(ids[3], palette.accent)
                    } else {
                        views.setViewVisibility(ids[0], View.GONE)
                    }
                }
            }

            // Tap "Next ›" to switch which mission this widget tracks
            val cycleIntent = Intent(context, AgentXTasksWidget::class.java).apply {
                action = ACTION_CYCLE_MISSION
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            val cyclePending = PendingIntent.getBroadcast(
                context,
                appWidgetId + 10000,
                cycleIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.tasks_widget_switch, cyclePending)

            // Tap header/mission title to open AgentX directly on this mission
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                if (activeId.isNotEmpty()) {
                    putExtra("open_action", "open_mission")
                    putExtra("open_mission_id", activeId)
                }
            }
            val openPending = PendingIntent.getActivity(
                context,
                appWidgetId + 20000,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.tasks_widget_root, openPending)

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
