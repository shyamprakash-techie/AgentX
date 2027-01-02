package com.agentx.app.agentx

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.provider.CalendarContract
import android.provider.DocumentsContract
import android.provider.Settings
import android.speech.RecognizerIntent
import android.text.TextPaint
import android.util.Base64
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val channelName = "agentx/platform"
    private val pickBackupRequestCode = 4401
    private val voiceInputRequestCode = 4403
    private val micPermissionRequestCode = 4404
    private var pendingRestoreResult: MethodChannel.Result? = null
    private var pendingVoiceResult: MethodChannel.Result? = null
    private var pendingMicPermResult: MethodChannel.Result? = null
    private var mediaRecorder: MediaRecorder? = null
    private var voiceRecordingFile: File? = null
    private var pendingLaunchAction: Map<String, String>? = null

    private fun captureLaunchIntent(intent: Intent?) {
        val action = intent?.getStringExtra("open_action")?.trim().orEmpty()
        if (action.isEmpty()) return
        val payload = mutableMapOf("action" to action)
        intent?.getStringExtra("open_task_id")?.takeIf { it.isNotBlank() }?.let {
            payload["taskId"] = it
        }
        intent?.getStringExtra("open_mission_id")?.takeIf { it.isNotBlank() }?.let {
            payload["missionId"] = it
        }
        pendingLaunchAction = payload
        // Clear so rotating the screen doesn't re-trigger the deep link
        intent?.removeExtra("open_action")
        intent?.removeExtra("open_task_id")
        intent?.removeExtra("open_mission_id")
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        captureLaunchIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureLaunchIntent(intent)
        ReminderReceiver.ensureChannel(this)
        BackupReceiver.scheduleHourly(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumePendingLaunchAction" -> {
                        val action = pendingLaunchAction
                        pendingLaunchAction = null
                        result.success(action)
                    }

                    "saveState" -> {
                        try {
                            val data = call.argument<String>("data") ?: "{}"
                            val file = File(filesDir, "agentx_state.json")
                            file.writeText(data, Charsets.UTF_8)
                            AgentXMissionsWidget.updateAll(this)
                            AgentXTasksWidget.updateAll(this)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SAVE_ERROR", e.message, null)
                        }
                    }

                    "loadState" -> {
                        try {
                            val file = File(filesDir, "agentx_state.json")
                            if (file.exists()) {
                                result.success(file.readText(Charsets.UTF_8))
                            } else {
                                result.success(null)
                            }
                        } catch (e: Exception) {
                            result.error("LOAD_ERROR", e.message, null)
                        }
                    }

                    "saveBackup" -> {
                        try {
                            val data = call.argument<String>("data") ?: "{}"
                            val savedPath = BackupReceiver.writeBackupToStorage(this, data)
                            result.success(savedPath)
                        } catch (e: Exception) {
                            result.error("BACKUP_ERROR", e.message, null)
                        }
                    }

                    "checkLocalBackup" -> {
                        try {
                            result.success(BackupReceiver.findLocalBackup(this))
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }

                    "setAutoBackupEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        BackupReceiver.setAutoEnabled(this, enabled)
                        result.success(true)
                    }

                    "getLastBackupLabel" -> {
                        result.success(BackupReceiver.getLastBackupLabel(this))
                    }

                    "shareBackupToDrive" -> {
                        try {
                            val data = call.argument<String>("data") ?: "{}"
                            val backupDir = File(cacheDir, "backups")
                            backupDir.mkdirs()
                            val backupFile = File(backupDir, "agentx_backup.json")
                            backupFile.writeText(data, Charsets.UTF_8)
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                backupFile
                            )
                            val driveIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "application/json"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                putExtra(Intent.EXTRA_SUBJECT, "AgentX Backup")
                                putExtra(Intent.EXTRA_TITLE, "agentx_backup.json")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                setPackage("com.google.android.apps.docs")
                            }
                            if (driveIntent.resolveActivity(packageManager) != null) {
                                startActivity(driveIntent)
                                result.success("drive")
                            } else {
                                driveIntent.setPackage(null)
                                startActivity(Intent.createChooser(driveIntent, "Save Backup to Cloud"))
                                result.success("chooser")
                            }
                        } catch (e: Exception) {
                            result.error("DRIVE_BACKUP_ERROR", e.message, null)
                        }
                    }

                    "pickAndLoadBackup" -> {
                        if (pendingRestoreResult != null) {
                            pendingRestoreResult?.error("CANCELLED", "Another picker is open", null)
                            pendingRestoreResult = null
                        }
                        try {
                            pendingRestoreResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf("application/json", "text/plain", "application/octet-stream")
                                )
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                    putExtra(
                                        DocumentsContract.EXTRA_INITIAL_URI,
                                        Uri.parse("content://com.android.externalstorage.documents/document/primary%3ADownload%2FAgentX")
                                    )
                                }
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, pickBackupRequestCode)
                        } catch (e: Exception) {
                            pendingRestoreResult = null
                            result.error("PICK_ERROR", e.message, null)
                        }
                    }

                    "shareText" -> {
                        try {
                            val title = call.argument<String>("title") ?: "AgentX Export"
                            val text = call.argument<String>("text") ?: ""
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_SUBJECT, title)
                                putExtra(Intent.EXTRA_TEXT, text)
                            }
                            startActivity(Intent.createChooser(sendIntent, title))
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SHARE_ERROR", e.message, null)
                        }
                    }

                    "sharePdfReport" -> {
                        try {
                            val payloadJson = call.argument<String>("payload") ?: "{}"
                            val pdfFile = generatePdfReport(JSONObject(payloadJson))
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                pdfFile
                            )
                            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "application/pdf"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                putExtra(Intent.EXTRA_SUBJECT, pdfFile.nameWithoutExtension)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(sendIntent, "Share PDF Report"))
                            result.success(pdfFile.name)
                        } catch (e: Exception) {
                            result.error("PDF_ERROR", e.message, null)
                        }
                    }

                    "addToCalendar" -> {
                        try {
                            val title = call.argument<String>("title") ?: "AgentX Task"
                            val description = call.argument<String>("description") ?: ""
                            val offsetHours = call.argument<Int>("offsetHours") ?: 12
                            val durationMinutes = call.argument<Int>("durationMinutes") ?: 45
                            val startMs = System.currentTimeMillis() + offsetHours * 3600L * 1000L
                            val endMs = startMs + durationMinutes * 60L * 1000L

                            val calIntent = Intent(Intent.ACTION_INSERT).apply {
                                data = CalendarContract.Events.CONTENT_URI
                                putExtra(CalendarContract.Events.TITLE, title)
                                putExtra(CalendarContract.Events.DESCRIPTION, description)
                                putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMs)
                                putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMs)
                            }
                            startActivity(calIntent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("CALENDAR_ERROR", e.message, null)
                        }
                    }

                    "openUrl" -> {
                        try {
                            val url = call.argument<String>("url") ?: ""
                            if (url.startsWith("https://") || url.startsWith("http://")) {
                                val browserIntent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                startActivity(browserIntent)
                                result.success(true)
                            } else {
                                result.error("INVALID_URL", "Unsupported URL scheme", null)
                            }
                        } catch (e: Exception) {
                            result.error("URL_ERROR", e.message, null)
                        }
                    }

                    "getNotificationStatus" -> {
                        try {
                            val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
                            val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                            val exactAllowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                alarmManager.canScheduleExactAlarms()
                            } else {
                                true
                            }
                            result.success(
                                mapOf(
                                    "enabled" to enabled,
                                    "exactAllowed" to exactAllowed
                                )
                            )
                        } catch (e: Exception) {
                            result.error("STATUS_ERROR", e.message, null)
                        }
                    }

                    "openNotificationSettings" -> {
                        try {
                            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                }
                            } else {
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = Uri.fromParts("package", packageName, null)
                                }
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.message, null)
                        }
                    }

                    "openExactAlarmSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                    data = Uri.fromParts("package", packageName, null)
                                }
                                startActivity(intent)
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        } catch (e: Exception) {
                            result.error("EXACT_ALARM_SETTINGS_ERROR", e.message, null)
                        }
                    }

                    "scheduleTaskNotification" -> {
                        try {
                            val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                val granted = ContextCompat.checkSelfPermission(
                                    this,
                                    Manifest.permission.POST_NOTIFICATIONS
                                ) == PackageManager.PERMISSION_GRANTED
                                if (!granted) {
                                    ActivityCompat.requestPermissions(
                                        this,
                                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                        4402
                                    )
                                }
                            }
                            val taskId = call.argument<String>("taskId") ?: ""
                            val taskTitle = call.argument<String>("taskTitle") ?: "Scheduled task"
                            val missionTitle = call.argument<String>("missionTitle") ?: "AgentX"
                            val notifTitle = call.argument<String>("notifTitle")
                            val notifBody = call.argument<String>("notifBody")
                            val triggerAtMs = call.argument<Long>("triggerAtMs") ?: 0L

                            val mode = ReminderReceiver.scheduleAlarm(
                                context = this,
                                taskId = taskId,
                                taskTitle = taskTitle,
                                missionTitle = missionTitle,
                                triggerAtMs = triggerAtMs,
                                notifTitle = notifTitle,
                                notifBody = notifBody
                            )
                            result.success(
                                when {
                                    !enabled -> "disabled"
                                    mode == "past" -> "past"
                                    mode == "inexact" -> "inexact"
                                    else -> "exact"
                                }
                            )
                        } catch (e: Exception) {
                            result.error("ALARM_ERROR", e.message, null)
                        }
                    }

                    "requestNotificationPermission" -> {
                        try {
                            val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                val granted = ContextCompat.checkSelfPermission(
                                    this,
                                    Manifest.permission.POST_NOTIFICATIONS
                                ) == PackageManager.PERMISSION_GRANTED
                                if (granted && enabled) {
                                    result.success("granted")
                                } else if (!granted) {
                                    ActivityCompat.requestPermissions(
                                        this,
                                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                        4402
                                    )
                                    result.success("requested")
                                } else {
                                    result.success("disabled")
                                }
                            } else {
                                result.success(if (enabled) "granted" else "disabled")
                            }
                        } catch (e: Exception) {
                            result.error("PERM_ERROR", e.message, null)
                        }
                    }

                    "sendTestNotification" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                val granted = ContextCompat.checkSelfPermission(
                                    this,
                                    Manifest.permission.POST_NOTIFICATIONS
                                ) == PackageManager.PERMISSION_GRANTED
                                if (!granted) {
                                    ActivityCompat.requestPermissions(
                                        this,
                                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                        4402
                                    )
                                    result.success("permission_requested")
                                    return@setMethodCallHandler
                                }
                            }
                            if (!NotificationManagerCompat.from(this).areNotificationsEnabled()) {
                                result.success("disabled")
                                return@setMethodCallHandler
                            }
                            val title = call.argument<String>("notifTitle") ?: "Scheduled Focus · AgentX"
                            val body = call.argument<String>("notifBody")
                                ?: "Notifications are active. Scheduled task reminders will arrive here on time."
                            val posted = ReminderReceiver.postNotification(
                                context = this,
                                taskId = "agentx_test_${System.currentTimeMillis()}",
                                title = title,
                                body = body
                            )
                            result.success(if (posted) "sent" else "failed")
                        } catch (e: Exception) {
                            result.error("TEST_NOTIF_ERROR", e.message, null)
                        }
                    }

                    "cancelTaskNotification" -> {
                        try {
                            val taskId = call.argument<String>("taskId") ?: ""
                            if (taskId.isNotEmpty()) {
                                val alarmIntent = Intent(this, ReminderReceiver::class.java)
                                val pending = PendingIntent.getBroadcast(
                                    this,
                                    taskId.hashCode(),
                                    alarmIntent,
                                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                                )
                                if (pending != null) {
                                    val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                                    alarmManager.cancel(pending)
                                    pending.cancel()
                                }
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("CANCEL_ALARM_ERROR", e.message, null)
                        }
                    }

                    "listenForSpeech" -> {
                        try {
                            if (pendingVoiceResult != null) {
                                pendingVoiceResult?.success(null)
                                pendingVoiceResult = null
                            }
                            val prompt = call.argument<String>("prompt") ?: "Speak your goal or plan"
                            val speechIntent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                                putExtra(
                                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
                                )
                                putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.getDefault())
                                putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
                                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                            }
                            if (speechIntent.resolveActivity(packageManager) == null) {
                                result.error(
                                    "SPEECH_UNAVAILABLE",
                                    "Voice input service is not available on this device.",
                                    null
                                )
                            } else {
                                pendingVoiceResult = result
                                @Suppress("DEPRECATION")
                                startActivityForResult(speechIntent, voiceInputRequestCode)
                            }
                        } catch (e: Exception) {
                            pendingVoiceResult = null
                            result.error("SPEECH_ERROR", e.message, null)
                        }
                    }

                    "startVoiceRecording" -> {
                        if (ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.RECORD_AUDIO
                            ) != PackageManager.PERMISSION_GRANTED
                        ) {
                            pendingMicPermResult?.success("denied")
                            pendingMicPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.RECORD_AUDIO),
                                micPermissionRequestCode
                            )
                        } else {
                            result.success(beginAudioRecording())
                        }
                    }

                    "stopVoiceRecording" -> {
                        try {
                            val b64 = finishAudioRecording()
                            result.success(b64)
                        } catch (e: Exception) {
                            discardAudioRecording()
                            result.error("REC_STOP_ERROR", e.message, null)
                        }
                    }

                    "cancelVoiceRecording" -> {
                        discardAudioRecording()
                        result.success(true)
                    }

                    "getVoiceAmplitude" -> {
                        val amp = try {
                            mediaRecorder?.maxAmplitude ?: 0
                        } catch (_: Exception) {
                            0
                        }
                        result.success(amp)
                    }

                    "getAppVersion" -> {
                        val version = try {
                            packageManager.getPackageInfo(packageName, 0).versionName ?: "1.4.3"
                        } catch (_: Exception) {
                            "1.4.3"
                        }
                        result.success(version)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun beginAudioRecording(): String {
        discardAudioRecording()
        return try {
            val outFile = File(cacheDir, "agentx_voice_cmd.m4a")
            if (outFile.exists()) outFile.delete()
            val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(this)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }
            recorder.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioSamplingRate(16000)
                setAudioEncodingBitRate(32000)
                setAudioChannels(1)
                setOutputFile(outFile.absolutePath)
                prepare()
                start()
            }
            mediaRecorder = recorder
            voiceRecordingFile = outFile
            "started"
        } catch (_: Exception) {
            discardAudioRecording()
            "error"
        }
    }

    private fun finishAudioRecording(): String? {
        val recorder = mediaRecorder ?: return null
        val file = voiceRecordingFile
        mediaRecorder = null
        voiceRecordingFile = null
        try {
            recorder.stop()
        } catch (_: Exception) {
            // Short tap (<200ms) can throw RuntimeException on stop
            try { recorder.release() } catch (_: Exception) {}
            file?.delete()
            return null
        }
        try { recorder.release() } catch (_: Exception) {}
        if (file == null || !file.exists() || file.length() < 256L) {
            file?.delete()
            return null
        }
        val bytes = file.readBytes()
        file.delete()
        return Base64.encodeToString(bytes, Base64.NO_WRAP)
    }

    private fun discardAudioRecording() {
        val recorder = mediaRecorder
        mediaRecorder = null
        if (recorder != null) {
            try { recorder.stop() } catch (_: Exception) {}
            try { recorder.release() } catch (_: Exception) {}
        }
        voiceRecordingFile?.delete()
        voiceRecordingFile = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == micPermissionRequestCode) {
            val callback = pendingMicPermResult ?: return
            pendingMicPermResult = null
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                callback.success(beginAudioRecording())
            } else {
                callback.success("denied")
            }
        }
    }

    override fun onDestroy() {
        discardAudioRecording()
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == voiceInputRequestCode) {
            val callback = pendingVoiceResult ?: return
            pendingVoiceResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                callback.success(matches?.firstOrNull())
            } else {
                callback.success(null)
            }
            return
        }
        if (requestCode != pickBackupRequestCode) return
        val callback = pendingRestoreResult ?: return
        pendingRestoreResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }
        try {
            val uri: Uri = data.data!!
            val text = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use {
                it.readText()
            }
            callback.success(text)
        } catch (e: Exception) {
            callback.error("RESTORE_READ_ERROR", e.message, null)
        }
    }

    private fun wrapText(text: String, paint: Paint, maxWidth: Float): List<String> {
        val words = text.split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return listOf("")
        val lines = mutableListOf<String>()
        var current = ""
        for (word in words) {
            val candidate = if (current.isEmpty()) word else "$current $word"
            if (paint.measureText(candidate) <= maxWidth) {
                current = candidate
            } else {
                if (current.isNotEmpty()) lines.add(current)
                current = word
            }
        }
        if (current.isNotEmpty()) lines.add(current)
        return lines
    }

    private fun generatePdfReport(data: JSONObject): File {
        val pageWidth = 595 // A4 points
        val pageHeight = 842
        val margin = 40f
        val contentWidth = pageWidth - margin * 2

        val title = data.optString("title", "AgentX Mission")
        val goal = data.optString("goal", "")
        val category = data.optString("category", "Mission")
        val progress = data.optInt("progressPercent", 0)
        val completed = data.optInt("completed", 0)
        val pending = data.optInt("pending", 0)
        val failed = data.optInt("failed", 0)
        val adapted = data.optInt("adaptations", 0)
        val verifyRate = data.optInt("verifyRate", 0)
        val tasks = data.optJSONArray("tasks") ?: JSONArray()
        val logs = data.optJSONArray("logs") ?: JSONArray()
        val dateStr = SimpleDateFormat("dd MMM yyyy · HH:mm", Locale.getDefault()).format(Date())

        val colObsidian = Color.parseColor("#0C0E0D")
        val colEmerald = Color.parseColor("#4F9D7A")
        val colSageBg = Color.parseColor("#ECF4F0")
        val colRose = Color.parseColor("#B85050")
        val colRoseBg = Color.parseColor("#FBEFEF")
        val colTerra = Color.parseColor("#A46D4E")
        val colTerraBg = Color.parseColor("#FAF2EC")
        val colCardBg = Color.parseColor("#F5F6F6")
        val colBorder = Color.parseColor("#DFE3E1")
        val colText = Color.parseColor("#181C1A")
        val colMuted = Color.parseColor("#5C6661")

        val doc = PdfDocument()
        var pageNum = 1
        var pageInfo = PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pageNum).create()
        var page = doc.startPage(pageInfo)
        var canvas: Canvas = page.canvas
        var y = 0f

        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1f
            color = colBorder
        }
        val textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG)

        fun drawFooter(c: Canvas, num: Int) {
            textPaint.color = colMuted
            textPaint.textSize = 9f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
            c.drawLine(margin, pageHeight - 40f, pageWidth - margin, pageHeight - 40f, strokePaint)
            c.drawText("AgentX Mission Report · Generated $dateStr", margin, pageHeight - 24f, textPaint)
            val pgLabel = "Page $num"
            val pgW = textPaint.measureText(pgLabel)
            c.drawText(pgLabel, pageWidth - margin - pgW, pageHeight - 24f, textPaint)
        }

        fun ensureSpace(needed: Float) {
            if (y + needed > pageHeight - 58f) {
                drawFooter(canvas, pageNum)
                doc.finishPage(page)
                pageNum++
                pageInfo = PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pageNum).create()
                page = doc.startPage(pageInfo)
                canvas = page.canvas
                fillPaint.color = colObsidian
                canvas.drawRect(0f, 0f, pageWidth.toFloat(), 36f, fillPaint)
                textPaint.color = Color.WHITE
                textPaint.textSize = 10f
                textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                canvas.drawText("AgentX  ·  $title", margin, 22f, textPaint)
                y = 58f
            }
        }

        // === HERO HEADER BANNER ===
        fillPaint.color = colObsidian
        canvas.drawRect(0f, 0f, pageWidth.toFloat(), 156f, fillPaint)

        val logoBox = RectF(margin, 28f, margin + 32f, 60f)
        fillPaint.color = Color.parseColor("#161B18")
        canvas.drawRoundRect(logoBox, 8f, 8f, fillPaint)
        strokePaint.color = Color.parseColor("#2B3630")
        canvas.drawRoundRect(logoBox, 8f, 8f, strokePaint)
        val emPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            strokeWidth = 3.2f
            strokeCap = Paint.Cap.ROUND
            style = Paint.Style.STROKE
        }
        emPaint.color = Color.parseColor("#EDEDEB")
        canvas.drawLine(margin + 9f, 37f, margin + 23f, 51f, emPaint)
        emPaint.color = colEmerald
        canvas.drawLine(margin + 9f, 51f, margin + 23f, 37f, emPaint)
        strokePaint.color = colBorder

        textPaint.color = colEmerald
        textPaint.textSize = 11f
        textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        canvas.drawText("AGENTX  ·  ${category.uppercase(Locale.getDefault())}", margin + 42f, 41f, textPaint)
        textPaint.color = Color.parseColor("#9BA5A0")
        textPaint.textSize = 9.5f
        textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
        canvas.drawText("Generated $dateStr", margin + 42f, 56f, textPaint)

        textPaint.color = Color.WHITE
        textPaint.textSize = 21f
        textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        val titleLines = wrapText(title, textPaint, contentWidth).take(2)
        var ty = 92f
        for (line in titleLines) {
            canvas.drawText(line, margin, ty, textPaint)
            ty += 24f
        }

        textPaint.color = Color.parseColor("#B5BDB9")
        textPaint.textSize = 11f
        textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
        val goalLines = wrapText(goal, textPaint, contentWidth).take(2)
        for (line in goalLines) {
            canvas.drawText(line, margin, ty, textPaint)
            ty += 15f
        }

        y = 180f

        val gap = 10f
        val cardW = (contentWidth - gap * 3) / 4f
        val cardH = 60f
        val kpis = listOf(
            Triple("COMPLETED", completed.toString(), colEmerald),
            Triple("PENDING", pending.toString(), colText),
            Triple("NEEDS RETRY", failed.toString(), colRose),
            Triple("ADAPTATIONS", adapted.toString(), colTerra)
        )
        kpis.forEachIndexed { idx, (label, value, color) ->
            val left = margin + idx * (cardW + gap)
            val rect = RectF(left, y, left + cardW, y + cardH)
            fillPaint.color = colCardBg
            canvas.drawRoundRect(rect, 8f, 8f, fillPaint)
            canvas.drawRoundRect(rect, 8f, 8f, strokePaint)

            textPaint.color = colMuted
            textPaint.textSize = 8.5f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            canvas.drawText(label, left + 12f, y + 19f, textPaint)

            textPaint.color = color
            textPaint.textSize = 21f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            canvas.drawText(value, left + 12f, y + 46f, textPaint)
        }
        y += cardH + 18f

        textPaint.color = colText
        textPaint.textSize = 11f
        textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        canvas.drawText("Overall Progress: $progress%", margin, y + 10f, textPaint)
        val vrText = "Verification Pass Rate: $verifyRate%"
        textPaint.color = colEmerald
        val vrW = textPaint.measureText(vrText)
        canvas.drawText(vrText, pageWidth - margin - vrW, y + 10f, textPaint)
        y += 18f

        val trackRect = RectF(margin, y, pageWidth - margin, y + 8f)
        fillPaint.color = colBorder
        canvas.drawRoundRect(trackRect, 4f, 4f, fillPaint)
        val fillW = (contentWidth * (progress.coerceIn(0, 100) / 100f))
        if (fillW > 2f) {
            val fillRect = RectF(margin, y, margin + fillW, y + 8f)
            fillPaint.color = if (failed > 0) colRose else colEmerald
            canvas.drawRoundRect(fillRect, 4f, 4f, fillPaint)
        }
        y += 28f

        textPaint.color = colText
        textPaint.textSize = 12f
        textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        canvas.drawText("TASKS & STATUS (${tasks.length()})", margin, y, textPaint)
        y += 10f

        for (i in 0 until tasks.length()) {
            val t = tasks.optJSONObject(i) ?: continue
            val tOrder = t.optInt("order", i + 1)
            val tTitle = t.optString("title", "Task")
            val tDay = t.optString("day", "")
            val tType = t.optString("type", "")
            val tStatus = t.optString("status", "pending").lowercase(Locale.getDefault())
            val tSummary = t.optString("verificationSummary", "")

            val titleMaxW = contentWidth - 110f
            textPaint.textSize = 11f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            val tLines = wrapText("$tOrder. $tTitle", textPaint, titleMaxW)
            val rowH = 28f + tLines.size * 14f + (if (tSummary.isNotEmpty()) 13f else 0f)
            ensureSpace(rowH + 8f)

            val rowRect = RectF(margin, y, pageWidth - margin, y + rowH)
            fillPaint.color = Color.WHITE
            canvas.drawRoundRect(rowRect, 7f, 7f, fillPaint)
            canvas.drawRoundRect(rowRect, 7f, 7f, strokePaint)

            val (pillText, pillFg, pillBg) = when (tStatus) {
                "verified" -> Triple("DONE", colEmerald, colSageBg)
                "failed" -> Triple("RETRY", colRose, colRoseBg)
                "adapted" -> Triple("UPDATED", colTerra, colTerraBg)
                else -> Triple("PENDING", colMuted, colCardBg)
            }
            val pillRect = RectF(pageWidth - margin - 78f, y + 11f, pageWidth - margin - 12f, y + 29f)
            fillPaint.color = pillBg
            canvas.drawRoundRect(pillRect, 9f, 9f, fillPaint)
            textPaint.color = pillFg
            textPaint.textSize = 8.5f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            val pw = textPaint.measureText(pillText)
            canvas.drawText(pillText, pillRect.centerX() - pw / 2f, pillRect.centerY() + 3f, textPaint)

            textPaint.color = colText
            textPaint.textSize = 11f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            var ry = y + 19f
            for (ln in tLines) {
                canvas.drawText(ln, margin + 12f, ry, textPaint)
                ry += 14f
            }

            textPaint.color = colMuted
            textPaint.textSize = 9.5f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
            canvas.drawText("$tDay · $tType", margin + 12f, ry, textPaint)
            if (tSummary.isNotEmpty()) {
                ry += 13f
                textPaint.color = if (tStatus == "failed") colRose else colEmerald
                textPaint.textSize = 9f
                canvas.drawText(tSummary, margin + 12f, ry, textPaint)
            }
            y += rowH + 8f
        }

        if (logs.length() > 0) {
            y += 10f
            ensureSpace(50f)
            textPaint.color = colText
            textPaint.textSize = 12f
            textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            canvas.drawText("RECENT ACTIVITY", margin, y, textPaint)
            y += 14f

            val maxLogs = minOf(logs.length(), 10)
            for (i in 0 until maxLogs) {
                val l = logs.optJSONObject(i) ?: continue
                val stage = l.optString("stage", "LOG")
                val time = l.optString("timestamp", "")
                val msg = l.optString("message", "")
                textPaint.textSize = 9.5f
                textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
                val msgLines = wrapText(msg, textPaint, contentWidth - 95f)
                val blockH = maxOf(18f, msgLines.size * 12.5f + 4f)
                ensureSpace(blockH + 4f)

                textPaint.color = colEmerald
                textPaint.textSize = 8.5f
                textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                canvas.drawText(stage, margin, y + 10f, textPaint)

                textPaint.color = colText
                textPaint.textSize = 9.5f
                textPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
                var ly = y + 10f
                for (ml in msgLines) {
                    canvas.drawText(ml, margin + 62f, ly, textPaint)
                    ly += 12.5f
                }

                textPaint.color = colMuted
                textPaint.textSize = 8.5f
                val tw = textPaint.measureText(time)
                canvas.drawText(time, pageWidth - margin - tw, y + 10f, textPaint)
                y += blockH + 4f
            }
        }

        drawFooter(canvas, pageNum)
        doc.finishPage(page)

        val reportsDir = File(cacheDir, "reports")
        reportsDir.mkdirs()
        val safeName = title.replace(Regex("[^A-Za-z0-9]+"), "_").trim('_').ifEmpty { "Mission" }
        val outFile = File(reportsDir, "AgentX_${safeName}_Report.pdf")
        FileOutputStream(outFile).use { fos ->
            doc.writeTo(fos)
        }
        doc.close()
        return outFile
    }
}
