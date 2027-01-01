package com.example.peakit

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.security.MessageDigest

// Credentials never enter the journal, including its ZIP and restore snapshots.
internal class Profiles(private val context: Context) : SQLiteOpenHelper(context, "profiles.db", null, 1) {
    private var verified: String? = null

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""CREATE TABLE profiles (
            id TEXT PRIMARY KEY NOT NULL,
            login TEXT COLLATE NOCASE UNIQUE NOT NULL,
            salt BLOB NOT NULL, verifier BLOB NOT NULL, kdf INTEGER NOT NULL)""")
        db.execSQL("CREATE TABLE active (slot INTEGER PRIMARY KEY CHECK(slot=1), id TEXT NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        error("Unsupported account schema: $oldVersion → $newVersion")
    }

    fun current(): Map<String, String?>? = readableDatabase.rawQuery(
        "SELECT a.id,p.login FROM active a LEFT JOIN profiles p ON a.id=p.id WHERE slot=1", null
    ).use {
        if (!it.moveToFirst()) return null
        val id = it.getString(0)
        check(id == GUEST || !it.isNull(1))
        mapOf("id" to id, "login" to it.getString(1))
    }

    fun salt(login: String): ByteArray? = readableDatabase.rawQuery(
        "SELECT salt,kdf FROM profiles WHERE login=?", arrayOf(login)
    ).use {
        if (!it.moveToFirst()) return null
        check(it.getInt(1) == 1)
        it.getBlob(0)
    }

    fun verify(login: String, verifier: ByteArray): Map<String, String>? {
        verified = null
        return readableDatabase.rawQuery(
            "SELECT id,login,verifier FROM profiles WHERE login=?", arrayOf(login)
        ).use {
            if (!it.moveToFirst() || !MessageDigest.isEqual(it.getBlob(2), verifier)) return null
            verified = it.getString(0)
            mapOf("id" to it.getString(0), "login" to it.getString(1))
        }
    }

    fun checkAccess(id: String, opening: Boolean) {
        val active = current()?.get("id")
        if (active == id) return
        check(opening && active == null)
        if (id == GUEST || id == verified) return
        // Only a new registration may prepare an empty diary without a login.
        check(!readableDatabase.rawQuery(
            "SELECT 1 FROM profiles WHERE id=?", arrayOf(id)
        ).use { it.moveToFirst() })
    }

    // One transaction for a new identity and the persistent login. No writes
    // are made while the user is still free to cancel password verification.
    fun activate(id: String, login: String?, salt: ByteArray?, verifier: ByteArray?, initialMeta: String?) {
        val db = writableDatabase
        if (initialMeta == null) {
            commit(db, id, login, salt, verifier, null)
            return
        }
        require(id != GUEST && login != null)
        withDiary(db, id) { commit(db, id, login, salt, verifier, initialMeta) }
    }

    // Close the standalone diary first. Registration and deletion must each
    // commit the account and its journal together, including after a crash.
    private fun <T> withDiary(db: SQLiteDatabase, id: String, block: () -> T): T {
        val path = context.getDatabasePath(file(id)).absolutePath
        db.execSQL("ATTACH DATABASE ? AS diary", arrayOf(path))
        try {
            // ATTACH disables Android's WAL pool, but a database file can
            // retain WAL mode. Require rollback journals on both files so
            // SQLite can recover the pair together after a power loss.
            for (name in listOf("main", "diary")) {
                db.rawQuery("PRAGMA $name.journal_mode=DELETE", null).use {
                    check(it.moveToFirst() && it.getString(0).equals("delete", ignoreCase = true))
                }
            }
            return block()
        } finally {
            // A cleanup error after COMMIT must not invite a second attempt.
            try {
                db.execSQL("DETACH DATABASE diary")
            } catch (_: android.database.SQLException) {
                close()
            }
        }
    }

    private fun commit(db: SQLiteDatabase, id: String, login: String?, salt: ByteArray?,
                       verifier: ByteArray?, initialMeta: String?) {
        db.beginTransaction()
        try {
            check(current() == null)
            if (login != null) {
                require(id != GUEST && login.matches(Regex("[a-zA-Z0-9_]{3,24}")))
                require(salt?.size == 16 && verifier?.size == 32)
                db.execSQL("INSERT INTO profiles VALUES(?,?,?,?,1)", arrayOf(id, login, salt, verifier))
                if (initialMeta != null) {
                    db.execSQL("INSERT INTO diary.state(id, payload) VALUES(1, ?)", arrayOf(initialMeta))
                }
            } else if (id != GUEST) {
                check(verified == id)
            }
            db.execSQL("INSERT INTO active VALUES(1,?)", arrayOf(id))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
            verified = null
        }
    }

    fun signOut(id: String) {
        check(writableDatabase.delete("active", "id=?", arrayOf(id)) == 1)
        verified = null
    }

    fun deleteAccount(id: String, verifier: ByteArray): Boolean {
        require(id != GUEST && verifier.size == 32)
        verified = null
        val db = writableDatabase
        val deleted = withDiary(db, id) {
            // Overwrite deleted records in both files, including the login index.
            db.rawQuery("PRAGMA secure_delete=ON", null).use {
                check(it.moveToFirst() && it.getInt(0) == 1)
            }
            db.beginTransaction()
            try {
                check(current()?.get("id") == id)
                val matches = db.rawQuery(
                    "SELECT verifier FROM profiles WHERE id=? AND kdf=1", arrayOf(id)
                ).use { it.moveToFirst() && MessageDigest.isEqual(it.getBlob(0), verifier) }
                if (!matches) return@withDiary false
                db.execSQL("DROP TABLE IF EXISTS diary.previous_sessions")
                db.execSQL("DROP TABLE IF EXISTS diary.previous_state")
                db.execSQL("DELETE FROM diary.sessions")
                db.execSQL("DELETE FROM diary.state")
                signOut(id)
                check(db.delete("profiles", "id=?", arrayOf(id)) == 1)
                db.setTransactionSuccessful()
                true
            } finally {
                db.endTransaction()
            }
        }
        // Only the empty schema remains. Never unlink the diary before COMMIT.
        if (deleted) runCatching { context.deleteDatabase(file(id)) }
        return deleted
    }

    companion object {
        const val GUEST = "guest"

        fun file(id: String): String {
            // Build 26 and earlier keep their database in place, without a migration.
            if (id == GUEST) return "peak.db"
            require(id.matches(Regex("[a-f0-9]{32}")))
            return "peak-$id.db"
        }
    }
}
