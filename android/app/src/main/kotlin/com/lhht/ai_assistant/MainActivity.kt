package com.lhht.ai_assistant

import android.Manifest
import android.content.ContentUris
import android.content.pm.PackageManager
import android.provider.CalendarContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ai_assistant/agenda")
            .setMethodCallHandler { call, result ->
                if (call.method == "todayEvents") {
                    result.success(readTodayEvents())
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun readTodayEvents(): List<Map<String, Any>> {
        if (checkSelfPermission(Manifest.permission.READ_CALENDAR) != PackageManager.PERMISSION_GRANTED) {
            return emptyList()
        }
        val start = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val end = start + 24L * 60L * 60L * 1000L
        val builder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, start)
        ContentUris.appendId(builder, end)
        val events = mutableListOf<Map<String, Any>>()
        try {
            contentResolver.query(
                builder.build(),
                arrayOf(
                    CalendarContract.Instances.TITLE,
                    CalendarContract.Instances.BEGIN
                ),
                null,
                null,
                "${CalendarContract.Instances.BEGIN} ASC"
            )?.use { cursor ->
                val titleIndex = cursor.getColumnIndex(CalendarContract.Instances.TITLE)
                val beginIndex = cursor.getColumnIndex(CalendarContract.Instances.BEGIN)
                while (cursor.moveToNext() && events.size < 8) {
                    val title = if (titleIndex >= 0) cursor.getString(titleIndex) ?: "" else ""
                    if (title.isBlank()) continue
                    val begin = if (beginIndex >= 0) cursor.getLong(beginIndex) else 0L
                    events.add(
                        mapOf(
                            "title" to title,
                            "start" to begin
                        )
                    )
                }
            }
        } catch (_: Exception) {
            return emptyList()
        }
        return events
    }
}
