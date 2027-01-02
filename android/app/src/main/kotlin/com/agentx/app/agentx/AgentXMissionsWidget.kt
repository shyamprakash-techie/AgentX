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
 * Widget 1 (Interactive): Minimal overview of up to 3 active AgentX missions.
 * Tap any mission row to switch directly to it (updates both widgets and opens
 * AgentX straight to that mission's checklist).
 */
class AgentXMissionsWidget : AppWidgetProvider() {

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
        if (intent.action == ACTION_SELECT_MISSION) {
            val missionId = intent.getStringExtra(EXTRA_MISSION_ID) ?: return
            selectMissionInState(context, missionId)
            updateAll(context)
            AgentXTasksWidget.updateAll(context)
        }
    }

    companion object {
        private const val ACTION_SELECT_MISSION = "com.agentx.app.agentx.ACTION_SELECT_MISSION"
        private const val EXTRA_MISSION_ID = "mission_id"

        private fun selectMissionInState(context: Context, missionId: String) {
            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return
                val root = JSONObject(stateFile.readText(Charsets.UTF_8))
                root.put("selectedMissionId", missionId)
                stateFile.writeText(root.toString(), Charsets.UTF_8)
            } catch (_: Exception) {}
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

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_agentx_missions)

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

                    for (i in 0 until minOf(missionCount, 3)) {
                        val m = missions.optJSONObject(i) ?: continue
                        val mId = m.optString("id", "")
                        val title = m.optString("title", "Mission").trim()
                        val tasks = m.optJSONArray("tasks") ?: JSONArray()
                        var done = 0
                        for (j in 0 until tasks.length()) {
                            val st = tasks.optJSONObject(j)?.optString("status", "pending") ?: "pending"
                            if (st == "verified" || st == "completed") done++
                        }
                        val pct = if (tasks.length() == 0) 0 else ((done * 100f) / tasks.length()).toInt().coerceIn(0, 100)
                        val isSel = mId == selectedId || (selectedId.isEmpty() && i == 0)
                        rows.add(MissionRow(mId, title, pct, isSel))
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
            views.setTextViewText(
                R.id.widget_mission_count,
                if (missionCount == 1) "1 active" else "$missionCount active"
            )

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

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
