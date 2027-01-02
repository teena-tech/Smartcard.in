package com.antz_media_solutions.SmartCards.reminder

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.antz_media_solutions.SmartCards.MainActivity
import com.antz_media_solutions.SmartCards.R
import java.util.Locale
import java.util.UUID

private const val TAG = "SmartCardCallAlertAct"

/**
 * Full-screen incoming call-style reminder & daily voice briefing Activity
 * styled strictly in SmartCard's dark crimson brand aesthetic (`#E50000` / deep crimson-black).
 *
 * Pre-answer: wakes lock screen, plays default ringtone + vibration waveform, pulsing SmartCard orb,
 * and 3 call action buttons (Dismiss, Snooze 10m, Answer).
 * Post-answer: stops ringing/vibration, speaks the localized script via Android TextToSpeech in
 * the user's selected Indian language & speech rate, and shows a scrollable Live Voice Briefing card
 * with Replay + Open SmartCard buttons.
 */
class SmartCardCallAlertActivity : Activity() {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var ringtone: Ringtone? = null
    private var vibrator: Vibrator? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSpeakAfterInit = false
    private var pulseAnimator: AnimatorSet? = null

    private var alertType: String = SmartCardReminderScheduler.TYPE_EVENT_REMINDER
    private var taskId: Int = -1
    private var alertTitle: String = "Upcoming Reminder"
    private var timeLabel: String = "Now"
    private var script: String = "SmartCard AI reminder."
    private var languageCode: String = "en-IN"
    private var speechRate: Float = 1.0f
    private var answered: Boolean = false

    private lateinit var subtitleView: TextView
    private lateinit var pulseRingView: View
    private lateinit var briefingCard: LinearLayout
    private lateinit var briefingStatusView: TextView
    private lateinit var preAnswerActions: LinearLayout
    private lateinit var postAnswerActions: LinearLayout

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        configureLockScreenWindow()

        alertType = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_ALERT_TYPE)
            ?: SmartCardReminderScheduler.TYPE_EVENT_REMINDER
        taskId = intent.getIntExtra(SmartCardReminderScheduler.EXTRA_TASK_ID, -1)
        alertTitle = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_TITLE) ?: "Upcoming Reminder"
        timeLabel = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_TIME_LABEL) ?: "Now"
        script = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_BRIEFING_SCRIPT)
            ?: "SmartCard AI reminder for $alertTitle."
        languageCode = intent.getStringExtra(SmartCardReminderScheduler.EXTRA_LANGUAGE_CODE) ?: "en-IN"
        speechRate = intent.getFloatExtra(SmartCardReminderScheduler.EXTRA_SPEECH_RATE, 1.0f)
            .coerceIn(0.6f, 1.8f)

        initTts()
        setContentView(buildSmartCardCallUi())
        startPulseAnimation()
        startRinging()
    }

    private fun configureLockScreenWindow() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = Color.parseColor("#0D0609")
        window.navigationBarColor = Color.parseColor("#090406")
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics,
        ).toInt()
    }

    private fun nativeLanguageLabel(code: String): String {
        return when (code.lowercase(Locale.US)) {
            "ta-in" -> "தமிழ்"
            "ml-in" -> "മലയാളം"
            "hi-in" -> "हिन्दी"
            "te-in" -> "తెలుగు"
            "kn-in" -> "ಕನ್ನಡ"
            "bn-in" -> "বাংলা"
            "mr-in" -> "मराठी"
            "gu-in" -> "ગુજરાતી"
            "pa-in" -> "ਪੰਜਾਬੀ"
            else -> "English"
        }
    }

    private fun buildSmartCardCallUi(): View {
        val langLabel = nativeLanguageLabel(languageCode)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(48), dp(24), dp(36))
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(
                    Color.parseColor("#0F060A"),
                    Color.parseColor("#3B0611"),
                    Color.parseColor("#180408"),
                    Color.parseColor("#090406"),
                ),
            )
        }

        // 1. Top Caller Identity Badge & Event Title
        val headerBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            )
        }

        val badgeText = when (alertType) {
            SmartCardReminderScheduler.TYPE_DAILY_BRIEFING ->
                "SMARTCARD AI  •  DAILY BRIEFING  •  $langLabel"
            SmartCardReminderScheduler.TYPE_NAG_REMINDER ->
                "SMARTCARD AI  •  FOLLOW-UP  •  $langLabel"
            else ->
                "SMARTCARD AI  •  CALL ALERT  •  $langLabel"
        }

        val badgeView = TextView(this).apply {
            text = badgeText
            setTextColor(Color.parseColor("#FFE4E6"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            letterSpacing = 0.06f
            setPadding(dp(14), dp(6), dp(14), dp(6))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(999).toFloat()
                setColor(Color.parseColor("#4DE50000"))
                setStroke(dp(1), Color.parseColor("#99FF5252"))
            }
        }
        headerBox.addView(badgeView)

        val titleView = TextView(this).apply {
            text = alertTitle
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 26f)
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                topMargin = dp(20)
            }
        }
        headerBox.addView(titleView)

        subtitleView = TextView(this).apply {
            text = "Scheduled for $timeLabel • Incoming voice briefing"
            setTextColor(Color.parseColor("#D1D5DB"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                topMargin = dp(8)
            }
        }
        headerBox.addView(subtitleView)
        root.addView(headerBox)

        // 2. Center Pulsing SmartCard Orb + Scrollable Live Voice Briefing Card
        val centerBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            )
        }

        val orbContainer = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(188), dp(188))
        }

        pulseRingView = View(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(164), dp(164), Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#38E50000"))
                setStroke(dp(2), Color.parseColor("#88FF5252"))
            }
        }
        orbContainer.addView(pulseRingView)

        val orbCore = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(dp(120), dp(120), Gravity.CENTER)
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.parseColor("#E50000"), Color.parseColor("#990000")),
            ).apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(3), Color.parseColor("#66FFFFFF"))
            }
            elevation = dp(10).toFloat()
        }

        val logoImage = ImageView(this).apply {
            setImageResource(R.mipmap.launcher_icon)
            scaleType = ImageView.ScaleType.FIT_CENTER
            layoutParams = FrameLayout.LayoutParams(dp(64), dp(64), Gravity.CENTER)
        }
        orbCore.addView(logoImage)
        orbContainer.addView(orbCore)
        centerBox.addView(orbContainer)

        // Scrollable Live Voice Briefing Card (visible after Answer)
        briefingCard = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
            setPadding(dp(18), dp(16), dp(18), dp(16))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(18).toFloat()
                setColor(Color.parseColor("#CC1A0C12"))
                setStroke(dp(1), Color.parseColor("#77E50000"))
            }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(190),
            ).apply {
                topMargin = dp(20)
            }
        }

        briefingStatusView = TextView(this).apply {
            text = "LIVE VOICE BRIEFING ($langLabel)"
            setTextColor(Color.parseColor("#FF8A80"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            letterSpacing = 0.05f
        }
        briefingCard.addView(briefingStatusView)

        val scrollView = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            ).apply {
                topMargin = dp(10)
            }
        }

        val scriptView = TextView(this).apply {
            text = script
            setTextColor(Color.parseColor("#F9FAFB"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15.5f)
            setLineSpacing(dp(4).toFloat(), 1.0f)
        }
        scrollView.addView(scriptView)
        briefingCard.addView(scrollView)
        centerBox.addView(briefingCard)
        root.addView(centerBox)

        // 3. Pre-Answer 3 Call Buttons: Dismiss (Red) | Snooze 10m (Amber/Slate) | Answer (Emerald)
        preAnswerActions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                bottomMargin = dp(10)
            }
        }

        preAnswerActions.addView(
            buildCircleCallButton(
                label = "Dismiss",
                symbol = "✕",
                bgColor = Color.parseColor("#EF4444"),
                sizeDp = 64,
                onClick = { handleDismiss() },
            ),
        )
        preAnswerActions.addView(
            buildCircleCallButton(
                label = "Snooze 10m",
                symbol = "⏰",
                bgColor = Color.parseColor("#D97706"),
                sizeDp = 60,
                onClick = { handleSnooze() },
            ),
        )
        preAnswerActions.addView(
            buildCircleCallButton(
                label = "Answer",
                symbol = "✓",
                bgColor = Color.parseColor("#10B981"),
                sizeDp = 74,
                onClick = { handleAnswer() },
            ),
        )
        root.addView(preAnswerActions)

        // 4. Post-Answer Actions: Replay | Open SmartCard
        postAnswerActions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                bottomMargin = dp(10)
            }
        }

        val replayBtn = TextView(this).apply {
            text = "↻  Replay"
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            setPadding(dp(14), dp(14), dp(14), dp(14))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(14).toFloat()
                setColor(Color.parseColor("#2A1A22"))
                setStroke(dp(1), Color.parseColor("#66FFFFFF"))
            }
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginEnd = dp(10)
            }
            setOnClickListener { speakScript() }
        }

        val openAppBtn = TextView(this).apply {
            text = "Open SmartCard"
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
            setPadding(dp(14), dp(14), dp(14), dp(14))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(14).toFloat()
                setColor(Color.parseColor("#E50000"))
            }
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1.35f)
            setOnClickListener { handleOpenSmartCard() }
        }

        postAnswerActions.addView(replayBtn)
        postAnswerActions.addView(openAppBtn)
        root.addView(postAnswerActions)

        return root
    }

    private fun buildCircleCallButton(
        label: String,
        symbol: String,
        bgColor: Int,
        sizeDp: Int,
        onClick: () -> Unit,
    ): LinearLayout {
        val wrapper = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }

        val circle = TextView(this).apply {
            text = symbol
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, if (sizeDp >= 70) 26f else 22f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(dp(sizeDp), dp(sizeDp))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(bgColor)
            }
            elevation = dp(6).toFloat()
            setOnClickListener { onClick() }
        }

        val caption = TextView(this).apply {
            text = label
            setTextColor(Color.parseColor("#E5E7EB"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                topMargin = dp(8)
            }
        }

        wrapper.addView(circle)
        wrapper.addView(caption)
        return wrapper
    }

    private fun startPulseAnimation() {
        val scaleX = ObjectAnimator.ofFloat(pulseRingView, View.SCALE_X, 1.0f, 1.24f).apply {
            duration = 950L
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
            interpolator = AccelerateDecelerateInterpolator()
        }
        val scaleY = ObjectAnimator.ofFloat(pulseRingView, View.SCALE_Y, 1.0f, 1.24f).apply {
            duration = 950L
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
            interpolator = AccelerateDecelerateInterpolator()
        }
        val alpha = ObjectAnimator.ofFloat(pulseRingView, View.ALPHA, 0.9f, 0.3f).apply {
            duration = 950L
            repeatCount = ValueAnimator.INFINITE
            repeatMode = ValueAnimator.REVERSE
        }
        pulseAnimator = AnimatorSet().apply {
            playTogether(scaleX, scaleY, alpha)
            start()
        }
    }

    private fun initTts() {
        tts = TextToSpeech(applicationContext) { status ->
            if (status == TextToSpeech.SUCCESS) {
                ttsReady = true
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {
                        mainHandler.post {
                            subtitleView.text = "Speaking voice briefing…"
                            briefingStatusView.text =
                                "SPEAKING (${nativeLanguageLabel(languageCode)})…"
                        }
                    }

                    override fun onDone(utteranceId: String?) {
                        mainHandler.post {
                            subtitleView.text = "Briefing complete"
                            briefingStatusView.text =
                                "LIVE VOICE BRIEFING (${nativeLanguageLabel(languageCode)})"
                        }
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        mainHandler.post {
                            subtitleView.text = "Briefing ready"
                        }
                    }
                })
                if (pendingSpeakAfterInit && answered) {
                    pendingSpeakAfterInit = false
                    speakScript()
                }
            } else {
                Log.w(TAG, "Android TextToSpeech init failed (status=$status)")
            }
        }
    }

    private fun speakScript() {
        if (!ttsReady) {
            pendingSpeakAfterInit = true
            return
        }
        val engine = tts ?: return
        val targetLocale = Locale.forLanguageTag(languageCode)
        val avail = engine.setLanguage(targetLocale)
        if (avail == TextToSpeech.LANG_MISSING_DATA || avail == TextToSpeech.LANG_NOT_SUPPORTED) {
            engine.setLanguage(Locale.forLanguageTag("en-IN"))
        }
        engine.setSpeechRate(speechRate)
        engine.speak(script, TextToSpeech.QUEUE_FLUSH, null, UUID.randomUUID().toString())
    }

    private fun handleAnswer() {
        answered = true
        stopRinging()
        clearAlertNotifications()
        if (taskId > 0) {
            SmartCardReminderScheduler.cancelNagFollowUp(this, taskId)
        }
        preAnswerActions.visibility = View.GONE
        briefingCard.visibility = View.VISIBLE
        postAnswerActions.visibility = View.VISIBLE
        subtitleView.text = "Speaking voice briefing…"
        speakScript()
    }

    private fun handleSnooze() {
        stopRinging()
        stopTts()
        clearAlertNotifications()
        if (taskId > 0) {
            SmartCardReminderScheduler.cancelNagFollowUp(this, taskId)
        }
        SmartCardReminderScheduler.scheduleSnooze(
            context = this,
            taskId = taskId,
            title = alertTitle,
            timeLabel = timeLabel,
            script = script,
            languageCode = languageCode,
            speechRate = speechRate,
            snoozeMinutes = 10,
        )
        finish()
    }

    private fun handleDismiss() {
        stopRinging()
        stopTts()
        clearAlertNotifications()
        if (taskId > 0) {
            SmartCardReminderScheduler.cancelNagFollowUp(this, taskId)
        }
        finish()
    }

    private fun handleOpenSmartCard() {
        stopRinging()
        stopTts()
        clearAlertNotifications()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                getSystemService(KeyguardManager::class.java)?.requestDismissKeyguard(this, null)
            } catch (_: Exception) {
            }
        }
        startActivity(
            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            },
        )
        finish()
    }

    private fun startRinging() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ringtone = RingtoneManager.getRingtone(applicationContext, uri)?.also { it.play() }
        } catch (e: Exception) {
            Log.w(TAG, "Unable to play ringtone", e)
        }

        try {
            vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                getSystemService(VibratorManager::class.java)?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(VIBRATOR_SERVICE) as? Vibrator
            }
            val pattern = longArrayOf(0, 600, 700)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                vibrator?.vibrate(pattern, 0)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Unable to vibrate for call alert", e)
        }
    }

    private fun stopRinging() {
        try {
            ringtone?.stop()
            ringtone = null
            vibrator?.cancel()
        } catch (_: Exception) {
        }
    }

    private fun stopTts() {
        try {
            tts?.stop()
        } catch (_: Exception) {
        }
    }

    private fun clearAlertNotifications() {
        try {
            getSystemService(NotificationManager::class.java)?.cancelAll()
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        pulseAnimator?.cancel()
        stopRinging()
        try {
            tts?.stop()
            tts?.shutdown()
            tts = null
        } catch (_: Exception) {
        }
        super.onDestroy()
    }
}
