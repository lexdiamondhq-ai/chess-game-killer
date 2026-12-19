package com.chessgamekiller.app

import android.content.Context
import android.content.SharedPreferences
import com.google.android.gms.tasks.Tasks
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityManager
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.TimeUnit

/**
 * What this app tells the servers about itself (coach/src/guard.js, play/PROTOCOL.md).
 *
 * Every request says which app and version it is, so a server can ask an old one to update.
 * The coach and the scanner also want to know it is the real app: Google Play vouches for it
 * (Play Integrity) and the server hands back a pass for a day, sent with each request. The
 * Premium subscription's purchase token goes along too, so the server can check it with Google.
 *
 * Nothing here ever stops a request: with no pass the request still goes, and the server
 * decides. The calls that talk to Google or a server block, so they run off the main thread.
 */
object AppCheck {
    const val PLATFORM = "android"

    private var app: Context? = null
    private var prefs: SharedPreferences? = null
    private var provider: StandardIntegrityManager.StandardIntegrityTokenProvider? = null
    /** When the last try for a pass failed, by server: the next try waits, so a talk isn't slowed each time. */
    private val failedAt = HashMap<String, Long>()
    private const val TRY_AGAIN_MS = 10 * 60_000L

    fun start(context: Context) {
        if (prefs != null) return
        app = context.applicationContext
        prefs = context.applicationContext.getSharedPreferences("appcheck", Context.MODE_PRIVATE)
    }

    /** This install's own name: made once, kept until the app is removed. */
    val install: String
        @Synchronized get() {
            val store = prefs
            store?.getString("install", null)?.let { return it }
            val made = newInstall()
            store?.edit()?.putString("install", made)?.apply()
            return made
        }

    internal fun newInstall(): String = UUID.randomUUID().toString().replace("-", "")

    /** The Premium subscription's purchase token from Google Play, or null without one. */
    var premiumToken: String?
        get() = prefs?.getString("premium", null)
        set(value) {
            val store = prefs ?: return
            if (value == store.getString("premium", null)) return
            store.edit().apply { if (value == null) remove("premium") else putString("premium", value) }.apply()
        }

    // MARK: What goes on a request

    /** Which app and version this is: on every request to every server. */
    fun identity(version: String = BuildConfig.VERSION_NAME, build: Int = BuildConfig.VERSION_CODE): Map<String, String> = mapOf(
        "X-App-Platform" to PLATFORM,
        "X-App-Version" to version,
        "X-App-Build" to build.toString(),
    )

    fun stamp(connection: HttpURLConnection) {
        for ((name, value) in identity()) connection.setRequestProperty(name, value)
    }

    /**
     * For the coach and the scanner: the stamp, the pass that says this is the real app (asked
     * for first when there is none), and the Premium proof. Blocks; never on the main thread.
     */
    fun sign(connection: HttpURLConnection, server: String) {
        stamp(connection)
        val pass = runCatching { pass(server) }.getOrNull()
        for ((name, value) in proof(install, pass, premiumToken, BuildConfig.APP_CHECK_DEBUG_TOKEN)) {
            connection.setRequestProperty(name, value)
        }
    }

    /** The headers that prove who is asking. */
    internal fun proof(install: String, pass: String?, premium: String?, debug: String): Map<String, String> = buildMap {
        if (pass != null) {
            put("X-App-Install", install)
            put("X-App-Session", pass)
        }
        if (!premium.isNullOrBlank()) put("X-App-Premium", premium)
        if (debug.isNotBlank()) put("X-App-Debug", debug)
    }

    /**
     * Reads the server's word on the pass after an answer. A pass it doesn't know or that ran out
     * is dropped, so the next request asks for a new one. True when this request was refused for
     * it and is worth sending once more with a new pass.
     */
    fun shouldRetry(connection: HttpURLConnection, server: String, status: Int): Boolean {
        val word = runCatching { connection.getHeaderField("X-App-Check") }.getOrNull()
        if (!passIsStale(word)) return false
        val had = prefs?.getString("pass.${host(server)}", null) != null
        forget(server)
        return status == 401 && had
    }

    internal fun passIsStale(word: String?): Boolean = word == "unknown" || word == "expired"

    // MARK: The pass

    internal fun host(server: String): String = server.substringAfter("://").substringBefore("/")

    /** What Google Play is asked to sign: this install and the server's challenge, hashed (guard.js, integrityHash). */
    internal fun requestHash(install: String, challenge: String): String =
        MessageDigest.getInstance("SHA-256").digest("$install\n$challenge".toByteArray()).joinToString("") { "%02x".format(it) }

    /** Whether a kept pass still stands, with a minute to spare. */
    internal fun passStands(pass: String?, until: Long, now: Long): Boolean = !pass.isNullOrEmpty() && until - 60_000 > now

    private fun forget(server: String) {
        prefs?.edit()?.remove("pass.${host(server)}")?.remove("until.${host(server)}")?.apply()
    }

    @Synchronized
    private fun pass(server: String): String? {
        val store = prefs ?: return null
        val name = host(server)
        val now = System.currentTimeMillis()
        val kept = store.getString("pass.$name", null)
        if (passStands(kept, store.getLong("until.$name", 0), now)) return kept
        // A test build with the debug token needs no pass, and a build with no Google Cloud project can't ask for one.
        if (BuildConfig.APP_CHECK_DEBUG_TOKEN.isNotBlank() || BuildConfig.PLAY_CLOUD_PROJECT == 0L) return null
        failedAt[name]?.let { if (now - it < TRY_AGAIN_MS) return null }
        val made = runCatching { attest(server) }.getOrNull()
        if (made == null) { failedAt[name] = now; return null }
        failedAt.remove(name)
        store.edit().putString("pass.$name", made.first).putLong("until.$name", made.second).apply()
        return made.first
    }

    /** The handshake: the server's challenge, Google Play's token for it, and the server's pass in return. */
    private fun attest(server: String): Pair<String, Long>? {
        val context = app ?: return null
        val challenge = post("$server/app/challenge", JSONObject())?.optString("challenge").orEmpty()
        if (challenge.isEmpty()) return null
        val tokens = provider ?: Tasks.await(
            IntegrityManagerFactory.createStandard(context).prepareIntegrityToken(
                StandardIntegrityManager.PrepareIntegrityTokenRequest.builder().setCloudProjectNumber(BuildConfig.PLAY_CLOUD_PROJECT).build(),
            ),
            20, TimeUnit.SECONDS,
        ).also { provider = it }
        val token = try {
            Tasks.await(
                tokens.request(StandardIntegrityManager.StandardIntegrityTokenRequest.builder().setRequestHash(requestHash(install, challenge)).build()),
                20, TimeUnit.SECONDS,
            ).token()
        } catch (e: Exception) {
            // The prepared provider goes stale after a while: a new one next time.
            provider = null
            throw e
        }
        val reply = post(
            "$server/app/attest",
            JSONObject().put("platform", PLATFORM).put("install", install).put("challenge", challenge).put("token", token),
        ) ?: return null
        val pass = reply.optString("session")
        if (pass.isEmpty()) return null
        return pass to reply.optLong("expires", System.currentTimeMillis() + 60 * 60_000L)
    }

    private fun post(url: String, body: JSONObject): JSONObject? {
        val connection = (URL(url).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = 8_000
            readTimeout = 15_000
            setRequestProperty("Content-Type", "application/json")
        }
        stamp(connection)
        return try {
            connection.outputStream.use { it.write(body.toString().toByteArray()) }
            if (connection.responseCode !in 200..299) return null
            JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
        } finally {
            connection.disconnect()
        }
    }

    // MARK: Refusals, in plain words

    /** A refusal's code and line from a server's error body ({ error, message }); both null when it isn't one. */
    fun refusal(body: String?): Pair<String?, String?> {
        val o = runCatching { JSONObject(body.orEmpty()) }.getOrNull() ?: return null to null
        val code = o.optString("error").ifEmpty { null }
        val message = if (o.isNull("message")) null else o.optString("message").ifEmpty { null }
        return code to message
    }

    /**
     * The line for the refusals every server shares (an old version, a limit on this phone or
     * network, Premium needed): the server's own words when it sent some. Null for any other code,
     * which each screen words itself.
     */
    fun line(code: String?, message: String? = null): String? {
        val ours = when (code) {
            "update_required" -> "Please update Beauty of Chess to the newest version to keep using this."
            "app_check_failed" -> "This copy of Beauty of Chess couldn't be checked. Please update it from the store and try again."
            "device_limit" -> "That's today's limit on this phone. It opens again tomorrow."
            "free_limit" -> "That's this week's free ones on this phone. More on Monday, or far more with Premium."
            "premium_required" -> "This comes with Premium."
            "network_limit" -> "Too many requests from this network today. Please try again tomorrow."
            else -> return null
        }
        return message?.takeIf { it.isNotBlank() } ?: ours
    }
}
