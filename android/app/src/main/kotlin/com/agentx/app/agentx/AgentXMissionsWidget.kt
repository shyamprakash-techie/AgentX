package com.agentx.app.agentx

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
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
 * Shared theme palette for AgentX Android home screen widgets.
 */
data class AgentXWidgetPalette(
    val bgRes: Int,
    val dotRes: Int,
    val accent: Int,
    val textPrimary: Int,
    val textSecondary: Int,
    val textMuted: Int,
    val track: Int,
)

fun agentXWidgetPaletteFor(themeId: String): AgentXWidgetPalette {
    return when (themeId.trim().lowercase()) {
        "light" -> AgentXWidgetPalette(
            bgRes = R.drawable.widget_bg_light,
            dotRes = R.drawable.widget_dot_emerald,
            accent = Color.parseColor("#2F7A5A"),
            textPrimary = Color.parseColor("#141A17"),
            textSecondary = Color.parseColor("#525E58"),
            textMuted = Color.parseColor("#7B8781"),
            track = Color.parseColor("#E1E7E4"),
        )
        "royal_dark" -> AgentXWidgetPalette(
            bgRes = R.drawable.widget_bg_royal_dark,
            dotRes = R.drawable.widget_dot_royal,
            accent = Color.parseColor("#658CE0"),
            textPrimary = Color.parseColor("#EDF0F7"),
            textSecondary = Color.parseColor("#9AA5BA"),
            textMuted = Color.parseColor("#63708A"),
            track = Color.parseColor("#1B2436"),
        )
        "royal_light" -> AgentXWidgetPalette(
            bgRes = R.drawable.widget_bg_royal_light,
            dotRes = R.drawable.widget_dot_royal,
            accent = Color.parseColor("#2E52A3"),
            textPrimary = Color.parseColor("#131A29"),
            textSecondary = Color.parseColor("#4B576E"),
            textMuted = Color.parseColor("#738099"),
            track = Color.parseColor("#DEE5F1"),
        )
        else -> AgentXWidgetPalette(
            bgRes = R.drawable.widget_bg_dark,
            dotRes = R.drawable.widget_dot_emerald,
            accent = Color.parseColor("#4F9D7A"),
            textPrimary = Color.parseColor("#EDEDEB"),
            textSecondary = Color.parseColor("#9BA5A0"),
            textMuted = Color.parseColor("#636D68"),
            track = Color.parseColor("#1A201D"),
        )
    }
}

/**
 * Widget 1 (Interactive): Minimal overview of up to 3 user-selected AgentX missions.
 * - Tap "Edit" to pick exact missions (or Auto: latest 3).
 * - Tap any mission row to set it active across both widgets.
 * - Quick actions along the bottom: cycle Theme, run instant Backup, or open + Goal.
 */
class AgentXMissionsWidget : AppWidgetProvider() {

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
        when (intent.action) {
            ACTION_SELECT_MISSION -> {
                val missionId = intent.getStringExtra(EXTRA_MISSION_ID) ?: return
                selectMissionInState(context, missionId)
                updateAll(context)
                AgentXTasksWidget.updateAll(context)
            }
            ACTION_CYCLE_THEME -> {
                cycleThemeInState(context)
                updateAll(context)
                AgentXTasksWidget.updateAll(context)
            }
            ACTION_RUN_BACKUP -> {
                val saved = runPortableBackup(context)
                if (saved) {
                    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                        .edit()
                        .putLong(KEY_BACKUP_SAVED_AT, System.currentTimeMillis())
                        .apply()
                }
                updateAll(context)
            }
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        for (id in appWidgetIds) {
            prefs.remove("$KEY_MISSIONS_PREFIX$id")
        }
        prefs.apply()
    }

    companion object {
        const val PREFS = "agentx_missions_widget_prefs"
        const val KEY_MISSIONS_PREFIX = "mission_ids_"

        private const val KEY_BACKUP_SAVED_AT = "backup_saved_at"
        private const val ACTION_SELECT_MISSION = "com.agentx.app.agentx.ACTION_SELECT_MISSION"
        private const val ACTION_CYCLE_THEME = "com.agentx.app.agentx.ACTION_CYCLE_THEME"
        private const val ACTION_RUN_BACKUP = "com.agentx.app.agentx.ACTION_RUN_BACKUP"
        private const val EXTRA_MISSION_ID = "mission_id"

        private val THEME_ORDER = listOf("dark", "light", "royal_dark", "royal_light")

        private fun selectMissionInState(context: Context, missionId: String) {
            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                root.put("selectedMissionId", missionId)
                stateFile.writeText(root.toString(), Charsets.UTF_8)
            } catch (_: Exception) {}
        }

        private fun cycleThemeInState(context: Context) {
            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                val current = root.optString("themeMode", "dark").trim().lowercase()
                val idx = THEME_ORDER.indexOf(current).let { if (it < 0) 0 else it }
                val next = THEME_ORDER[(idx + 1) % THEME_ORDER.size]
                root.put("themeMode", next)
                stateFile.writeText(root.toString(), Charsets.UTF_8)
            } catch (_: Exception) {}
        }

        private fun runPortableBackup(context: Context): Boolean {
            return try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return false
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                val isoFmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
                    timeZone = TimeZone.getTimeZone("UTC")
                }
                // Build portable JSON excluding private Gemini API key
                val portable = JSONObject().apply {
                    put("format", "agentx-backup-v1")
                    put("exportedAt", isoFmt.format(Date()))
                    put("userName", root.optString("userName", "").trim())
                    put("userRole", root.optString("userRole", "General").trim())
                    put("themeMode", root.optString("themeMode", "dark"))
                    put("autoDailyBackup", root.optBoolean("autoDailyBackup", true))
                    put("hasSeededDemo", root.optBoolean("hasSeededDemo", true))
                    put("selectedMissionId", root.optString("selectedMissionId", ""))
                    put("missions", root.optJSONArray("missions") ?: JSONArray())
                    put("checklistState", root.optJSONObject("checklistState") ?: JSONObject())
                    put("quizAnswers", root.optJSONObject("quizAnswers") ?: JSONObject())
                }
                BackupReceiver.writeBackupToStorage(context, portable.toString())
                true
            } catch (_: Exception) {
                false
            }
        }

        fun updateAll(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context)
                val component = ComponentName(context, AgentXMissionsWidget::class.java)
                val ids = manager.getAppWidgetIds(component)
                for (id in ids) {
                    updateWidget(context, manager, id)
                }
            } catch (_: Exception) {
                // Safe no-op if launcher doesn't host widgets
            }
        }

        private data class MissionRow(
            val id: String,
            val title: String,
            val percent: Int,
            val isSelected: Boolean,
        )

        private fun buildMissionRow(m: JSONObject, selectedId: String, isFirstFallback: Boolean): MissionRow {
            val mId = m.optString("id", "")
            val title = m.optString("title", "Mission").trim()
            val tasks = m.optJSONArray("tasks") ?: JSONArray()
            var done = 0
            for (j in 0 until tasks.length()) {
                val st = tasks.optJSONObject(j)?.optString("status", "pending") ?: "pending"
                if (st == "verified" || st == "completed") done++
            }
            val pct = if (tasks.length() == 0) 0 else ((done * 100f) / tasks.length()).toInt().coerceIn(0, 100)
            val isSel = mId == selectedId || (selectedId.isEmpty() && isFirstFallback)
            return MissionRow(mId, title, pct, isSel)
        }

        internal fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_agentx_missions)
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val pinnedCsv = prefs.getString("$KEY_MISSIONS_PREFIX$appWidgetId", "") ?: ""
            val pinnedIds = pinnedCsv.split(",").map { it.trim() }.filter { it.isNotEmpty() }
            val savedAt = prefs.getLong(KEY_BACKUP_SAVED_AT, 0L)
            val showSavedFlash = savedAt > 0L && (System.currentTimeMillis() - savedAt) < 5000L

            var themeId = "dark"
            var missionCount = 0
            val rows = mutableListOf<MissionRow>()

            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (stateFile.exists()) {
                    val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                    themeId = root.optString("themeMode", "dark")
                    val selectedId = root.optString("selectedMissionId", "")
                    val missions = root.optJSONArray("missions") ?: JSONArray()
                    missionCount = missions.length()

                    val byId = linkedMapOf<String, JSONObject>()
                    for (i in 0 until missionCount) {
                        val m = missions.optJSONObject(i) ?: continue
                        val id = m.optString("id", "").trim()
                        if (id.isNotEmpty()) byId[id] = m
                    }

                    if (pinnedIds.isNotEmpty()) {
                        for ((idx, id) in pinnedIds.withIndex()) {
                            val m = byId[id] ?: continue
                            if (rows.size < 3) {
                                rows.add(buildMissionRow(m, selectedId, idx == 0))
                            }
                        }
                    }

                    // Fall back to latest 3 when Auto mode or if pinned missions were deleted
                    if (rows.isEmpty()) {
                        for (i in 0 until minOf(missionCount, 3)) {
                            val m = missions.optJSONObject(i) ?: continue
                            rows.add(buildMissionRow(m, selectedId, i == 0))
                        }
                    }
                }
            } catch (_: Exception) {
                // Fall back gracefully to empty state
            }

            val palette = agentXWidgetPaletteFor(themeId)
            views.setInt(R.id.widget_root, "setBackgroundResource", palette.bgRes)
            views.setImageViewResource(R.id.widget_dot_header, palette.dotRes)
            views.setTextColor(R.id.widget_brand, palette.accent)
            views.setTextColor(R.id.widget_mission_count, palette.textSecondary)
            views.setTextColor(R.id.widget_config, palette.textMuted)
            views.setTextViewText(
                R.id.widget_mission_count,
                if (missionCount == 1) "1 active" else "$missionCount active"
            )

            // Quick action strip styling
            views.setTextColor(R.id.widget_action_theme, palette.textMuted)
            views.setTextViewText(
                R.id.widget_action_backup,
                if (showSavedFlash) "Saved ✓" else "Backup"
            )
            views.setTextColor(
                R.id.widget_action_backup,
                if (showSavedFlash) palette.accent else palette.textMuted
            )
            views.setTextColor(R.id.widget_action_new_goal, palette.accent)

            if (missionCount == 0) {
                views.setViewVisibility(R.id.widget_content, View.GONE)
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                views.setTextColor(R.id.widget_empty_title, palette.textPrimary)
                views.setTextColor(R.id.widget_empty_sub, palette.textSecondary)
            } else {
                views.setViewVisibility(R.id.widget_empty, View.GONE)
                views.setViewVisibility(R.id.widget_content, View.VISIBLE)

                val rowIds = arrayOf(
                    intArrayOf(R.id.widget_m1_row, R.id.widget_m1_dot, R.id.widget_m1_title, R.id.widget_m1_pct),
                    intArrayOf(R.id.widget_m2_row, R.id.widget_m2_dot, R.id.widget_m2_title, R.id.widget_m2_pct),
                    intArrayOf(R.id.widget_m3_row, R.id.widget_m3_dot, R.id.widget_m3_title, R.id.widget_m3_pct),
                )
                for (i in rowIds.indices) {
                    val ids = rowIds[i]
                    if (i < rows.size) {
                        val row = rows[i]
                        views.setViewVisibility(ids[0], View.VISIBLE)
                        views.setImageViewResource(ids[1], palette.dotRes)
                        views.setTextViewText(ids[2], row.title)
                        views.setTextColor(ids[2], if (row.isSelected) palette.textPrimary else palette.textSecondary)
                        views.setTextViewText(ids[3], "${row.percent}%")
                        views.setTextColor(ids[3], if (row.isSelected || row.percent == 100) palette.accent else palette.textSecondary)

                        // Tap any mission row to set it active directly from the home screen
                        val selectIntent = Intent(context, AgentXMissionsWidget::class.java).apply {
                            action = ACTION_SELECT_MISSION
                            putExtra(EXTRA_MISSION_ID, row.id)
                        }
                        val selectPending = PendingIntent.getBroadcast(
                            context,
                            (appWidgetId * 31) + i + 40000,
                            selectIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                        views.setOnClickPendingIntent(ids[0], selectPending)
                    } else {
                        views.setViewVisibility(ids[0], View.GONE)
                    }
                }
            }

            // Tap "Edit" to open WidgetConfigActivity and pick specific missions
            val configIntent = Intent(context, WidgetConfigActivity::class.java).apply {
                action = "com.agentx.app.agentx.CONFIGURE_MISSIONS_$appWidgetId"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                putExtra("widget_kind", "missions")
            }
            val configPending = PendingIntent.getActivity(
                context,
                appWidgetId + 41000,
                configIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_config, configPending)

            // Quick Action: cycle Theme without opening app
            val themeIntent = Intent(context, AgentXMissionsWidget::class.java).apply {
                action = ACTION_CYCLE_THEME
            }
            val themePending = PendingIntent.getBroadcast(
                context,
                appWidgetId + 42000,
                themeIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_action_theme, themePending)

            // Quick Action: instant portable Backup without opening app
            val backupIntent = Intent(context, AgentXMissionsWidget::class.java).apply {
                action = ACTION_RUN_BACKUP
            }
            val backupPending = PendingIntent.getBroadcast(
                context,
                appWidgetId + 43000,
                backupIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_action_backup, backupPending)

            // Quick Action: "+ Goal" opens AgentX straight to the New Goal sheet
            val newGoalIntent = Intent(context, MainActivity::class.java).apply {
                action = "com.agentx.app.agentx.NEW_GOAL_$appWidgetId"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("open_action", "new_goal")
            }
            val newGoalPending = PendingIntent.getActivity(
                context,
                appWidgetId + 44000,
                newGoalIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_action_new_goal, newGoalPending)

            // Tap widget background to open AgentX
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pending = PendingIntent.getActivity(
                context,
                appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)

            try {
                manager.updateAppWidget(appWidgetId, views)
            } catch (_: Exception) {}
        }
    }
}
