package com.antz_media_solutions.SmartCards.reminder

import android.Manifest
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.antz_media_solutions.SmartCards.R

class SmartCardAlarmReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        SmartCardReminderScheduler.ensureNotificationChannel(context)

        val alertType = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_ALERT_TYPE)
            ?: SmartCardReminderScheduler.TYPE_EVENT_REMINDER
        val taskId = intent.getIntExtra(SmartCardReminderScheduler.EXTRA_TASK_ID, -1)
        val title = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_TITLE) ?: "Upcoming Task"
        val timeLabel = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_TIME_LABEL) ?: "Now"
        val script = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_BRIEFING_SCRIPT)
            ?: "SmartCard AI reminder for $title."
        val langCode = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_LANGUAGE_CODE) ?: "en-IN"
        val speechRate = intent.getFloatExtra(SmartCardReminderScheduler.EXTRA_SPEECH_RATE, 1.0f)
        val nagEnabled = intent.getBooleanExtra(SmartCardReminderScheduler.EXTRA_NAG_ENABLED, false)
        val nagInterval = intent.getIntExtra(SmartCardReminderScheduler.EXTRA_NAG_INTERVAL_MINUTES, 15)

        // Automatically re-arm tomorrow's Daily Voice Briefing.
        if (alertType == SmartCardReminderScheduler.TYPE_DAILY_BRIEFING) {
            SmartCardReminderScheduler.scheduleNextDayBriefingFromPrefs(context)
        }

        // Schedule follow-up nag call alert if enabled and not yet acknowledged.
        if (nagEnabled && alertType == SmartCardReminderScheduler.TYPE_EVENT_REMINDER && taskId > 0) {
            SmartCardReminderScheduler.scheduleNagFollowUp(
                context = context,
                taskId = taskId,
                title = title,
                timeLabel = timeLabel,
                script = script,
                languageCode = langCode,
                speechRate = speechRate,
                intervalMinutes = nagInterval,
            )
        }

        val callIntent = Intent(context, SmartCardCallAlertActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(SmartCardReminderScheduler.EXTRA_ALERT_TYPE, alertType)
            putExtra(SmartCardReminderScheduler.EXTRA_TASK_ID, taskId)
            putExtra(SmartCardReminderScheduler.EXTRA_TITLE, title)
            putExtra(SmartCardReminderScheduler.EXTRA_TIME_LABEL, timeLabel)
            putExtra(SmartCardReminderScheduler.EXTRA_BRIEFING_SCRIPT, script)
            putExtra(SmartCardReminderScheduler.EXTRA_LANGUAGE_CODE, langCode)
            putExtra(SmartCardReminderScheduler.EXTRA_SPEECH_RATE, speechRate)
        }

        val reqCode = (title.hashCode() and 0x7FFF) + 120
        val fullScreenPendingIntent = PendingIntent.getActivity(
            context,
            reqCode,
            callIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notificationId = (title.hashCode() and 0x7FFF) + 600
        val subtitle = when (alertType) {
            SmartCardReminderScheduler.TYPE_DAILY_BRIEFING ->
                "Incoming Daily Voice Briefing • $timeLabel"
            SmartCardReminderScheduler.TYPE_NAG_REMINDER ->
                "Follow-up Reminder • Still Pending"
            else ->
                "Incoming SmartCard AI Call Alert • $timeLabel"
        }

        val notification = NotificationCompat.Builder(context, SmartCardReminderScheduler.CHANNEL_CALL_ALERTS)
            .setSmallIcon(R.mipmap.launcher_icon)
            .setContentTitle(title)
            .setContentText(subtitle)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setOngoing(true)
            .setContentIntent(fullScreenPendingIntent)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .build()

        val canNotify = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

        if (canNotify) {
            val nm = context.getSystemService(NotificationManager::class.java)
            nm?.notify(notificationId, notification)
        }
    }
}
