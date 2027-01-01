package com.agentx.app.agentx

import android.content.Intent
import android.provider.CalendarContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "agentx/platform"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveState" -> {
                        try {
                            val data = call.argument<String>("data") ?: "{}"
                            val file = File(filesDir, "agentx_state.json")
                            file.writeText(data, Charsets.UTF_8)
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

                    else -> result.notImplemented()
                }
            }
    }
}
