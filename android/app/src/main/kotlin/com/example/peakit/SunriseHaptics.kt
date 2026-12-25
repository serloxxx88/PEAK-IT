package com.example.peakit

import android.annotation.TargetApi
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.util.Log
import kotlin.math.roundToInt

/** One non-repeating effect. Flutter supplies times relative to the current frame. */
internal class SunriseHaptics(private val context: Context) {
    private val motor by lazy {
        if (Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            context.getSystemService(Vibrator::class.java)
        }
    }
    private var playingUntil = 0L

    private data class Pulse(val start: Long, val peak: Long, val end: Long, val strength: Float) {
        // Give the last impact time to develop without moving any visual cue.
        val sustain = if (strength == 1f) (end - peak) / 3 else 0L
        val release = end - peak - sustain
    }

    @Suppress("DEPRECATION")
    fun play(schedule: List<Map<String, Int>>) {
        val vibrator = motor ?: return
        if (!vibrator.hasVibrator()) return
        val pulses = schedule.map {
            Pulse(
                it.getValue("start").toLong(), it.getValue("peak").toLong(),
                it.getValue("end").toLong(), it.getValue("strength") / 100f
            )
        }
        // No audio playback, ringer-mode changes or DND overrides.
        val feedback = mediaRestricted()
        if (Build.VERSION.SDK_INT < 33 && Settings.System.getInt(
                context.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1
            ) == 0) return

        if (Build.VERSION.SDK_INT >= 26) {
            try {
                vibrate(vibrator, effectFor(vibrator, pulses), feedback)
            } catch (e: RuntimeException) {
                if (e is SecurityException) throw e
                Log.w("SunriseHaptics", "Falling back to timed pulses", e)
                vibrate(vibrator, VibrationEffect.createWaveform(timings(pulses), -1), feedback)
            }
        } else {
            vibrator.vibrate(timings(pulses), -1, audioAttributes(feedback))
        }
        playingUntil = SystemClock.uptimeMillis() + pulses.last().end
    }

    // When DND filters media, use foreground confirmation feedback for the
    // user's sign-in or preview action. Android still enforces haptic settings.
    private fun mediaRestricted(): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return false
        return try {
            when (manager.currentInterruptionFilter) {
                NotificationManager.INTERRUPTION_FILTER_NONE -> true
                NotificationManager.INTERRUPTION_FILTER_PRIORITY ->
                    Build.VERSION.SDK_INT < 30 ||
                        (manager.consolidatedNotificationPolicy.priorityCategories and
                            NotificationManager.Policy.PRIORITY_CATEGORY_MEDIA) == 0
                else -> false
            }
        } catch (_: SecurityException) {
            // Some devices restrict reading the policy. No DND access is required.
            true
        }
    }

    private fun audioAttributes(feedback: Boolean) = AudioAttributes.Builder()
        .setUsage(if (feedback) AudioAttributes.USAGE_ASSISTANCE_SONIFICATION else AudioAttributes.USAGE_MEDIA)
        .build()

    @TargetApi(26)
    @Suppress("DEPRECATION")
    private fun vibrate(vibrator: Vibrator, effect: VibrationEffect, feedback: Boolean) {
        if (Build.VERSION.SDK_INT >= 33) {
            val usage = if (feedback) VibrationAttributes.USAGE_TOUCH else VibrationAttributes.USAGE_MEDIA
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(usage))
        } else {
            vibrator.vibrate(effect, audioAttributes(feedback))
        }
    }

    fun stop() {
        if (SystemClock.uptimeMillis() < playingUntil) runCatching { motor?.cancel() }
        playingUntil = 0
    }

    @TargetApi(26)
    private fun effectFor(vibrator: Vibrator, pulses: List<Pulse>): VibrationEffect {
        if (Build.VERSION.SDK_INT >= 36 && vibrator.areEnvelopeEffectsSupported()) {
            val info = vibrator.envelopeEffectInfo
            val allowed = info.minControlPointDurationMillis..info.maxControlPointDurationMillis
            val envelope = VibrationEffect.BasicEnvelopeBuilder().setInitialSharpness(.18f)
            var cursor = 0L
            for (p in pulses) {
                val gap = p.start - cursor
                if ((gap > 0 && gap !in allowed) || p.peak - p.start !in allowed ||
                    (p.sustain > 0 && p.sustain !in allowed) || p.release !in allowed) {
                    break
                }
                // A lower sharpness makes the strong final strokes feel deeper.
                val sharpness = .20f - .12f * p.strength
                if (gap > 0) envelope.addControlPoint(0f, sharpness, gap)
                envelope.addControlPoint(p.strength, sharpness, p.peak - p.start)
                if (p.sustain > 0) envelope.addControlPoint(p.strength, sharpness, p.sustain)
                envelope.addControlPoint(0f, sharpness, p.release)
                cursor = p.end
            }
            // Android splits long envelopes at the device's segment limit.
            if (cursor == pulses.last().end) return envelope.build()
        }
        if (vibrator.hasAmplitudeControl()) return waveform(pulses)

        // If a motor supports THUD, scale individual impacts and account for
        // their actual duration so that the gaps cannot accumulate drift.
        if (Build.VERSION.SDK_INT >= 31) {
            val thud = VibrationEffect.Composition.PRIMITIVE_THUD
            val duration = vibrator.getPrimitiveDurations(thud).first()
            if (duration in 1..pulses.last().end - pulses.last().peak &&
                pulses.zipWithNext().all { (a, b) -> b.peak - a.peak >= duration }) {
                val composition = VibrationEffect.startComposition()
                var cursor = 0L
                for (p in pulses) {
                    composition.addPrimitive(thud, p.strength, (p.peak - cursor).toInt())
                    cursor = p.peak + duration
                }
                return composition.compose()
            }
        }
        return VibrationEffect.createWaveform(timings(pulses), -1)
    }

    // Motors with only on/off control convey strength through pulse width.
    private fun timings(pulses: List<Pulse>): LongArray {
        var cursor = 0L
        return LongArray(2 * pulses.size) { i ->
            val p = pulses[i / 2]
            val next = if (i % 2 == 0) p.start else p.end
            val delta = next - cursor
            cursor = next
            delta
        }
    }

    @TargetApi(26)
    private fun waveform(pulses: List<Pulse>): VibrationEffect {
        val delays = mutableListOf<Long>()
        val amplitudes = mutableListOf<Int>()
        fun ramp(duration: Long, from: Float, to: Float) {
            val count = (duration / 12).toInt().coerceAtLeast(1)
            for (i in 0 until count) {
                val t = if (from == 0f) (i + .5f) / count else i.toFloat() / count
                delays.add(duration * (i + 1) / count - duration * i / count)
                amplitudes.add((255 * (from + (to - from) * t)).roundToInt())
            }
        }
        var cursor = 0L
        for (p in pulses) {
            if (p.start > cursor) {
                delays.add(p.start - cursor)
                amplitudes.add(0)
            }
            ramp(p.peak - p.start, 0f, p.strength)
            if (p.sustain > 0) {
                delays.add(p.sustain)
                amplitudes.add(255)
            }
            ramp(p.release, p.strength, 0f)
            cursor = p.end
        }
        return VibrationEffect.createWaveform(delays.toLongArray(), amplitudes.toIntArray(), -1)
    }
}
