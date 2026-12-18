package com.chessgamekiller.app.online

import android.os.Handler
import android.os.Looper
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/** A moment the other side made, for a short note on screen. */
data class Notice(val kind: String, val seat: String, val at: Long)

/**
 * One game's live line (PROTOCOL.md, WebSocket): every change as it happens. Says "ping" every 20 s,
 * opens again after a drop (0.5 s, 1 s, 2 s... up to 15 s), and stops for good on a final close.
 * Everything it hands back arrives on the main thread.
 */
class LiveGame(
    private val code: String,
    private val token: String,
    private val onState: (GameState) -> Unit,
    private val onNotice: (Notice) -> Unit,
    private val onConnected: (Boolean) -> Unit,
    private val onEnd: (String) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private var socket: WebSocket? = null
    private var stopped = false
    private var failures = 0
    private var lastHeard = 0L

    /** Says "ping" every 20 s; two unanswered means a dead line, so it opens a new one. */
    private val pinger = object : Runnable {
        override fun run() {
            val live = socket ?: return
            if (System.currentTimeMillis() - lastHeard > 45_000) { live.cancel(); return }
            live.send("ping")
            main.postDelayed(this, 20_000)
        }
    }

    fun start() {
        stopped = false
        open()
    }

    fun stop() {
        stopped = true
        main.removeCallbacksAndMessages(null)
        socket?.close(1000, null)
        socket = null
    }

    private fun open() {
        if (stopped) return
        val url = PlayServer.base.replaceFirst("https://", "wss://").replaceFirst("http://", "ws://") + "/api/games/$code/live?token=$token"
        lastHeard = System.currentTimeMillis()
        main.removeCallbacks(pinger)
        main.postDelayed(pinger, 20_000)
        socket = client.newWebSocket(Request.Builder().url(url).apply { for ((name, value) in com.chessgamekiller.app.AppCheck.identity()) header(name, value) }.build(), object : WebSocketListener() {
            override fun onMessage(webSocket: WebSocket, text: String) {
                main.post { lastHeard = System.currentTimeMillis() }
                if (text == "pong") return
                val o = runCatching { JSONObject(text) }.getOrNull() ?: return
                main.post {
                    if (stopped) return@post
                    failures = 0
                    onConnected(true)
                    when (o.optString("type")) {
                        "state" -> o.optJSONObject("game")?.let { onState(GameState.from(it)) }
                        "notice" -> onNotice(Notice(o.optString("kind"), o.optString("seat"), o.optLong("at")))
                    }
                }
            }

            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                webSocket.close(code, null)
                dropped(webSocket, code, null)
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                dropped(webSocket, null, response?.code)
            }
        })
    }

    private fun dropped(from: WebSocket, closeCode: Int?, httpStatus: Int?) = main.post {
        if (stopped || from !== socket) return@post
        socket = null
        main.removeCallbacks(pinger)
        onConnected(false)
        // 4000-4999 are final; so is a refused upgrade for a token or game that isn't there.
        when {
            closeCode == 4001 -> { onEnd("elsewhere"); return@post }
            closeCode != null && closeCode in 4000..4999 -> { onEnd("refused"); return@post }
            httpStatus == 401 || httpStatus == 403 || httpStatus == 404 -> { onEnd("refused"); return@post }
        }
        failures += 1
        val delay = if (httpStatus == 429) 15_000L else minOf(500L shl (failures - 1).coerceAtMost(5), 15_000L)
        main.postDelayed({ open() }, delay)
    }

    companion object {
        /** One client for every game. */
        private val client = OkHttpClient.Builder()
            .readTimeout(0, TimeUnit.MILLISECONDS)
            .build()
    }
}
