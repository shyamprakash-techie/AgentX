package com.agentx.app.agentx

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Runs hour-to-hour background backups of agentx_state.json to
 * Downloads/AgentX/agentx_backup.json whenever data has changed and auto-backup
 * is enabled. Also provides shared storage helpers for MainActivity and BootReceiver.
 */
class BackupReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        backupStateIfChanged(context)
    }

    companion object {
        private const val TAG = "AgentXBackup"
        private const val PREFS = "agentx_backup_prefs"
        private const val KEY_LAST_HASH = "last_hash"
        private const val KEY_LAST_LABEL = "last_label"
        private const val KEY_AUTO_ENABLED = "auto_enabled"
        private const val ALARM_REQ_CODE = 5501
        private const val BACKUP_FILE = "agentx_backup.json"

        fun setAutoEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_AUTO_ENABLED, enabled)
                .apply()
            if (enabled) {
                scheduleHourly(context)
            } else {
                cancelHourly(context)
            }
        }

        fun getLastBackupLabel(context: Context): String {
            return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_LAST_LABEL, "") ?: ""
        }

        fun scheduleHourly(context: Context) {
            val enabled = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getBoolean(KEY_AUTO_ENABLED, true)
            if (!enabled) return

            val intent = Intent(context, BackupReceiver::class.java)
            val pending = PendingIntent.getBroadcast(
                context,
                ALARM_REQ_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val interval = AlarmManager.INTERVAL_HOUR
            val firstTrigger = System.currentTimeMillis() + interval
            alarmManager.setInexactRepeating(
                AlarmManager.RTC_WAKEUP,
                firstTrigger,
                interval,
                pending
            )
        }

        fun cancelHourly(context: Context) {
            val intent = Intent(context, BackupReceiver::class.java)
            val pending = PendingIntent.getBroadcast(
                context,
                ALARM_REQ_CODE,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pending != null) {
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                alarmManager.cancel(pending)
                pending.cancel()
            }
        }

        private fun sha256(input: String): String {
            val digest = MessageDigest.getInstance("SHA-256").digest(input.toByteArray(Charsets.UTF_8))
            return digest.joinToString("") { "%02x".format(it) }
        }

        private fun formatNowLabel(): String {
            return SimpleDateFormat("dd MMM · HH:mm", Locale.getDefault()).format(Date())
        }

        private fun contentHashOfJson(jsonData: String): String {
            return try {
                val root = JSONObject(jsonData)
                val key = buildString {
                    append(root.optString("userName", "").trim()).append('|')
                    append(root.optString("userRole", "General").trim()).append('|')
                    append(root.optString("themeMode", "dark")).append('|')
                    append(root.optBoolean("autoDailyBackup", true)).append('|')
                    append(root.optString("selectedMissionId", "")).append('|')
                    append(root.optJSONArray("missions")?.toString() ?: "[]").append('|')
                    append(root.optJSONObject("checklistState")?.toString() ?: "{}").append('|')
                    append(root.optJSONObject("quizAnswers")?.toString() ?: "{}")
                }
                sha256(key)
            } catch (_: Exception) {
                sha256(jsonData)
            }
        }

        fun writeBackupToStorage(context: Context, jsonData: String): String {
            val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/AgentX/"
            val bytes = jsonData.toByteArray(Charsets.UTF_8)
            val label = formatNowLabel()
            val contentHash = contentHashOfJson(jsonData)
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val resolver = context.contentResolver
                val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val selection = "${MediaStore.MediaColumns.DISPLAY_NAME} = ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} = ?"
                val selectionArgs = arrayOf(BACKUP_FILE, relativePath)

                var existingUri: Uri? = null
                resolver.query(collection, arrayOf(MediaStore.MediaColumns._ID), selection, selectionArgs, null)
                    ?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val id = cursor.getLong(0)
                            existingUri = Uri.withAppendedPath(collection, id.toString())
                        }
                    }

                // Prefer overwriting the existing file in place to prevent duplicate (1) files
                if (existingUri != null) {
                    val updatedInPlace = try {
                        resolver.openOutputStream(existingUri, "wt")?.use { out ->
                            out.write(bytes)
                            out.flush()
                        } != null
                    } catch (_: Exception) {
                        false
                    }
                    if (updatedInPlace) {
                        prefs.edit()
                            .putString(KEY_LAST_HASH, contentHash)
                            .putString(KEY_LAST_LABEL, label)
                            .apply()
                        return "Downloads/AgentX/$BACKUP_FILE"
                    }
                    try {
                        resolver.delete(existingUri, null, null)
                    } catch (_: Exception) {}
                }

                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, BACKUP_FILE)
                    put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }

                val targetUri = resolver.insert(collection, values)
                    ?: throw IllegalStateException("Could not create backup file in Downloads/AgentX")

                resolver.openOutputStream(targetUri, "w")?.use { out ->
                    out.write(bytes)
                    out.flush()
                } ?: throw IllegalStateException("Could not open backup output stream")

                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(targetUri, values, null, null)

                prefs.edit()
                    .putString(KEY_LAST_HASH, contentHash)
                    .putString(KEY_LAST_LABEL, label)
                    .apply()
                return "Downloads/AgentX/$BACKUP_FILE"
            }

            // Fallback for Android 7-9
            @Suppress("DEPRECATION")
            val dir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "AgentX"
            )
            if (!dir.exists()) dir.mkdirs()
            val file = File(dir, BACKUP_FILE)
            file.writeBytes(bytes)
            prefs.edit()
                .putString(KEY_LAST_HASH, contentHash)
                .putString(KEY_LAST_LABEL, label)
                .apply()
            return "Downloads/AgentX/$BACKUP_FILE"
        }

        /**
         * Reads an existing Downloads/AgentX/agentx_backup.json if accessible to this app
         * (works automatically on Android 7-9, same-UID upgrades, and devices allowing access).
         */
        fun findLocalBackup(context: Context): String? {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                try {
                    val resolver = context.contentResolver
                    val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                    val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/AgentX/"
                    val selection = "${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ? AND ${MediaStore.MediaColumns.RELATIVE_PATH} = ?"
                    val selectionArgs = arrayOf("agentx_backup%", relativePath)
                    val sortOrder = "${MediaStore.MediaColumns.DATE_MODIFIED} DESC"
                    resolver.query(
                        collection,
                        arrayOf(MediaStore.MediaColumns._ID),
                        selection,
                        selectionArgs,
                        sortOrder
                    )?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val id = cursor.getLong(0)
                            val uri = Uri.withAppendedPath(collection, id.toString())
                            val text = resolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use {
                                it.readText()
                            }
                            if (!text.isNullOrBlank() && text.contains("\"missions\"")) {
                                return text
                            }
                        }
                    }
                } catch (_: Exception) {}
            }

            // Direct File check fallback (Android 7-9 or accessible storage)
            return try {
                @Suppress("DEPRECATION")
                val file = File(
                    File(
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                        "AgentX"
                    ),
                    BACKUP_FILE
                )
                if (file.exists() && file.canRead()) {
                    val text = file.readText(Charsets.UTF_8)
                    if (text.isNotBlank() && text.contains("\"missions\"")) text else null
                } else {
                    null
                }
            } catch (_: Exception) {
                null
            }
        }

        private fun backupStateIfChanged(context: Context) {
            try {
                val stateFile = File(context.filesDir, "agentx_state.json")
                if (!stateFile.exists()) return
                val raw = stateFile.readText(Charsets.UTF_8)
                val root = JSONObject(raw)
                val autoEnabled = root.optBoolean("autoDailyBackup", true)
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                prefs.edit().putBoolean(KEY_AUTO_ENABLED, autoEnabled).apply()
                if (!autoEnabled) return

                // Only back up meaningful user data once onboarding or missions exist
                val userName = root.optString("userName", "").trim()
                val missions = root.optJSONArray("missions")
                if (userName.isEmpty() && (missions == null || missions.length() == 0)) return

                // Build portable JSON excluding private API key
                val portable = JSONObject().apply {
                    put("format", "agentx-backup-v1")
                    put("exportedAt", SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).format(Date()))
                    put("userName", userName)
                    put("userRole", root.optString("userRole", "General").trim())
                    put("themeMode", root.optString("themeMode", "dark"))
                    put("autoDailyBackup", autoEnabled)
                    put("hasSeededDemo", root.optBoolean("hasSeededDemo", true))
                    put("selectedMissionId", root.optString("selectedMissionId", ""))
                    put("missions", missions ?: org.json.JSONArray())
                    put("checklistState", root.optJSONObject("checklistState") ?: JSONObject())
                    put("quizAnswers", root.optJSONObject("quizAnswers") ?: JSONObject())
                }

                // Compare hash ignoring volatile exportedAt timestamp
                val portableJson = portable.toString()
                val contentKey = contentHashOfJson(portableJson)
                val lastHash = prefs.getString(KEY_LAST_HASH, "") ?: ""
                if (contentKey == lastHash) return

                writeBackupToStorage(context, portableJson)
            } catch (e: Exception) {
                Log.e(TAG, "Hourly backup failed: ${e.message}", e)
            }
        }
    }
}
