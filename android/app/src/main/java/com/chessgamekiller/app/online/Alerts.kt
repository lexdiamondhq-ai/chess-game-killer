package com.chessgamekiller.app.online

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.chessgamekiller.app.MainActivity
import com.chessgamekiller.app.R
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * "Your move" and the other three alerts on Android, as on the iPhone (play/src/push.js has the words):
 * the phone's Firebase token goes to the game server, which sends through Firebase.
 * The project's settings come from its google-services.json; until they're filled in, alerts stay off.
 */
object Alerts {
    /** From the Firebase project's google-services.json (project "beauty-of-chess"). These are public app settings, not secrets. */
    private const val PROJECT_ID = "beauty-of-chess"
    private const val APP_ID = "1:797943679890:android:8716ea258a049b51718f4b"
    private const val API_KEY = "AIzaSyBWP3vJPddlyexfv9OYGdtAex26HSQqRcM"
    private const val SENDER_ID = "797943679890"

    const val CHANNEL = "moves"
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    val ready get() = PROJECT_ID.isNotEmpty() && APP_ID.isNotEmpty() && API_KEY.isNotEmpty()

    /** Sets up Firebase and the alert channel. Safe to call more than once. */
    fun start(context: Context) {
        makeChannel(context)
        if (!ready) return
        if (FirebaseApp.getApps(context).isEmpty()) {
            val options = FirebaseOptions.Builder()
                .setProjectId(PROJECT_ID).setApplicationId(APP_ID).setApiKey(API_KEY).setGcmSenderId(SENDER_ID)
                .build()
            FirebaseApp.initializeApp(context, options)
        }
    }

    /** Hands this phone's token to the game server, so its games can reach it. */
    fun register(context: Context) {
        // After Delete my account the token stays off the server until Play people is opened again.
        if (!ready || !Online.loaded || Online.alertsPaused) return
        start(context)
        runCatching {
            FirebaseMessaging.getInstance().token.addOnSuccessListener { token -> send(token) }
        }
    }

    fun send(token: String) {
        if (!Online.loaded || Online.alertsPaused) return
        scope.launch { runCatching { Online.sendPhone(token) } }
    }

    /** True when Android lets the app show alerts (asked for on Android 13 and later). */
    fun allowed(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun makeChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) != null) return
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Your games", NotificationManager.IMPORTANCE_HIGH).apply {
            description = "Your move, a friend's challenge, and a daily game about to run out."
        })
    }

    /** Shows an alert while the app is open (Android shows them by itself when it's closed). */
    fun show(context: Context, title: String, body: String, code: String?, kind: String?) {
        if (!allowed(context)) return
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (code != null) open.putExtra("code", code).putExtra("kind", kind ?: "move")
        val tap = PendingIntent.getActivity(context, (code ?: "").hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val note = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_alert)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(tap)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify("${kind ?: "move"}-${code ?: ""}", 1, note) }
    }
}

/** Firebase's door into the app: a new token, or an alert that came while the app was open. */
class AlertService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        Online.load(applicationContext)
        Alerts.send(token)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        // An alert while the app is open: Home and the hub show the news at once, as on the iPhone.
        if (Online.loaded) Online.refresh()
        val n = message.notification ?: return
        Alerts.show(applicationContext, n.title ?: "Beauty of Chess", n.body ?: "", message.data["code"], message.data["kind"])
    }
}
