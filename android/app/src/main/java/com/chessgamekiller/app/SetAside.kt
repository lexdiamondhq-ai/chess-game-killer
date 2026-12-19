package com.chessgamekiller.app

import android.content.SharedPreferences
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * What this build can't read is never written over (the iPhone's ProgressFile).
 *
 * A saved file or saved text that won't read at all is kept under a name of its own,
 * `<name>.unreadable-<date>`, before the store starts fresh. One that reads except for some of
 * its items (one game of many) keeps the items that read, and a copy of the whole is kept the
 * same way before a save can drop the rest. Everything kept aside stays, one per date, so a
 * later build can read it back.
 */
object SetAside {
    /** "20261218-204300": the date and time in UTC, the same on every phone. */
    fun stamp(now: Long = System.currentTimeMillis()): String =
        SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(now))

    // Files

    /** Every file kept aside for [file], oldest first. */
    fun asides(file: File): List<File> {
        val prefix = file.nameWithoutExtension + ".unreadable-"
        return file.parentFile?.listFiles { f -> f.name.startsWith(prefix) }?.sortedBy { it.name } ?: emptyList()
    }

    /** Moves a file that can't be read out of the way. Null when it couldn't be moved. */
    fun move(file: File, now: Long = System.currentTimeMillis()): File? = runCatching {
        val aside = free(file, now)
        if (file.renameTo(aside)) aside else null
    }.getOrNull()

    /** Copies a file that read only in part, and leaves it where it is. The same bytes are never kept twice. */
    fun copy(file: File, now: Long = System.currentTimeMillis()): File? = runCatching {
        val bytes = file.readBytes()
        asides(file).firstOrNull { it.length() == bytes.size.toLong() && it.readBytes().contentEquals(bytes) }
            ?: free(file, now).also { it.writeBytes(bytes) }
    }.getOrNull()

    /** `games.unreadable-20261218-204300.json` for `games.json`; a second in the same second gets `-2`. */
    private fun free(file: File, now: Long): File {
        val stem = "${file.nameWithoutExtension}.unreadable-${stamp(now)}"
        val ending = if (file.extension.isEmpty()) "" else ".${file.extension}"
        var candidate = File(file.parentFile, stem + ending)
        var number = 2
        while (candidate.exists()) candidate = File(file.parentFile, "$stem-${number++}$ending")
        return candidate
    }

    // Saved text (SharedPreferences)

    /**
     * The key to keep [text] under, beside [key], given what is [kept] there already. Null when
     * the same text is already kept aside, so opening the app again keeps no second copy.
     */
    fun keyFor(kept: Map<String, *>, key: String, text: String, now: Long = System.currentTimeMillis()): String? {
        val prefix = "$key.unreadable-"
        if (kept.any { (k, v) -> k.startsWith(prefix) && v == text }) return null
        val stem = prefix + stamp(now)
        var candidate = stem
        var number = 2
        while (kept.containsKey(candidate)) candidate = "$stem-${number++}"
        return candidate
    }

    /** Keeps the text saved under [key] aside, in the same preferences, before a save replaces it. */
    fun keep(prefs: SharedPreferences, key: String, now: Long = System.currentTimeMillis()) {
        runCatching {
            val text = prefs.getString(key, null) ?: return
            val aside = keyFor(prefs.all, key, text, now) ?: return
            prefs.edit().putString(aside, text).apply()
        }
    }
}

/**
 * Reads the text saved under [key] with [read]. When [read] throws, the text is kept aside
 * first ([SetAside]) and null comes back: the store starts fresh, and its next save replaces
 * only the copy this build couldn't use.
 */
inline fun <T> SharedPreferences.readOrSetAside(key: String, empty: String, read: (String) -> T): T? =
    try {
        read(getString(key, null) ?: empty)
    } catch (e: Exception) {
        SetAside.keep(this, key)
        null
    }
