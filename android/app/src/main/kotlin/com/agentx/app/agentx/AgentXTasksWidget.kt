package com.agentx.app.agentx

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StrikethroughSpan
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
 * Widget 2 (Interactive): Focused view of ONE user-selected mission and its tasks.
 * - Tap "Edit" to pick the exact mission AND optionally up to 3 specific tasks.
 * - Tap any task row to toggle completed ↔ pending directly from the home screen.
 * - Tap "Pending"/"All" to switch view mode, "Undo" to revert last completion,
 *   "Next ›" to cycle missions, or "Refresh" to reload state.
 *
 * Compatible with Android 7.0 (API 24) through Android 16 (API 36) without reflection hacks.
 */
class AgentXTasksWidget : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            try {
                updateWidget(context, appWidgetManager, appWidgetId)
            } catch (_: Exception) {}
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val widgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        )
        when (intent.action) {
            ACTION_CYCLE_MISSION -> {
                if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    cycleMission(context, widgetId)
                    updateWidget(context, AppWidgetManager.getInstance(context), widgetId)
                }
            }
            ACTION_TOGGLE_TASK -> {
                val taskId = intent.getStringExtra(EXTRA_TASK_ID) ?: return
                val missionId = intent.getStringExtra(EXTRA_MISSION_ID) ?: ""
                val result = toggleTaskInState(context, missionId, taskId)
                if (result != null) {
                    val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    if (result.markedDone) {
                        ReminderReceiver.cancelAlarm(context, taskId)
                        if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                            prefs.putString("$KEY_UNDO_MISSION$widgetId", result.missionId)
                            prefs.putString("$KEY_UNDO_TASK$widgetId", taskId)
                        }
                    } else {
                        rescheduleIfFuture(context, result)
                        if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                            prefs.remove("$KEY_UNDO_MISSION$widgetId")
                            prefs.remove("$KEY_UNDO_TASK$widgetId")
                        }
                    }
                    prefs.apply()
                    AgentXMissionsWidget.updateAll(context)
                    updateAll(context)
                }
            }
            ACTION_TOGGLE_FILTER -> {
                if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    val sp = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    val nextAll = !sp.getBoolean("$KEY_FILTER_PREFIX$widgetId", false)
                    sp.edit()
                        .putBoolean("$KEY_FILTER_PREFIX$widgetId", nextAll)
                        .remove("$KEY_TASKS_PREFIX$widgetId")
                        .apply()
                    updateWidget(context, AppWidgetManager.getInstance(context), widgetId)
                }
            }
            ACTION_UNDO_LAST -> {
                if (widgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    val sp = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    val undoMission = sp.getString("$KEY_UNDO_MISSION$widgetId", "") ?: ""
                    val undoTask = sp.getString("$KEY_UNDO_TASK$widgetId", "") ?: ""
                    if (undoTask.isNotEmpty()) {
                        val res = toggleTaskInState(context, undoMission, undoTask, forceReopen = true)
                        if (res != null) rescheduleIfFuture(context, res)
                    }
                    sp.edit()
                        .remove("$KEY_UNDO_MISSION$widgetId")
                        .remove("$KEY_UNDO_TASK$widgetId")
                        .apply()
                    AgentXMissionsWidget.updateAll(context)
                    updateAll(context)
                }
            }
            ACTION_REFRESH -> {
                AgentXMissionsWidget.updateAll(context)
                updateAll(context)
            }
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        for (id in appWidgetIds) {
            prefs.remove("$KEY_MISSION_PREFIX$id")
            prefs.remove("$KEY_TASKS_PREFIX$id")
            prefs.remove("$KEY_FILTER_PREFIX$id")
            prefs.remove("$KEY_UNDO_MISSION$id")
            prefs.remove("$KEY_UNDO_TASK$id")
        }
        prefs.apply()
    }

    companion object {
        const val PREFS = "agentx_tasks_widget_prefs"
        const val KEY_MISSION_PREFIX = "mission_id_"
        const val KEY_TASKS_PREFIX = "task_ids_"

        private const val KEY_FILTER_PREFIX = "filter_all_"
        private const val KEY_UNDO_MISSION = "undo_mission_"
        private const val KEY_UNDO_TASK = "undo_task_"

        private const val ACTION_CYCLE_MISSION = "com.agentx.app.agentx.ACTION_CYCLE_MISSION"
        private const val ACTION_TOGGLE_TASK = "com.agentx.app.agentx.ACTION_TOGGLE_TASK"
        private const val ACTION_TOGGLE_FILTER = "com.agentx.app.agentx.ACTION_TOGGLE_FILTER"
        private const val ACTION_UNDO_LAST = "com.agentx.app.agentx.ACTION_UNDO_LAST"
        private const val ACTION_REFRESH = "com.agentx.app.agentx.ACTION_REFRESH"
        private const val EXTRA_TASK_ID = "task_id"
        private const val EXTRA_MISSION_ID = "mission_id"

        private data class ToggleResult(
            val missionId: String,
            val missionTitle: String,
            val taskId: String,
            val taskTitle: String,
            val markedDone: Boolean,
            val dueAtIso: String,
            val reminderTitle: String?,
            val reminderBody: String?,
        )

        private data class TaskRow(
            val id: String,
            val title: String,
            val meta: String,
            val done: Boolean,
        )

        private fun formatTaskTitle(title: String, done: Boolean): CharSequence {
            if (!done) return title
            return SpannableString(title).apply {
                setSpan(StrikethroughSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        }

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

        private fun rescheduleIfFuture(context: Context, res: ToggleResult) {
            if (res.dueAtIso.isBlank()) return
            val triggerMs = ReminderReceiver.parseIsoToMillis(res.dueAtIso) ?: return
            if (triggerMs <= System.currentTimeMillis() + 1000L) return
            ReminderReceiver.scheduleAlarm(
                context = context,
                taskId = res.taskId,
                taskTitle = res.taskTitle,
                missionTitle = res.missionTitle,
                triggerAtMs = triggerMs,
                notifTitle = res.reminderTitle,
                notifBody = res.reminderBody,
            )
        }

        private fun toggleTaskInState(
            context: Context,
            missionId: String,
            taskId: String,
            forceReopen: Boolean = false
        ): ToggleResult? {
            return try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return null
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                val missions = root.optJSONArray("missions") ?: return null

                for (i in 0 until missions.length()) {
                    val m = missions.optJSONObject(i) ?: continue
                    val curMissionId = m.optString("id", "")
                    if (missionId.isNotEmpty() && curMissionId != missionId) continue
                    val missionTitle = m.optString("title", "AgentX")
                    val tasks = m.optJSONArray("tasks") ?: continue
                    for (j in 0 until tasks.length()) {
                        val t = tasks.optJSONObject(j) ?: continue
                        if (t.optString("id") == taskId) {
                            val currentStatus = t.optString("status", "pending")
                            val wasDone = currentStatus == "verified" || currentStatus == "completed"
                            val markDone = if (forceReopen) false else !wasDone
                            if (forceReopen && !wasDone) return null

                            val taskTitle = t.optString("title", "Task")
                            val logs = m.optJSONArray("logs") ?: JSONArray()
                            val stamp = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())

                            if (markDone) {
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
                                logs.put(
                                    0,
                                    JSONObject().apply {
                                        put("id", "log_w_${System.currentTimeMillis()}")
                                        put("stage", "VERIFY")
                                        put("timestamp", stamp)
                                        put("message", "Completed from home widget: $taskTitle")
                                    }
                                )
                            } else {
                                t.put("status", "pending")
                                t.remove("verification")
                                logs.put(
                                    0,
                                    JSONObject().apply {
                                        put("id", "log_wu_${System.currentTimeMillis()}")
                                        put("stage", "EXECUTE")
                                        put("timestamp", stamp)
                                        put("message", "Reopened from home widget: $taskTitle")
                                    }
                                )
                            }
                            m.put("logs", logs)
                            stateFile.writeText(root.toString(), Charsets.UTF_8)
                            return ToggleResult(
                                missionId = curMissionId,
                                missionTitle = missionTitle,
                                taskId = taskId,
                                taskTitle = taskTitle,
                                markedDone = markDone,
                                dueAtIso = t.optString("dueAtIso", ""),
                                reminderTitle = t.optString("reminderTitle").takeIf { it.isNotBlank() },
                                reminderBody = t.optString("reminderBody").takeIf { it.isNotBlank() },
                            )
                        }
                    }
                }
                null
            } catch (_: Exception) {
                null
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
                prefs.edit()
                    .putString("$KEY_MISSION_PREFIX$appWidgetId", next.optString("id"))
                    .remove("$KEY_TASKS_PREFIX$appWidgetId")
                    .remove("$KEY_UNDO_MISSION$appWidgetId")
                    .remove("$KEY_UNDO_TASK$appWidgetId")
                    .apply()
            } catch (_: Exception) {
                // Ignore safely
            }
        }

        internal fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_agentx_tasks)
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val pinnedId = prefs.getString("$KEY_MISSION_PREFIX$appWidgetId", null)
            val pinnedTasksCsv = prefs.getString("$KEY_TASKS_PREFIX$appWidgetId", "") ?: ""
            val pinnedTaskIds = pinnedTasksCsv.split(",").map { it.trim() }.filter { it.isNotEmpty() }
            val filterAll = prefs.getBoolean("$KEY_FILTER_PREFIX$appWidgetId", false)
            val undoTaskId = prefs.getString("$KEY_UNDO_TASK$appWidgetId", "") ?: ""

            var themeId = "dark"
            var missionCount = 0
            var activeId = ""
            var activeTitle = ""
            var percent = 0
            val displayedTasks = mutableListOf<TaskRow>()

            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (stateFile.exists()) {
                    val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                    themeId = root.optString("themeMode", "dark")
                    val defaultSelectedId = root.optString("selectedMissionId", "")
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
                            val byId = linkedMapOf<String, TaskRow>()
                            val allRows = mutableListOf<TaskRow>()
                            val pendingRows = mutableListOf<TaskRow>()

                            for (i in 0 until total) {
                                val t = tasks.optJSONObject(i) ?: continue
                                val st = t.optString("status", "pending")
                                val isDone = st == "verified" || st == "completed"
                                if (isDone) done++
                                val tId = t.optString("id", "").trim()
                                val title = t.optString("title", "").trim()
                                val day = t.optString("dayLabel", "").trim()
                                if (tId.isNotEmpty() && title.isNotEmpty()) {
                                    val row = TaskRow(tId, title, day, isDone)
                                    byId[tId] = row
                                    allRows.add(row)
                                    if (!isDone) pendingRows.add(row)
                                }
                            }
                            percent = if (total == 0) 0 else ((done * 100f) / total).toInt().coerceIn(0, 100)

                            if (pinnedTaskIds.isNotEmpty()) {
                                for (id in pinnedTaskIds) {
                                    val row = byId[id] ?: continue
                                    if (displayedTasks.size < 3) displayedTasks.add(row)
                                }
                            }
                            if (displayedTasks.isEmpty()) {
                                val source = if (filterAll) allRows else pendingRows
                                displayedTasks.addAll(source.take(3))
                            }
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
            views.setTextColor(R.id.tasks_widget_config, palette.textMuted)
            views.setTextColor(R.id.tasks_widget_switch, palette.textSecondary)
            views.setViewVisibility(
                R.id.tasks_widget_switch,
                if (missionCount > 1) View.VISIBLE else View.GONE
            )

            // Quick action strip styling
            views.setTextViewText(
                R.id.tasks_widget_action_filter,
                if (pinnedTaskIds.isNotEmpty()) "Pinned" else if (filterAll) "All" else "Pending"
            )
            views.setTextColor(
                R.id.tasks_widget_action_filter,
                if (filterAll || pinnedTaskIds.isNotEmpty()) palette.accent else palette.textMuted
            )
            views.setTextColor(R.id.tasks_widget_action_undo, palette.accent)
            views.setViewVisibility(
                R.id.tasks_widget_action_undo,
                if (undoTaskId.isNotEmpty()) View.VISIBLE else View.INVISIBLE
            )
            views.setTextColor(R.id.tasks_widget_action_refresh, palette.textMuted)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                try {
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
                } catch (_: Exception) {}
            }

            // Prepare root launch intent early so "All tasks completed" row can safely reuse it
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                action = "com.agentx.app.agentx.OPEN_TASKS_$appWidgetId"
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
                    intArrayOf(R.id.tasks_widget_t1_row, R.id.tasks_widget_t1_check, R.id.tasks_widget_t1_title, R.id.tasks_widget_t1_meta),
                    intArrayOf(R.id.tasks_widget_t2_row, R.id.tasks_widget_t2_check, R.id.tasks_widget_t2_title, R.id.tasks_widget_t2_meta),
                    intArrayOf(R.id.tasks_widget_t3_row, R.id.tasks_widget_t3_check, R.id.tasks_widget_t3_title, R.id.tasks_widget_t3_meta),
                )
                for (i in rowIds.indices) {
                    val ids = rowIds[i]
                    if (i < displayedTasks.size) {
                        val row = displayedTasks[i]
                        views.setViewVisibility(ids[0], View.VISIBLE)
                        views.setTextViewText(ids[1], if (row.done) "✓" else "○")
                        views.setTextColor(ids[1], if (row.done) palette.accent else palette.textMuted)
                        views.setTextViewText(ids[2], formatTaskTitle(row.title, row.done))
                        views.setTextColor(
                            ids[2],
                            when {
                                row.done -> palette.textMuted
                                i == 0 -> palette.textPrimary
                                else -> palette.textSecondary
                            }
                        )
                        views.setTextViewText(
                            ids[3],
                            when {
                                row.done -> "Done"
                                row.meta.isNotEmpty() -> row.meta
                                else -> "Tap ✓"
                            }
                        )
                        views.setTextColor(ids[3], if (row.done) palette.accent else palette.textMuted)

                        // Tap any task row to toggle completed ↔ pending directly from home screen
                        val toggleIntent = Intent(context, AgentXTasksWidget::class.java).apply {
                            action = ACTION_TOGGLE_TASK
                            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                            putExtra(EXTRA_MISSION_ID, activeId)
                            putExtra(EXTRA_TASK_ID, row.id)
                        }
                        val togglePending = PendingIntent.getBroadcast(
                            context,
                            (appWidgetId * 31) + i + 30000,
                            toggleIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                        views.setOnClickPendingIntent(ids[0], togglePending)
                    } else if (i == 0 && displayedTasks.isEmpty()) {
                        views.setViewVisibility(ids[0], View.VISIBLE)
                        views.setTextViewText(ids[1], "✓")
                        views.setTextColor(ids[1], palette.accent)
                        views.setTextViewText(ids[2], "All tasks completed")
                        views.setTextColor(ids[2], palette.accent)
                        views.setTextViewText(ids[3], "Done")
                        views.setTextColor(ids[3], palette.accent)
                        // Replace stale toggle click handler with open-app intent
                        views.setOnClickPendingIntent(ids[0], openPending)
                    } else {
                        views.setViewVisibility(ids[0], View.GONE)
                    }
                }
            }

            // Tap "Edit" to open WidgetConfigActivity (pick exact mission + up to 3 tasks)
            val configIntent = Intent(context, WidgetConfigActivity::class.java).apply {
                action = "com.agentx.app.agentx.CONFIGURE_TASKS_$appWidgetId"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                putExtra("widget_kind", "tasks")
            }
            val configPending = PendingIntent.getActivity(
                context,
                appWidgetId + 31000,
                configIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.tasks_widget_config, configPending)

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

            // Quick Action: toggle Pending / All filter
            val filterIntent = Intent(context, AgentXTasksWidget::class.java).apply {
                action = ACTION_TOGGLE_FILTER
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            val filterPending = PendingIntent.getBroadcast(
                context,
                appWidgetId + 32000,
                filterIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.tasks_widget_action_filter, filterPending)

            // Quick Action: Undo last completion
            val undoIntent = Intent(context, AgentXTasksWidget::class.java).apply {
                action = ACTION_UNDO_LAST
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            val undoPending = PendingIntent.getBroadcast(
                context,
                appWidgetId + 33000,
                undoIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.tasks_widget_action_undo, undoPending)

            // Quick Action: Refresh
            val refreshIntent = Intent(context, AgentXTasksWidget::class.java).apply {
                action = ACTION_REFRESH
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            val refreshPending = PendingIntent.getBroadcast(
                context,
                appWidgetId + 34000,
                refreshIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.tasks_widget_action_refresh, refreshPending)

            // Tap header/mission title to open AgentX directly on this mission
            views.setOnClickPendingIntent(R.id.tasks_widget_root, openPending)

            try {
                manager.updateAppWidget(appWidgetId, views)
            } catch (_: Exception) {}
        }
    }
}
