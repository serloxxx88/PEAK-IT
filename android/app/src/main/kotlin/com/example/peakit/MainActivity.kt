package com.example.peakit

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.media.AudioManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

private class Diary(context: Context, val owner: String) :
    SQLiteOpenHelper(context, Profiles.file(owner), null, 1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE state (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)")
        db.execSQL("""CREATE TABLE sessions (
            id TEXT PRIMARY KEY NOT NULL, day INTEGER NOT NULL,
            slot INTEGER UNIQUE, draft INTEGER UNIQUE, payload TEXT NOT NULL)""")
        db.execSQL("CREATE INDEX history_day ON sessions(day)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        error("Unsupported schema: $oldVersion → $newVersion")
    }

    fun read(previous: Boolean = false): Map<String, Any>? {
        val db = readableDatabase
        val prefix = if (previous) "previous_" else ""
        if (previous && !db.rawQuery("SELECT 1 FROM sqlite_master WHERE name='previous_state'", null).use { it.moveToFirst() }) return null
        val meta = db.rawQuery("SELECT payload FROM ${prefix}state WHERE id=1", null).use {
            if (it.moveToFirst()) it.getString(0) else return null
        }
        val rows = mutableListOf<String>()
        db.rawQuery("SELECT payload FROM ${prefix}sessions ORDER BY day,id", null).use {
            while (it.moveToNext()) rows.add(it.getString(0))
        }
        return mapOf("meta" to meta, "sessions" to rows)
    }

    fun save(meta: String, changed: List<Map<String, Any>>, removed: List<String>, replace: Boolean, reset: Boolean) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (replace || reset) {
                db.execSQL("DROP TABLE IF EXISTS previous_state")
                db.execSQL("DROP TABLE IF EXISTS previous_sessions")
            }
            if (replace) {
                db.execSQL("CREATE TABLE previous_state AS SELECT * FROM state")
                db.execSQL("CREATE TABLE previous_sessions AS SELECT * FROM sessions")
                db.delete("sessions", null, null)
            }
            db.execSQL("INSERT OR REPLACE INTO state VALUES(1,?)", arrayOf(meta))
            for (id in removed) db.delete("sessions", "id=?", arrayOf(id))
            for (row in changed) {
                db.delete("sessions", "id=?", arrayOf(row["id"] as String))
                db.insertOrThrow("sessions", null, ContentValues().apply {
                    put("id", row["id"] as String)
                    put("day", row["day"] as Int)
                    put("payload", row["payload"] as String)
                    if (row["draft"] == true) put("draft", 1)
                    if (row["planned"] == true) put("slot", row["day"] as Int)
                })
            }
            // A restore commits only if the stored rows reproduce the full input.
            if (replace) {
                val expected = changed.associateBy { it["id"] as String }
                check(expected.size == changed.size)
                db.rawQuery("SELECT payload FROM state WHERE id=1", null).use {
                    check(it.moveToFirst() && it.getString(0) == meta)
                }
                db.rawQuery("SELECT id,day,payload,draft,slot FROM sessions", null).use {
                    check(it.count == expected.size)
                    while (it.moveToNext()) {
                        val row = expected.getValue(it.getString(0))
                        check(it.getInt(1) == row["day"] && it.getString(2) == row["payload"])
                        check((if (it.isNull(3)) null else it.getInt(3)) == (if (row["draft"] == true) 1 else null))
                        check((if (it.isNull(4)) null else it.getInt(4)) == (if (row["planned"] == true) row["day"] else null))
                    }
                }
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }
}

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val profiles by lazy { Profiles(applicationContext) }
    private val sunrise = SunriseHaptics(this)
    private val hold = HoldHaptics(this)
    private var bench: BenchPlayback? = null
    private var opened: Diary? = null

    // Called only on worker. A stale write must never follow a profile change.
    private fun diary(id: String, opening: Boolean = false): Diary {
        profiles.checkAccess(id, opening)
        opened?.let {
            if (it.owner == id) return it
            it.close()
        }
        return Diary(applicationContext, id).also { opened = it }
    }

    private var pending: MethodChannel.Result? = null
    private var output: ByteArray? = null

    private fun async(result: MethodChannel.Result, task: () -> Any?) {
        worker.execute {
            try {
                val value = task()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error("storage", e.javaClass.simpleName, null) }
            }
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        bench?.dispose()
        bench = BenchPlayback(this, engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "peakit/local").setMethodCallHandler { call, result ->
            when (call.method) {
                "appVersion" -> result.success(
                    if (BuildConfig.LOCAL_QA) BuildConfig.VERSION_NAME
                    else "${BuildConfig.VERSION_NAME} · сборка ${BuildConfig.VERSION_CODE}"
                )
                "currentProfile" -> async(result) { profiles.current() }
                "profileSalt" -> async(result) { profiles.salt(call.arguments as String) }
                "verifyProfile" -> async(result) {
                    profiles.verify(call.argument<String>("login")!!, call.argument<ByteArray>("verifier")!!)
                }
                "activateProfile" -> async(result) {
                    val id = call.argument<String>("id")!!
                    val journal = checkNotNull(opened)
                    check(journal.owner == id)
                    val meta = call.argument<String>("initialMeta")
                    if (meta != null) {
                        check(id != Profiles.GUEST && call.argument<String>("login") != null)
                        check(journal.read() == null)
                        journal.close()
                        opened = null
                    }
                    profiles.activate(id, call.argument("login"), call.argument("salt"), call.argument("verifier"), meta)
                    true
                }
                "signOut" -> async(result) {
                    profiles.signOut(call.arguments as String)
                    opened?.close()
                    opened = null
                    true
                }
                "deleteAccount" -> async(result) {
                    val id = call.argument<String>("id")!!
                    profiles.checkAccess(id, opening = false)
                    opened?.close()
                    opened = null
                    profiles.deleteAccount(id, call.argument<ByteArray>("verifier")!!)
                }
                "open" -> async(result) { diary(call.arguments as String, opening = true).read() }
                "previous" -> async(result) { diary(call.arguments as String).read(true) }
                "save" -> async(result) {
                    diary(call.argument<String>("owner")!!).save(
                        call.argument<String>("meta")!!, call.argument<List<Map<String, Any>>>("changed")!!,
                        call.argument<List<String>>("removed")!!, call.argument<Boolean>("replace")!!,
                        call.argument<Boolean>("reset")!!)
                    true
                }
                "holdHaptics", "stopHoldHaptics" -> {
                    runCatching {
                        if (call.method == "stopHoldHaptics") {
                            hold.stop((call.arguments as Number).toLong())
                        } else {
                            hold.play(call.argument<Number>("session")!!.toLong(),
                                call.argument("phase")!!, call.argument("elapsed")!!,
                                call.argument("duration")!!, call.argument("events")!!)
                        }
                    }.onFailure { android.util.Log.w("HoldHaptics", "Effect unavailable", it) }
                    result.success(null)
                }
                "sunriseHaptics" -> {
                    // Hardware errors must never interrupt a successful sign-in.
                    runCatching {
                        val pulses = call.arguments<List<Map<String, Int>>>()
                        if (!pulses.isNullOrEmpty() && hasWindowFocus()) sunrise.play(pulses)
                        else sunrise.stop()
                    }.onFailure { android.util.Log.w("SunriseHaptics", "Effect unavailable", it) }
                    result.success(null)
                }
                "tone" -> {
                    runCatching {
                        val tone = ToneGenerator(AudioManager.STREAM_MUSIC, 55)
                        tone.startTone(ToneGenerator.TONE_PROP_BEEP, 220)
                        Handler(Looper.getMainLooper()).postDelayed({ tone.release() }, 500)
                    }
                    result.success(null)
                }
                "openContact", "openDocument" -> {
                    val target = call.arguments as String
                    val intent = if (call.method == "openContact") {
                        Intent(Intent.ACTION_SENDTO, Uri.fromParts("mailto", target, null))
                    } else {
                        Intent(Intent.ACTION_VIEW, Uri.parse(target))
                    }
                    try {
                        startActivity(intent)
                        result.success(null)
                    } catch (_: android.content.ActivityNotFoundException) {
                        result.error(call.method, null, null)
                    } catch (_: SecurityException) {
                        result.error(call.method, null, null)
                    }
                }
                "file" -> {
                    if (pending != null) {
                        result.error("busy", null, null)
                        return@setMethodCallHandler
                    }
                    output = call.argument<ByteArray>("bytes")
                    pending = result
                    val intent = Intent(if (output == null) Intent.ACTION_OPEN_DOCUMENT else Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                    intent.type = if (output == null) "*/*" else "application/zip"
                    intent.putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                    if (output != null) intent.putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    try {
                        startActivityForResult(intent, 741)
                    } catch (e: Exception) {
                        pending = null
                        output = null
                        result.error("picker", null, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 741) return
        val result = pending ?: return
        val uri = data?.data
        val bytes = output
        pending = null
        output = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        async(result) {
            if (bytes != null) {
                checkNotNull(contentResolver.openOutputStream(uri, "wt")).use { it.write(bytes) }
                true
            } else {
                checkNotNull(contentResolver.openInputStream(uri)).use { input ->
                    val buffer = ByteArray(8192)
                    val content = ByteArrayOutputStream()
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        require(content.size() + count <= 32 * 1024 * 1024)
                        content.write(buffer, 0, count)
                    }
                    content.toByteArray()
                }
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) hold.stop()
        if (hasFocus) bench?.resume() else bench?.pause()
    }

    override fun onPause() {
        bench?.pause()
        hold.stop()
        sunrise.stop()
        super.onPause()
    }

    override fun onDestroy() {
        bench?.dispose()
        bench = null
        hold.stop()
        worker.execute {
            opened?.close()
            profiles.close()
        }
        worker.shutdown()
        super.onDestroy()
    }
}
