package com.example.peakit

import android.app.Activity
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import org.json.JSONObject

/** One registration, one Android decoder. No network, no permanent profile state. */
internal class BenchPlayback(private val activity: Activity, private val engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "peakit/bench31")
    private val main = Handler(Looper.getMainLooper())
    private val haptics = BenchHaptics(activity)
    private val spec by lazy {
        activity.assets.open(key("bench.json")).bufferedReader().use { JSONObject(it.readText()) }
    }
    private var surface: TextureRegistry.SurfaceProducer? = null
    private var video: MediaPlayer? = null
    private var effect: MediaPlayer? = null
    private var session = -1L
    private var index = -1
    private var prepared = false
    private var playing = false
    private var rendered = false
    private var paused = false
    private var gesture = false
    private var audio = false
    private var cues = BenchCues(emptyList())
    private var lastProgress = 0L
    private var previous = -1

    private fun key(file: String) = FlutterInjector.instance().flutterLoader()
        .getLookupKeyForAsset("assets/bench/" + file)

    private fun configure(player: MediaPlayer, file: String) {
        player.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
        activity.assets.openFd(key(file)).use { player.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
        val gain = if (audio) 1f else 0f
        player.setVolume(gain, gain)
    }

    private fun notifyFlutter(method: String, position: Int = 0) {
        channel.invokeMethod(method, mapOf("session" to session, "index" to index, "position" to position))
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val owner = call.argument<Number>("session")?.toLong()
            if (owner == null || call.method != "open" && owner != session) {
                result.success(null)
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "open" -> {
                        close()
                        session = owner
                        gesture = call.argument<Boolean>("vibrate") == true
                        audio = call.argument<Boolean>("sound") == true
                        val producer = engine.renderer.createSurfaceProducer()
                        surface = producer
                        producer.setSize(spec.getInt("videoWidth"), spec.getInt("videoHeight"))
                        producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
                            override fun onSurfaceCleanup() {
                                if (surface === producer) runCatching { video?.setSurface(null) }
                            }
                            override fun onSurfaceAvailable() {
                                if (surface === producer) runCatching { video?.setSurface(producer.surface) }
                                    .onFailure { fail() }
                            }
                        })
                        result.success(producer.id())
                        return@setMethodCallHandler
                    }
                    "prepare" -> prepare(call.argument<Int>("index")!!)
                    "play" -> {
                        check(prepared && !playing && index == call.argument<Int>("index"))
                        playing = true
                        if (!paused) startOrResume()
                    }
                    "pause" -> pause()
                    "resume" -> resume()
                    "settings" -> {
                        gesture = call.argument<Boolean>("vibrate") == true
                        audio = call.argument<Boolean>("sound") == true
                        if (!gesture) haptics.stop()
                        val g = if (audio) 1f else 0f
                        video?.setVolume(g,g)
                        effect?.setVolume(g,g)
                    }
                    "sound" -> runCatching { sound(call.argument<String>("file")!!) }
                    "close" -> close()
                    else -> { result.notImplemented(); return@setMethodCallHandler }
                }
                result.success(null)
            } catch (_: Exception) {
                close()
                result.error("bench", "Cannot play the local bench scene", null)
            }
        }
    }

    private fun prepare(next: Int) {
        check(!playing && next == index + 1 && next in 0..6)
        clearVideo()
        index = next
        val clip = spec.getJSONArray("segments").getJSONObject(index)
        cues = BenchCues.read(clip.getJSONArray("pulses"))
        val mp = MediaPlayer()
        video = mp
        configure(mp, clip.getString("video"))
        mp.setSurface(checkNotNull(surface).surface)
        mp.setOnErrorListener { player, _, _ -> if (video === player) fail(); true }
        mp.setOnPreparedListener {
            if (video === it) {
                main.removeCallbacks(watchdog)
                prepared = true
                notifyFlutter("ready")
            }
        }
        mp.setOnInfoListener { player, what, _ ->
            if (video === player && playing && what == MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START) {
                show(player.currentPosition)
            }
            false
        }
        mp.setOnCompletionListener {
            if (video === it && playing) {
                clearVideo()
                notifyFlutter("complete")
            }
        }
        main.postDelayed(watchdog, 6000)
        mp.prepareAsync()
    }

    private val watchdog = Runnable { fail() }
    private fun show(at: Int) {
        if (rendered) return
        rendered = true
        notifyFlutter("firstFrame", at)
    }

    private val tick = object : Runnable {
        override fun run() {
            val mp = video ?: return
            if (!playing || paused) return
            try {
                val pos = mp.currentPosition
                val now = android.os.SystemClock.uptimeMillis()
                if (pos > previous) {
                    previous = pos
                    lastProgress = now
                    if (!rendered && pos >= 80) show(pos)
                    val pulse = cues.poll(pos)
                    if (pulse != null && gesture && mp.isPlaying) haptics.play(pulse)
                } else if (now - lastProgress > 3500) {
                    fail()
                    return
                }
                main.postDelayed(this, if (cues.pending || !rendered) 6L else 120L)
            } catch (_: Exception) { fail() }
        }
    }

    private fun startOrResume() {
        val player = video ?: return
        if (!activity.hasWindowFocus()) { paused = true; return }
        player.start()
        lastProgress = android.os.SystemClock.uptimeMillis()
        main.removeCallbacks(tick)
        main.post(tick)
    }

    private fun sound(file: String) {
        if (!audio || paused || file !in setOf("finale.m4a","start.m4a")) return
        clearEffect()
        val mp = MediaPlayer()
        effect = mp
        configure(mp,file)
        mp.setOnErrorListener { m,_,_ -> if (m === effect) clearEffect(); true }
        mp.setOnPreparedListener { if (it === effect && !paused && audio) runCatching { it.start() } }
        mp.setOnCompletionListener { if (it === effect) clearEffect() }
        mp.prepareAsync()
    }

    fun pause() {
        paused = true
        main.removeCallbacks(tick)
        haptics.stop()
        if (playing) runCatching { video?.pause() }
        clearEffect()
    }
    fun resume() {
        if (!paused || !activity.hasWindowFocus()) return
        paused = false
        if (playing) runCatching { startOrResume() }.onFailure { fail() }
    }

    private fun clearEffect() {
        val mp = effect
        effect = null
        mp?.release()
    }
    private fun clearVideo() {
        main.removeCallbacksAndMessages(null)
        haptics.stop()
        prepared = false
        playing = false
        rendered = false
        previous = -1
        val mp = video
        video = null
        mp?.release()
    }
    private fun fail() {
        if (session < 0L) return
        notifyFlutter("failed")
        close()
    }
    private fun close() {
        clearVideo()
        clearEffect()
        val old = surface
        surface = null
        old?.release()
        index = -1
        session = -1
        paused = false
    }
    fun dispose() {
        close()
        channel.setMethodCallHandler(null)
    }
}
