package com.example.peakit

import android.annotation.TargetApi
import android.app.Activity
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.HapticFeedbackConstants
import kotlin.math.min
import org.json.JSONArray

internal data class BenchCue(val kind: String, val at: Int, val peak: Int, val ms: Int, val percent: Int) {
    // Linear control. The hard ceiling for the tremor is 127/255.
    val amplitude: Int get() = (percent * 255 / 100).coerceIn(1, if (kind == "shake") 127 else 255)
    val attack: Int get() = (peak - at).coerceIn(1, ms - 3)
    val plateau: Int get() = if (kind == "impact") 14 else min(7, (ms - attack) / 2)
    val decay: Int get() = ms - attack - plateau
    val times: LongArray get() = longArrayOf(attack.toLong(), plateau.toLong(),
        (decay * 2 / 3).toLong(), (decay - decay * 2 / 3).toLong())
    val levels: IntArray get() = intArrayOf(amplitude * 53 / 100, amplitude, amplitude * 64 / 100, amplitude * 23 / 100)
}

// Called from the main looper with the current media position, never wall-clock time.
internal class BenchCues(private val cues: List<BenchCue>) {
    private var next = 0
    val pending get() = next < cues.size
    fun poll(ms: Int): BenchCue? {
        var current: BenchCue? = null
        while (pending && cues[next].at <= ms) current = cues[next++]
        // Never replay the backlog of a stalled decoder. Trim the last tremor to the release.
        val cue = current ?: return null
        if (ms - cue.at > if (cue.kind == "impact") 55 else 24) return null
        if (cue.kind != "shake") return cue
        val len = min(cue.ms, 2205 - ms)
        return if (len >= 10) cue.copy(at = ms, ms = len) else null
    }

    companion object {
        fun read(data: JSONArray) = BenchCues(List(data.length()) { i ->
            val t = data.getJSONObject(i)
            BenchCue(t.getString("kind"), t.getInt("at"), t.getInt("peak"),
                t.getInt("ms"), t.getInt("percent")).also { p ->
                require(p.ms in 10..64 && p.at >= 0 && p.peak in p.at until p.at+p.ms &&
                    p.percent in 1..when (p.kind) {
                        "impact" -> 100
                        "lockout", "shake" -> 50
                        else -> 0
                    })
            }
        })
    }
}

@Suppress("DEPRECATION")
internal class BenchHaptics(private val activity: Activity) {
    private val motor by lazy {
        if (Build.VERSION.SDK_INT >= 31) activity.getSystemService(VibratorManager::class.java)?.defaultVibrator
        else activity.getSystemService(Vibrator::class.java)
    }
    private var oursUntil = 0L
    private fun allowed() = activity.hasWindowFocus() && activity.window.decorView.isHapticFeedbackEnabled &&
        (Build.VERSION.SDK_INT >= 33 || Settings.System.getInt(activity.contentResolver,
            Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) != 0)

    fun play(cue: BenchCue) {
        runCatching {
            val v = motor ?: return
            if (!allowed() || !v.hasVibrator()) return
            if (Build.VERSION.SDK_INT >= 26 && v.hasAmplitudeControl()) {
                send(v, VibrationEffect.createWaveform(cue.times, cue.levels, -1), cue.ms)
            } else if (Build.VERSION.SDK_INT >= 31 && scaledPrimitive(v, cue)) {
                return
            } else if (cue.kind != "shake") {
                val id = when {
                    cue.kind == "lockout" -> HapticFeedbackConstants.CLOCK_TICK
                    Build.VERSION.SDK_INT >= 30 -> HapticFeedbackConstants.CONFIRM
                    else -> HapticFeedbackConstants.VIRTUAL_KEY
                }
                activity.window.decorView.performHapticFeedback(id)
            }
        }
    }

    @TargetApi(31)
    private fun scaledPrimitive(v: Vibrator, p: BenchCue): Boolean {
        val id = when (p.kind) {
            "shake" -> VibrationEffect.Composition.PRIMITIVE_TICK
            "impact" -> VibrationEffect.Composition.PRIMITIVE_THUD
            else -> VibrationEffect.Composition.PRIMITIVE_CLICK
        }
        if (v.arePrimitivesSupported(id).firstOrNull() != true) return false
        val length = v.getPrimitiveDurations(id).firstOrNull() ?: return false
        if (length <= 0 || p.kind == "shake" && length > min(70, 2205 - p.at)) return false
        send(v, VibrationEffect.startComposition().addPrimitive(id, p.percent / 100f).compose(), length)
        return true
    }

    @TargetApi(26)
    private fun send(v: Vibrator, effect: VibrationEffect, ms: Int) {
        if (Build.VERSION.SDK_INT >= 33) {
            v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        } else {
            v.vibrate(effect, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build())
        }
        oursUntil = android.os.SystemClock.uptimeMillis() + ms
    }

    fun stop() {
        if (android.os.SystemClock.uptimeMillis() < oursUntil) runCatching { motor?.cancel() }
        oursUntil = 0
    }
}
