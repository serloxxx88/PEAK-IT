package com.example.peakit

import android.annotation.TargetApi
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

/** A single non-repeating effect, cued by Flutter 900 ms into the sunrise. */
internal class SunriseHaptics(private val context: Context) {
    private val motor by lazy {
        if (Build.VERSION.SDK_INT >= 31) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            context.getSystemService(Vibrator::class.java)
        }
    }
    private var playingUntil = 0L

    @Suppress("DEPRECATION")
    fun play() {
        val vibrator = motor ?: return
        if (!vibrator.hasVibrator()) return
        // On older versions keep the existing system opt-out.
        if (Build.VERSION.SDK_INT < 33 && Settings.System.getInt(
                context.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1
            ) == 0) return

        if (Build.VERSION.SDK_INT >= 26) {
            try {
                vibrate(vibrator, effectFor(vibrator))
            } catch (e: RuntimeException) {
                if (e is SecurityException) throw e
                // Some drivers report effects they cannot actually construct or play.
                Log.w("SunriseHaptics", "Falling back to timed pulses", e)
                vibrate(vibrator, VibrationEffect.createWaveform(pulses, -1))
            }
        } else {
            vibrator.vibrate(pulses, -1, mediaAudio)
        }
        playingUntil = SystemClock.uptimeMillis() + curve.last().at
    }

    @TargetApi(26)
    @Suppress("DEPRECATION")
    private fun vibrate(vibrator: Vibrator, effect: VibrationEffect) {
        // The effect follows an animation. One UI has separate sliders for
        // media and system touch feedback, which can be completely muted.
        if (Build.VERSION.SDK_INT >= 33) {
            vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA))
        } else {
            vibrator.vibrate(effect, mediaAudio)
        }
    }

    fun stop() {
        if (SystemClock.uptimeMillis() < playingUntil) runCatching { motor?.cancel() }
        playingUntil = 0
    }

    @TargetApi(26)
    private fun effectFor(vibrator: Vibrator): VibrationEffect {
        if (Build.VERSION.SDK_INT >= 36 && vibrator.areEnvelopeEffectsSupported()) {
            val info = vibrator.envelopeEffectInfo
            val allowed = info.minControlPointDurationMillis..info.maxControlPointDurationMillis
            if (curve.size - 1 <= info.maxSize && curve.zipWithNext().all { (a, b) -> b.at - a.at in allowed }) {
                val envelope = VibrationEffect.BasicEnvelopeBuilder().setInitialSharpness(curve.first().sharpness)
                curve.zipWithNext { a, b ->
                    envelope.addControlPoint(b.intensity, b.sharpness, b.at - a.at)
                }
                return envelope.build()
            }
        }
        if (vibrator.hasAmplitudeControl()) return waveform()

        // On binary motors a continuous amplitude ramp would run at full power.
        if (Build.VERSION.SDK_INT >= 31) {
            val rise = VibrationEffect.Composition.PRIMITIVE_SLOW_RISE
            val thud = VibrationEffect.Composition.PRIMITIVE_THUD
            val (riseMs, thudMs) = vibrator.getPrimitiveDurations(rise, thud)
            if (riseMs in 1..230 && thudMs in 1..300) {
                return VibrationEffect.startComposition()
                    .addPrimitive(rise, .65f, 230 - riseMs)
                    .addPrimitive(rise, 1f, 378 - riseMs)
                    .addPrimitive(thud, 1f)
                    .addPrimitive(thud, .35f, 402 - thudMs)
                    .compose()
            }
        }
        return VibrationEffect.createWaveform(pulses, -1)
    }

    @TargetApi(26)
    private fun waveform(): VibrationEffect {
        val delays = mutableListOf<Long>()
        val amplitudes = mutableListOf<Int>()
        curve.zipWithNext { a, b ->
            val duration = b.at - a.at
            val count = (duration / 16).toInt().coerceAtLeast(1)
            for (i in 0 until count) {
                val t = (i + .5f) / count
                val gain = a.intensity + (b.intensity - a.intensity) * t
                delays.add(duration * (i + 1) / count - duration * i / count)
                amplitudes.add((255 * gain).roundToInt())
            }
        }
        return VibrationEffect.createWaveform(delays.toLongArray(), amplitudes.toIntArray(), -1)
    }

    private data class Point(val at: Long, val intensity: Float, val sharpness: Float)

    private companion object {
        val mediaAudio by lazy {
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build()
        }

        // Relative time, intensity and sharpness. Broad, low-frequency swells
        // at the summit (1130 ms), solar disk (1508 ms) and reflection (1910 ms).
        val curve = listOf(
            Point(0, 0f, .07f),
            Point(95, .18f, .08f),
            Point(230, .60f, .14f),
            Point(275, .47f, .10f),
            Point(350, 0f, .05f),
            Point(390, 0f, .05f),
            Point(480, .27f, .08f),
            Point(565, .79f, .13f),
            Point(608, 1f, .17f),
            Point(670, .86f, .13f),
            Point(765, .31f, .07f),
            Point(855, 0f, .04f),
            Point(920, 0f, .04f),
            Point(1010, .35f, .06f),
            Point(1140, 0f, .02f),
        )
        val pulses = longArrayOf(165, 105, 255, 170)
    }
}
