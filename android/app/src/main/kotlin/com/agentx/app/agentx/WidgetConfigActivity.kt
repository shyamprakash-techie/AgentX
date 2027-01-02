package com.agentx.app.agentx

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsetsController
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Native, theme-aware configuration screen for both AgentX home screen widgets.
 * Opens automatically when placing a widget and whenever the user taps "Edit" /
 * "Configure" on a placed widget.
 *
 * - AgentX Missions widget: pick up to 3 specific missions (or Auto: latest 3).
 * - AgentX Mission Tasks widget: pick 1 specific mission AND optionally up to
 *   3 specific tasks inside it (or Auto: next 3 pending tasks).
 */
class WidgetConfigActivity : Activity() {

    private data class TaskItem(
        val id: String,
        val title: String,
        val dayLabel: String,
        val done: Boolean,
    )

    private data class MissionItem(
        val id: String,
        val title: String,
        val percent: Int,
        val pendingCount: Int,
        val tasks: List<TaskItem>,
    )

    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    private var isTasksWidget = false
    private var themeId = "dark"
    private val missions = mutableListOf<MissionItem>()

    // Selection state
    private val selectedMissionIds = linkedSetOf<String>() // For Missions widget (max 3)
    private var autoMissions = true
    private var pinnedMissionId = "" // For Tasks widget
    private val selectedTaskIds = linkedSetOf<String>() // For Tasks widget (max 3)
    private var autoTasks = true

    private lateinit var contentContainer: LinearLayout
    private lateinit var palette: AgentXWidgetPalette

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()

    private fun roundedBg(fill: Int, stroke: Int = Color.TRANSPARENT, strokeDp: Int = 1, radiusDp: Int = 14): GradientDrawable {
        return GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            setColor(fill)
            cornerRadius = dp(radiusDp).toFloat()
            if (stroke != Color.TRANSPARENT) {
                setStroke(dp(strokeDp), stroke)
            }
        }
    }

    private fun loadState() {
        missions.clear()
        try {
            val stateFile = File(filesDir, "agentx_state.json")
            if (!stateFile.exists()) return
            val root = JSONObject(stateFile.readText(Charsets.UTF_8))
            themeId = root.optString("themeMode", "dark")
            val defaultSelected = root.optString("selectedMissionId", "")
            val arr = root.optJSONArray("missions") ?: JSONArray()
            for (i in 0 until arr.length()) {
                val m = arr.optJSONObject(i) ?: continue
                val mId = m.optString("id", "").trim()
                if (mId.isEmpty()) continue
                val tasksArr = m.optJSONArray("tasks") ?: JSONArray()
                val taskList = mutableListOf<TaskItem>()
                var doneCount = 0
                for (j in 0 until tasksArr.length()) {
                    val t = tasksArr.optJSONObject(j) ?: continue
                    val tId = t.optString("id", "").trim()
                    val tTitle = t.optString("title", "").trim()
                    if (tId.isEmpty() || tTitle.isEmpty()) continue
                    val st = t.optString("status", "pending")
                    val isDone = st == "verified" || st == "completed"
                    if (isDone) doneCount++
                    taskList.add(
                        TaskItem(
                            id = tId,
                            title = tTitle,
                            dayLabel = t.optString("dayLabel", "").trim(),
                            done = isDone,
                        )
                    )
                }
                val total = taskList.size
                val pct = if (total == 0) 0 else ((doneCount * 100f) / total).toInt().coerceIn(0, 100)
                missions.add(
                    MissionItem(
                        id = mId,
                        title = m.optString("title", "Mission").trim(),
                        percent = pct,
                        pendingCount = (total - doneCount).coerceAtLeast(0),
                        tasks = taskList,
                    )
                )
            }

            if (isTasksWidget) {
                val prefs = getSharedPreferences(AgentXTasksWidget.PREFS, Context.MODE_PRIVATE)
                val savedMission = prefs.getString("${AgentXTasksWidget.KEY_MISSION_PREFIX}$appWidgetId", "") ?: ""
                pinnedMissionId = when {
                    savedMission.isNotEmpty() && missions.any { it.id == savedMission } -> savedMission
                    defaultSelected.isNotEmpty() && missions.any { it.id == defaultSelected } -> defaultSelected
                    missions.isNotEmpty() -> missions.first().id
                    else -> ""
                }
                val savedTasksCsv = prefs.getString("${AgentXTasksWidget.KEY_TASKS_PREFIX}$appWidgetId", "") ?: ""
                val parsed = savedTasksCsv.split(",").map { it.trim() }.filter { it.isNotEmpty() }
                if (parsed.isNotEmpty()) {
                    autoTasks = false
                    selectedTaskIds.addAll(parsed.take(3))
                } else {
                    autoTasks = true
                }
            } else {
                val prefs = getSharedPreferences(AgentXMissionsWidget.PREFS, Context.MODE_PRIVATE)
                val savedCsv = prefs.getString("${AgentXMissionsWidget.KEY_MISSIONS_PREFIX}$appWidgetId", "") ?: ""
                val parsed = savedCsv.split(",").map { it.trim() }.filter { id ->
                    id.isNotEmpty() && missions.any { it.id == id }
                }
                if (parsed.isNotEmpty()) {
                    autoMissions = false
                    selectedMissionIds.addAll(parsed.take(3))
                } else {
                    autoMissions = true
                }
            }
        } catch (_: Exception) {
            // Gracefully stay in empty state
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        appWidgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val providerClass = try {
            AppWidgetManager.getInstance(this).getAppWidgetInfo(appWidgetId)?.provider?.className.orEmpty()
        } catch (_: Exception) {
            ""
        }
        isTasksWidget = intent?.getStringExtra("widget_kind") == "tasks" ||
            providerClass.endsWith("AgentXTasksWidget")

        loadState()
        palette = agentXWidgetPaletteFor(themeId)

        val isLight = themeId == "light" || themeId == "royal_light"
        val canvasColor = when (themeId) {
            "light" -> Color.parseColor("#F4F6F5")
            "royal_dark" -> Color.parseColor("#060911")
            "royal_light" -> Color.parseColor("#F3F5FA")
            else -> Color.parseColor("#000000")
        }
        val cardColor = when (themeId) {
            "light", "royal_light" -> Color.parseColor("#FFFFFF")
            "royal_dark" -> Color.parseColor("#0D121D")
            else -> Color.parseColor("#0C0E0D")
        }
        val borderColor = when (themeId) {
            "light" -> Color.parseColor("#CFD8D3")
            "royal_dark" -> Color.parseColor("#242F44")
            "royal_light" -> Color.parseColor("#CBD4E5")
            else -> Color.parseColor("#232A27")
        }
        val onAccent = if (themeId == "dark" || themeId == "royal_dark") Color.parseColor("#060911") else Color.WHITE

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(canvasColor)
            setPadding(dp(20), dp(24), dp(20), dp(20))
            setOnApplyWindowInsetsListener { v, insets ->
                val topInset: Int
                val bottomInset: Int
                val leftInset: Int
                val rightInset: Int
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val bars = insets.getInsets(android.view.WindowInsets.Type.systemBars())
                    topInset = bars.top
                    bottomInset = bars.bottom
                    leftInset = bars.left
                    rightInset = bars.right
                } else {
                    @Suppress("DEPRECATION")
                    topInset = insets.systemWindowInsetTop
                    @Suppress("DEPRECATION")
                    bottomInset = insets.systemWindowInsetBottom
                    @Suppress("DEPRECATION")
                    leftInset = insets.systemWindowInsetLeft
                    @Suppress("DEPRECATION")
                    rightInset = insets.systemWindowInsetRight
                }
                v.setPadding(
                    dp(20) + leftInset,
                    dp(18) + topInset,
                    dp(20) + rightInset,
                    dp(14) + bottomInset
                )
                insets
            }
        }

        // Header
        root.addView(TextView(this).apply {
            text = if (isTasksWidget) "Configure Tasks Widget" else "Configure Missions Widget"
            setTextColor(palette.textPrimary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        })
        root.addView(TextView(this).apply {
            text = if (isTasksWidget) {
                "Pick the exact mission and tasks to display on your home screen."
            } else {
                "Pick up to 3 missions to keep on your home screen."
            }
            setTextColor(palette.textSecondary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            setPadding(0, dp(6), 0, dp(16))
        })

        // Scrollable picker content
        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isVerticalScrollBarEnabled = false
        }
        contentContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, 0, 0, dp(16))
        }
        scroll.addView(contentContainer)
        root.addView(scroll)

        renderOptions(cardColor, borderColor)

        // Bottom actions
        val buttonRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(12), 0, dp(6))
        }

        val cancelBtn = TextView(this).apply {
            text = "Cancel"
            gravity = Gravity.CENTER
            setTextColor(palette.textSecondary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            background = roundedBg(cardColor, borderColor, 1, 14)
            setPadding(dp(16), dp(14), dp(16), dp(14))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginEnd = dp(10)
            }
            setOnClickListener {
                setResult(RESULT_CANCELED)
                finish()
            }
        }

        val saveBtn = TextView(this).apply {
            text = "Save Widget"
            gravity = Gravity.CENTER
            setTextColor(onAccent)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            background = roundedBg(palette.accent, Color.TRANSPARENT, 0, 14)
            setPadding(dp(16), dp(14), dp(16), dp(14))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.4f)
            setOnClickListener { saveAndFinish() }
        }

        buttonRow.addView(cancelBtn)
        buttonRow.addView(saveBtn)
        root.addView(buttonRow)

        setContentView(root)
        root.requestApplyInsets()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.insetsController?.setSystemBarsAppearance(
                    if (isLight) {
                        WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                            WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
                    } else {
                        0
                    },
                    WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                        WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
                )
            } else {
                @Suppress("DEPRECATION")
                window.statusBarColor = canvasColor
                @Suppress("DEPRECATION")
                window.navigationBarColor = canvasColor
                if (isLight && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    @Suppress("DEPRECATION")
                    window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
                }
            }
        } catch (_: Exception) {
            // Safe no-op on OEM ROMs with restricted window decor
        }
    }

    private fun sectionLabel(text: String): TextView {
        return TextView(this).apply {
            this.text = text.uppercase()
            setTextColor(palette.textMuted)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            letterSpacing = 0.08f
            setPadding(dp(4), dp(12), 0, dp(8))
        }
    }

    private fun optionRow(
        title: String,
        subtitle: String,
        selected: Boolean,
        cardColor: Int,
        borderColor: Int,
        onClick: () -> Unit
    ): View {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = roundedBg(
                fill = cardColor,
                stroke = if (selected) palette.accent else borderColor,
                strokeDp = if (selected) 2 else 1,
                radiusDp = 14
            )
            setPadding(dp(14), dp(13), dp(14), dp(13))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(8)
            }
            setOnClickListener { onClick() }
        }

        val textCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginEnd = dp(10)
            }
        }
        textCol.addView(TextView(this).apply {
            text = title
            setTextColor(if (selected) palette.textPrimary else palette.textSecondary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
            typeface = Typeface.create(Typeface.DEFAULT, if (selected) Typeface.BOLD else Typeface.NORMAL)
            maxLines = 1
        })
        if (subtitle.isNotEmpty()) {
            textCol.addView(TextView(this).apply {
                text = subtitle
                setTextColor(palette.textMuted)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setPadding(0, dp(2), 0, 0)
                maxLines = 1
            })
        }

        val badge = TextView(this).apply {
            text = if (selected) "✓" else ""
            gravity = Gravity.CENTER
            setTextColor(if (themeId == "dark" || themeId == "royal_dark") Color.parseColor("#060911") else Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            background = if (selected) {
                roundedBg(palette.accent, Color.TRANSPARENT, 0, 99)
            } else {
                roundedBg(Color.TRANSPARENT, borderColor, 1, 99)
            }
            layoutParams = LinearLayout.LayoutParams(dp(22), dp(22))
        }

        row.addView(textCol)
        row.addView(badge)
        return row
    }

    private fun renderOptions(cardColor: Int, borderColor: Int) {
        contentContainer.removeAllViews()

        if (missions.isEmpty()) {
            contentContainer.addView(TextView(this).apply {
                text = "No missions yet. Tap Save Widget to place it now — once you create goals in AgentX, tap the gear icon on the widget to choose what it shows."
                setTextColor(palette.textSecondary)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
                background = roundedBg(cardColor, borderColor, 1, 14)
                setPadding(dp(16), dp(16), dp(16), dp(16))
            })
            return
        }

        if (isTasksWidget) {
            contentContainer.addView(sectionLabel("Select mission"))
            for (m in missions) {
                val isSel = m.id == pinnedMissionId
                contentContainer.addView(
                    optionRow(
                        title = m.title,
                        subtitle = "${m.percent}% done · ${m.pendingCount} pending",
                        selected = isSel,
                        cardColor = cardColor,
                        borderColor = borderColor,
                        onClick = {
                            if (pinnedMissionId != m.id) {
                                pinnedMissionId = m.id
                                selectedTaskIds.clear()
                                autoTasks = true
                                renderOptions(cardColor, borderColor)
                            }
                        }
                    )
                )
            }

            val currentMission = missions.firstOrNull { it.id == pinnedMissionId }
            if (currentMission != null && currentMission.tasks.isNotEmpty()) {
                contentContainer.addView(sectionLabel("Tasks to display (optional · up to 3)"))
                contentContainer.addView(
                    optionRow(
                        title = "Auto: Next 3 pending tasks",
                        subtitle = "Automatically rolls in the next unfinished tasks",
                        selected = autoTasks,
                        cardColor = cardColor,
                        borderColor = borderColor,
                        onClick = {
                            autoTasks = true
                            selectedTaskIds.clear()
                            renderOptions(cardColor, borderColor)
                        }
                    )
                )
                for (t in currentMission.tasks) {
                    val isSel = !autoTasks && selectedTaskIds.contains(t.id)
                    val meta = buildString {
                        if (t.dayLabel.isNotEmpty()) append(t.dayLabel)
                        if (t.done) {
                            if (isNotEmpty()) append(" · ")
                            append("Done")
                        }
                    }
                    contentContainer.addView(
                        optionRow(
                            title = t.title,
                            subtitle = meta,
                            selected = isSel,
                            cardColor = cardColor,
                            borderColor = borderColor,
                            onClick = {
                                autoTasks = false
                                if (selectedTaskIds.contains(t.id)) {
                                    selectedTaskIds.remove(t.id)
                                    if (selectedTaskIds.isEmpty()) autoTasks = true
                                } else {
                                    if (selectedTaskIds.size >= 3) {
                                        selectedTaskIds.remove(selectedTaskIds.first())
                                    }
                                    selectedTaskIds.add(t.id)
                                }
                                renderOptions(cardColor, borderColor)
                            }
                        )
                    )
                }
            }
        } else {
            contentContainer.addView(sectionLabel("Missions to display (up to 3)"))
            contentContainer.addView(
                optionRow(
                    title = "Auto: Latest 3 missions",
                    subtitle = "Automatically shows your newest missions",
                    selected = autoMissions,
                    cardColor = cardColor,
                    borderColor = borderColor,
                    onClick = {
                        autoMissions = true
                        selectedMissionIds.clear()
                        renderOptions(cardColor, borderColor)
                    }
                )
            )
            for (m in missions) {
                val isSel = !autoMissions && selectedMissionIds.contains(m.id)
                contentContainer.addView(
                    optionRow(
                        title = m.title,
                        subtitle = "${m.percent}% done · ${m.pendingCount} pending",
                        selected = isSel,
                        cardColor = cardColor,
                        borderColor = borderColor,
                        onClick = {
                            autoMissions = false
                            if (selectedMissionIds.contains(m.id)) {
                                selectedMissionIds.remove(m.id)
                                if (selectedMissionIds.isEmpty()) autoMissions = true
                            } else {
                                if (selectedMissionIds.size >= 3) {
                                    selectedMissionIds.remove(selectedMissionIds.first())
                                }
                                selectedMissionIds.add(m.id)
                            }
                            renderOptions(cardColor, borderColor)
                        }
                    )
                )
            }
        }
    }

    private fun saveAndFinish() {
        val manager = AppWidgetManager.getInstance(this)
        try {
            if (isTasksWidget) {
                val prefs = getSharedPreferences(AgentXTasksWidget.PREFS, Context.MODE_PRIVATE).edit()
                if (pinnedMissionId.isNotEmpty()) {
                    prefs.putString("${AgentXTasksWidget.KEY_MISSION_PREFIX}$appWidgetId", pinnedMissionId)
                } else {
                    prefs.remove("${AgentXTasksWidget.KEY_MISSION_PREFIX}$appWidgetId")
                }
                if (autoTasks || selectedTaskIds.isEmpty()) {
                    prefs.remove("${AgentXTasksWidget.KEY_TASKS_PREFIX}$appWidgetId")
                } else {
                    prefs.putString(
                        "${AgentXTasksWidget.KEY_TASKS_PREFIX}$appWidgetId",
                        selectedTaskIds.joinToString(",")
                    )
                }
                prefs.apply()
                AgentXTasksWidget.updateWidget(this, manager, appWidgetId)
            } else {
                val prefs = getSharedPreferences(AgentXMissionsWidget.PREFS, Context.MODE_PRIVATE).edit()
                if (autoMissions || selectedMissionIds.isEmpty()) {
                    prefs.remove("${AgentXMissionsWidget.KEY_MISSIONS_PREFIX}$appWidgetId")
                } else {
                    prefs.putString(
                        "${AgentXMissionsWidget.KEY_MISSIONS_PREFIX}$appWidgetId",
                        selectedMissionIds.joinToString(",")
                    )
                }
                prefs.apply()
                AgentXMissionsWidget.updateWidget(this, manager, appWidgetId)
            }
        } catch (_: Exception) {
            // Ensure RESULT_OK is still delivered so launcher finishes placement cleanly
        }

        val resultValue = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        setResult(RESULT_OK, resultValue)
        finish()
    }
}
