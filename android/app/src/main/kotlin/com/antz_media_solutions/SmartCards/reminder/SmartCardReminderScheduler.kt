package com.antz_media_solutions.SmartCards.reminder

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

private const val TAG = "SmartCardReminderSched"
private const val PREFS_NAME = "scard_call_alarms_prefs"
private const val KEY_DAILY_BRIEFING = "daily_briefing_json"
private const val KEY_SCHEDULED_TASKS = "scheduled_tasks_json"

object SmartCardReminderScheduler {

    const val CHANNEL_CALL_ALERTS = "scard_call_alerts"

    const val EXTRA_ALERT_TYPE = "extra_alert_type"
    const val EXTRA_TASK_ID = "extra_task_id"
    const val EXTRA_TITLE = "extra_title"
    const val EXTRA_TIME_LABEL = "extra_time_label"
    const val EXTRA_BRIEFING_SCRIPT = "extra_briefing_script"
    const val EXTRA_LANGUAGE_CODE = "extra_language_code"
    const val EXTRA_SPEECH_RATE = "extra_speech_rate"
    const val EXTRA_NAG_ENABLED = "extra_nag_enabled"
    const val EXTRA_NAG_INTERVAL_MINUTES = "extra_nag_interval_minutes"

    const val TYPE_EVENT_REMINDER = "EVENT_REMINDER"
    const val TYPE_DAILY_BRIEFING = "DAILY_BRIEFING"
    const val TYPE_NAG_REMINDER = "NAG_REMINDER"

    private const val DAILY_BRIEFING_REQUEST_CODE = 990101
    private const val TASK_BASE_REQUEST_CODE = 700000
    private const val NAG_BASE_REQUEST_CODE = 800000

    fun ensureNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(NotificationManager::class.java) ?: return
            if (nm.getNotificationChannel(CHANNEL_CALL_ALERTS) != null) return

            val ringtoneUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            val audioAttrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            val channel = NotificationChannel(
                CHANNEL_CALL_ALERTS,
                "SmartCard AI Call Alerts & Briefings",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Incoming call-style reminders and scheduled daily voice briefings from SmartCard AI"
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 600, 400, 600)
                setSound(ringtoneUri, audioAttrs)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(channel)
        }
    }

    fun canScheduleExactAlarms(context: Context): Boolean {
        val am = context.getSystemService(AlarmManager::class.java) ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }
    }

    fun openExactAlarmSettings(context: Context): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                    data = Uri.parse("package:${context.packageName}")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
                true
            } else {
                false
            }
        } catch (e: Exception) {
            Log.w(TAG, "Unable to open exact alarm settings", e)
            false
        }
    }

    fun scheduleTaskCallAlert(
        context: Context,
        taskId: Int,
        title: String,
        timeLabel: String,
        triggerAtMillis: Long,
        script: String,
        languageCode: String,
        speechRate: Float,
        nagIfIncomplete: Boolean = false,
        nagIntervalMinutes: Int = 15,
        persist: Boolean = true,
    ): Boolean {
        if (triggerAtMillis <= System.currentTimeMillis() + 5_000L) return false
        ensureNotificationChannel(context)

        val intent = Intent(context, SmartCardAlarmReceiver::class.java).apply {
            putExtra(EXTRA_ALERT_TYPE, TYPE_EVENT_REMINDER)
            putExtra(EXTRA_TASK_ID, taskId)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_TIME_LABEL, timeLabel)
            putExtra(EXTRA_BRIEFING_SCRIPT, script)
            putExtra(EXTRA_LANGUAGE_CODE, languageCode)
            putExtra(EXTRA_SPEECH_RATE, speechRate)
            putExtra(EXTRA_NAG_ENABLED, nagIfIncomplete)
            putExtra(EXTRA_NAG_INTERVAL_MINUTES, nagIntervalMinutes.coerceIn(5, 180))
        }

        val reqCode = TASK_BASE_REQUEST_CODE + (taskId and 0xFFFF)
        val pi = PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        scheduleAlarmInternal(context, triggerAtMillis, pi)

        if (persist) {
            saveTaskAlarmRecord(
                context = context,
                taskId = taskId,
                title = title,
                timeLabel = timeLabel,
                triggerAtMillis = triggerAtMillis,
                script = script,
                languageCode = languageCode,
                speechRate = speechRate,
                nagIfIncomplete = nagIfIncomplete,
                nagIntervalMinutes = nagIntervalMinutes,
            )
        }
        return true
    }

    fun cancelTaskCallAlert(context: Context, taskId: Int) {
        val am = context.getSystemService(AlarmManager::class.java)
        val taskIntent = Intent(context, SmartCardAlarmReceiver::class.java)
        val taskReq = TASK_BASE_REQUEST_CODE + (taskId and 0xFFFF)
        val taskPi = PendingIntent.getBroadcast(
            context,
            taskReq,
            taskIntent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (taskPi != null) {
            am?.cancel(taskPi)
        }

        cancelNagFollowUp(context, taskId)
        removeTaskAlarmRecord(context, taskId)
    }

    fun scheduleNagFollowUp(
        context: Context,
        taskId: Int,
        title: String,
        timeLabel: String,
        script: String,
        languageCode: String,
        speechRate: Float,
        intervalMinutes: Int,
    ) {
        if (taskId <= 0) return
        ensureNotificationChannel(context)
        val triggerAt = System.currentTimeMillis() + intervalMinutes.coerceIn(5, 180) * 60_000L
        val intent = Intent(context, SmartCardAlarmReceiver::class.java).apply {
            putExtra(EXTRA_ALERT_TYPE, TYPE_NAG_REMINDER)
            putExtra(EXTRA_TASK_ID, taskId)
            putExtra(EXTRA_TITLE, "$title (Follow-up)")
            putExtra(EXTRA_TIME_LABEL, timeLabel)
            putExtra(EXTRA_BRIEFING_SCRIPT, script)
            putExtra(EXTRA_LANGUAGE_CODE, languageCode)
            putExtra(EXTRA_SPEECH_RATE, speechRate)
            putExtra(EXTRA_NAG_ENABLED, false)
        }
        val reqCode = NAG_BASE_REQUEST_CODE + (taskId and 0xFFFF)
        val pi = PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        scheduleAlarmInternal(context, triggerAt, pi)
    }

    fun cancelNagFollowUp(context: Context, taskId: Int) {
        if (taskId <= 0) return
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = Intent(context, SmartCardAlarmReceiver::class.java)
        val reqCode = NAG_BASE_REQUEST_CODE + (taskId and 0xFFFF)
        val pi = PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pi != null) {
            am.cancel(pi)
        }
    }

    fun scheduleDailyBriefingCall(
        context: Context,
        enabled: Boolean,
        hour: Int,
        minute: Int,
        script: String,
        languageCode: String,
        speechRate: Float,
        persist: Boolean = true,
    ): Boolean {
        ensureNotificationChannel(context)
        val am = context.getSystemService(AlarmManager::class.java) ?: return false

        val safeHour = hour.coerceIn(0, 23)
        val safeMinute = minute.coerceIn(0, 59)
        val timeLabel = String.format(Locale.US, "%02d:%02d", safeHour, safeMinute)

        val intent = Intent(context, SmartCardAlarmReceiver::class.java).apply {
            putExtra(EXTRA_ALERT_TYPE, TYPE_DAILY_BRIEFING)
            putExtra(EXTRA_TASK_ID, -1)
            putExtra(EXTRA_TITLE, "Daily Voice Briefing")
            putExtra(EXTRA_TIME_LABEL, timeLabel)
            putExtra(EXTRA_BRIEFING_SCRIPT, script)
            putExtra(EXTRA_LANGUAGE_CODE, languageCode)
            putExtra(EXTRA_SPEECH_RATE, speechRate)
        }

        val pi = PendingIntent.getBroadcast(
            context,
            DAILY_BRIEFING_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        if (!enabled) {
            am.cancel(pi)
            if (persist) {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .remove(KEY_DAILY_BRIEFING)
                    .apply()
            }
            return true
        }

        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, safeHour)
            set(Calendar.MINUTE, safeMinute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis() + 5_000L) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }

        scheduleAlarmInternal(context, cal.timeInMillis, pi)

        if (persist) {
            val obj = JSONObject().apply {
                put("enabled", true)
                put("hour", safeHour)
                put("minute", safeMinute)
                put("script", script)
                put("languageCode", languageCode)
                put("speechRate", speechRate.toDouble())
            }
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_DAILY_BRIEFING, obj.toString())
                .apply()
        }
        return true
    }

    fun scheduleNextDayBriefingFromPrefs(context: Context) {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_DAILY_BRIEFING, null) ?: return
        try {
            val obj = JSONObject(raw)
            if (!obj.optBoolean("enabled", false)) return
            scheduleDailyBriefingCall(
                context = context,
                enabled = true,
                hour = obj.optInt("hour", 8),
                minute = obj.optInt("minute", 30),
                script = obj.optString("script", "Good morning! Your SmartCard AI daily briefing is ready."),
                languageCode = obj.optString("languageCode", "en-IN"),
                speechRate = obj.optDouble("speechRate", 1.0).toFloat(),
                persist = false,
            )
        } catch (e: Exception) {
            Log.w(TAG, "Failed to schedule next day briefing", e)
        }
    }

    fun scheduleSnooze(
        context: Context,
        taskId: Int,
        title: String,
        timeLabel: String,
        script: String,
        languageCode: String,
        speechRate: Float,
        snoozeMinutes: Int = 10,
    ) {
        ensureNotificationChannel(context)
        val triggerAt = System.currentTimeMillis() + snoozeMinutes.coerceIn(1, 60) * 60_000L
        val cleanTitle = if (title.endsWith("(Snoozed)")) title else "$title (Snoozed)"
        val intent = Intent(context, SmartCardAlarmReceiver::class.java).apply {
            putExtra(EXTRA_ALERT_TYPE, TYPE_EVENT_REMINDER)
            putExtra(EXTRA_TASK_ID, taskId)
            putExtra(EXTRA_TITLE, cleanTitle)
            putExtra(EXTRA_TIME_LABEL, timeLabel)
            putExtra(EXTRA_BRIEFING_SCRIPT, script)
            putExtra(EXTRA_LANGUAGE_CODE, languageCode)
            putExtra(EXTRA_SPEECH_RATE, speechRate)
            putExtra(EXTRA_NAG_ENABLED, false)
        }
        val reqCode = 950000 + ((System.currentTimeMillis() % 40_000L).toInt())
        val pi = PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        scheduleAlarmInternal(context, triggerAt, pi)
    }

    fun launchImmediateCallAlert(
        context: Context,
        alertType: String,
        title: String,
        timeLabel: String,
        script: String,
        languageCode: String,
        speechRate: Float,
        taskId: Int = -1,
    ) {
        val intent = Intent(context, SmartCardCallAlertActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(EXTRA_ALERT_TYPE, alertType)
            putExtra(EXTRA_TASK_ID, taskId)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_TIME_LABEL, timeLabel)
            putExtra(EXTRA_BRIEFING_SCRIPT, script)
            putExtra(EXTRA_LANGUAGE_CODE, languageCode)
            putExtra(EXTRA_SPEECH_RATE, speechRate)
        }
        context.startActivity(intent)
    }

    fun rescheduleAllPersisted(context: Context) {
        scheduleNextDayBriefingFromPrefs(context)

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_SCHEDULED_TASKS, null) ?: return
        val now = System.currentTimeMillis()
        try {
            val arr = JSONArray(raw)
            val kept = JSONArray()
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                val triggerAt = item.optLong("triggerAtMillis", 0L)
                if (triggerAt <= now + 5_000L) continue
                scheduleTaskCallAlert(
                    context = context,
                    taskId = item.optInt("taskId", -1),
                    title = item.optString("title", "Upcoming Reminder"),
                    timeLabel = item.optString("timeLabel", "Now"),
                    triggerAtMillis = triggerAt,
                    script = item.optString("script", ""),
                    languageCode = item.optString("languageCode", "en-IN"),
                    speechRate = item.optDouble("speechRate", 1.0).toFloat(),
                    nagIfIncomplete = item.optBoolean("nagIfIncomplete", false),
                    nagIntervalMinutes = item.optInt("nagIntervalMinutes", 15),
                    persist = false,
                )
                kept.put(item)
            }
            prefs.edit().putString(KEY_SCHEDULED_TASKS, kept.toString()).apply()
        } catch (e: Exception) {
            Log.w(TAG, "Failed to reschedule persisted call alerts", e)
        }
    }

    private fun saveTaskAlarmRecord(
        context: Context,
        taskId: Int,
        title: String,
        timeLabel: String,
        triggerAtMillis: Long,
        script: String,
        languageCode: String,
        speechRate: Float,
        nagIfIncomplete: Boolean,
        nagIntervalMinutes: Int,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val next = JSONArray()
        try {
            val existing = JSONArray(prefs.getString(KEY_SCHEDULED_TASKS, "[]"))
            for (i in 0 until existing.length()) {
                val item = existing.optJSONObject(i) ?: continue
                if (item.optInt("taskId", -1) == taskId) continue
                if (item.optLong("triggerAtMillis", 0L) <= now) continue
                next.put(item)
            }
        } catch (_: Exception) {
        }
        next.put(
            JSONObject().apply {
                put("taskId", taskId)
                put("title", title)
                put("timeLabel", timeLabel)
                put("triggerAtMillis", triggerAtMillis)
                put("script", script)
                put("languageCode", languageCode)
                put("speechRate", speechRate.toDouble())
                put("nagIfIncomplete", nagIfIncomplete)
                put("nagIntervalMinutes", nagIntervalMinutes)
            },
        )
        prefs.edit().putString(KEY_SCHEDULED_TASKS, next.toString()).apply()
    }

    private fun removeTaskAlarmRecord(context: Context, taskId: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_SCHEDULED_TASKS, null) ?: return
        try {
            val existing = JSONArray(raw)
            val next = JSONArray()
            for (i in 0 until existing.length()) {
                val item = existing.optJSONObject(i) ?: continue
                if (item.optInt("taskId", -1) != taskId) {
                    next.put(item)
                }
            }
            prefs.edit().putString(KEY_SCHEDULED_TASKS, next.toString()).apply()
        } catch (_: Exception) {
        }
    }

    private fun scheduleAlarmInternal(
        context: Context,
        triggerAtMillis: Long,
        pendingIntent: PendingIntent,
    ) {
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return
        try {
            if (canScheduleExactAlarms(context)) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            } else {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            }
        } catch (e: SecurityException) {
            Log.w(TAG, "Exact alarm permission unavailable; falling back to inexact allow-while-idle", e)
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAtMillis,
                pendingIntent,
            )
        }
    }
}
