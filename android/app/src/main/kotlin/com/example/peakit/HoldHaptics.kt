package com.example.peakit

import android.annotation.TargetApi
import android.app.Activity
import android.media.AudioAttributes
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.util.Log
import android.view.HapticFeedbackConstants
import kotlin.math.pow
import kotlin.math.roundToInt

/** One owner and one native timeline per hold. Never compare the two clock epochs. */
internal class HoldHaptics(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())
    private val vibrator by lazy {
        if (Build.VERSION.SDK_INT >= 31) {
            activity.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            activity.getSystemService(Vibrator::class.java)
        }
    }

    private var latest = 0L
    private var owner = 0L
    private var phase = -1
    private var playing = false

    private data class Pulse(val start: Int, val peak: Int, val end: Int, val strength: Int, val click: Boolean)
    private data class Primitives(val tick: Int, val click: Int)

    @TargetApi(31)
    private fun capabilities(motor: Vibrator): Primitives? {
        val tick = VibrationEffect.Composition.PRIMITIVE_TICK
        val click = VibrationEffect.Composition.PRIMITIVE_CLICK
        val supported = motor.arePrimitivesSupported(tick, click)
        if (!supported[1]) return null
        val lengths = motor.getPrimitiveDurations(tick, click)
        if (lengths.size != 2 || lengths[1] <= 0) return null
        return Primitives(if (supported[0]) lengths[0] else 0, lengths[1])
    }

    private val primitives by lazy {
        val motor = vibrator
        if (motor != null && Build.VERSION.SDK_INT >= 31) runCatching { capabilities(motor) }.getOrNull()
        else null
    }

    @Suppress("DEPRECATION")
    private fun allowed(): Boolean = activity.hasWindowFocus() &&
        (Build.VERSION.SDK_INT >= 33 || Settings.System.getInt(
            activity.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1
        ) != 0)

    fun play(session: Long, part: Int, elapsed: Int, duration: Int, events: List<Map<String, Any>>) {
        val origin = SystemClock.uptimeMillis() - elapsed
        if (part == 0) {
            if (session <= latest) return
            stop()
            latest = session
            owner = session
            phase = -1
        }
        if (session != owner || part <= phase || part !in 0..2) return
        phase = part
        handler.removeCallbacksAndMessages(null)
        val motor = vibrator ?: return
        if (!allowed() || !motor.hasVibrator()) return
        val pulses = events.map {
            Pulse(it["start"] as Int, it["peak"] as Int, it["end"] as Int,
                it["strength"] as Int, it["click"] == true)
        }.filter { it.strength > 0 && it.peak < duration && (!it.click || part == 2) }
        if (pulses.isEmpty()) return
        // Even a full-scale TICK can be very light. With amplitude control
        // ask for the actual 0..255 waveform, preserving the silent gaps.
        if (Build.VERSION.SDK_INT >= 26 && motor.hasAmplitudeControl()) {
            val effect = runCatching { waveform(pulses, origin) }.getOrNull()
            if (effect != null && send(motor, effect, "waveform")) return
        }
        if (Build.VERSION.SDK_INT >= 31 && primitives != null) {
            val effect = runCatching { composition(pulses, primitives!!, origin, duration) }.getOrNull()
            if (effect != null && send(motor, effect, "composition")) return
        }
        // Sparse fallback for binary actuators. No synthetic long press.
        val event = when (part) {
            0 -> pulses.firstOrNull { it.peak < 50 }
            2 -> pulses.firstOrNull { it.click }
            else -> null
        } ?: return
        handler.postAtTime({
            if (owner == session && phase == part && allowed() &&
                SystemClock.uptimeMillis() < origin + event.end) {
                val kind = when {
                    event.click && Build.VERSION.SDK_INT >= 30 -> HapticFeedbackConstants.CONFIRM
                    event.click -> HapticFeedbackConstants.VIRTUAL_KEY
                    Build.VERSION.SDK_INT >= 27 -> HapticFeedbackConstants.VIRTUAL_KEY
                    else -> return@postAtTime
                }
                activity.window.decorView.performHapticFeedback(kind)
            }
        }, origin + event.peak)
    }

    @TargetApi(31)
    private fun composition(pulses: List<Pulse>, lengths: Primitives,
                            origin: Long, duration: Int): VibrationEffect? {
        val now = (SystemClock.uptimeMillis() - origin).toInt()
        val builder = VibrationEffect.startComposition()
        var cursor = now
        var count = 0
        for ((i, pulse) in pulses.withIndex()) {
            val useClick = pulse.click || pulse.strength >= 80 || lengths.tick <= 0
            val length = if (useClick) lengths.click else lengths.tick
            // Until physically calibrated, use the reference attack as the
            // nominal onset-to-peak interval. The first tick has no added wait.
            val start = when {
                pulse.peak == 0 || (phase == 0 && pulse.peak < 50) -> now
                else -> maxOf(now, pulse.start)
            }
            if (pulse.peak < now && !(pulse.peak == 0 && now < pulse.end)) continue
            // Reserve real silence before the first confirmed tick too.
            if (phase == 0 && start + length + 50 > duration) continue
            // On a slow motor keep the confirmed hits that fit, even if a
            // late primitive would extend into the next phase.
            if (start + length > duration) {
                if (pulse.click) return null
                continue
            }
            val delay = start - cursor
            if (count > 0 && delay < 50) {
                if (pulse.click) return null
                continue
            }
            val next = pulses.getOrNull(i + 1)
            if (next != null && (next.click || (phase == 1 && i + 1 == pulses.lastIndex)) &&
                start + length + 50 > next.start && count > 0) continue
            val primitive = if (useClick) VibrationEffect.Composition.PRIMITIVE_CLICK
                            else VibrationEffect.Composition.PRIMITIVE_TICK
            builder.addPrimitive(primitive, pulse.strength / 100f, delay)
            cursor = start + length
            count++
        }
        return if (count == 0) null else builder.compose()
    }

    @TargetApi(26)
    private fun waveform(pulses: List<Pulse>, origin: Long): VibrationEffect? {
        val times = mutableListOf<Long>()
        val levels = mutableListOf<Int>()
        var cursor = (SystemClock.uptimeMillis() - origin).toInt()
        fun step(to: Int, amplitude: Int) {
            if (to <= cursor) return
            times.add((to - cursor).toLong())
            levels.add(amplitude)
            cursor = to
        }
        for ((i, p) in pulses.withIndex()) {
            if (p.end <= cursor || (p.peak < cursor && p.peak != 0)) continue
            val amplitude = (255 * (p.strength / 100.0).pow(.78)).roundToInt()
            step(p.start, 0)
            // Confirmation starts at its peak. If the threshold fell between
            // frames, give that one live tick its whole decay, rather than
            // playing just the weak tail. Later onsets stay at their offsets.
            val peak = if (p.peak == 0) cursor else p.peak
            step(peak, amplitude * 2 / 3)
            val next = pulses.getOrNull(i + 1)
            val tail = if (next == null) p.end - p.peak
                       else minOf(p.end - p.peak, next.start - peak - 50)
            step(peak + 2 * tail / 3, amplitude)
            step(peak + 5 * tail / 6, amplitude * 2 / 3)
            step(peak + tail, amplitude / 3)
        }
        if (times.isEmpty()) return null
        return VibrationEffect.createWaveform(times.toLongArray(), levels.toIntArray(), -1)
    }

    @TargetApi(26)
    @Suppress("DEPRECATION")
    private fun send(motor: Vibrator, effect: VibrationEffect, mode: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= 33) {
                motor.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
            } else {
                motor.vibrate(effect, AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build())
            }
            playing = true
            if (BuildConfig.DEBUG) Log.d("HoldHaptics", "phase=$phase mode=$mode")
            true
        } catch (_: RuntimeException) {
            false
        }
    }

    fun stop(session: Long = owner) {
        if (owner == 0L || owner != session) return
        owner = 0L
        handler.removeCallbacksAndMessages(null)
        if (playing) runCatching { vibrator?.cancel() }
        playing = false
    }
}
