package com.onespace.onespace

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

/**
 * D216: draws OneSpace notifications itself, so they pop up and sound while the app is
 * open or closed, and can carry buttons. The push worker sends this data-only form only
 * to phones registered as "rich"; older versions keep the notification drawn by Firebase.
 */
class OneSpaceMessagingService : FlutterFirebaseMessagingService() {
    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)
        if (remoteMessage.notification != null) return
        PushNotifications.fromData(remoteMessage.data)?.let { PushNotifications.show(this, it) }
    }
}

data class PushContent(
    val id: String,
    val type: String,
    val title: String,
    val body: String,
    val tag: String,
    val actionSet: String,
    val token: String,
    val arabic: Boolean,
    val button: String = "",
    val art: String = ""
)

object PushNotifications {
    const val CHANNEL = "onespace_updates_v1"
    /** D219: ideas and holidays, so a person can mute them alone in the phone settings. */
    private const val IDEAS_CHANNEL = "onespace_ideas_v1"
    private val ART = Regex("(photo:)?([a-z][a-z_-]{0,40})")
    private val UPLOAD = Regex("upload:([0-9a-f-]{36})")
    private const val MAX_PHOTO_BYTES = 700_000
    const val EXTRA_OPEN_ID = "onespace_push_id"
    const val EXTRA_OPEN_TYPE = "onespace_push_type"
    /** "button" when the button was pressed, "body" for a tap on the notification itself. */
    const val EXTRA_OPEN_FROM = "onespace_push_from"
    private const val PREFS = "onespace_push"
    private const val NOTIFICATION_ID = 1
    private val KEYS = listOf("notification_id", "type", "title", "body", "tag", "action_set", "action_token", "locale",
        "cta", "art")

    fun fromData(data: Map<String, String?>): PushContent? {
        val title = data["title"]?.takeIf { it.isNotBlank() } ?: return null
        val id = data["notification_id"].orEmpty()
        return PushContent(
            id = id,
            type = data["type"] ?: "notification",
            title = title,
            body = data["body"].orEmpty(),
            tag = data["tag"]?.takeIf { it.isNotBlank() } ?: id,
            actionSet = data["action_set"].orEmpty(),
            token = data["action_token"].orEmpty(),
            arabic = data["locale"] == "ar",
            button = data["cta"].orEmpty(),
            art = data["art"].orEmpty()
        )
    }

    fun fromIntent(intent: Intent): PushContent? = fromData(KEYS.associateWith { intent.getStringExtra(it) })

    private fun write(intent: Intent, p: PushContent) {
        intent.putExtra("notification_id", p.id).putExtra("type", p.type)
            .putExtra("title", p.title).putExtra("body", p.body).putExtra("tag", p.tag)
            .putExtra("action_set", p.actionSet).putExtra("action_token", p.token)
            .putExtra("locale", if (p.arabic) "ar" else "en")
            .putExtra("cta", p.button).putExtra("art", p.art)
    }

    /** Safe to call often. Android keeps whatever sound the person chose for the channel. */
    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        for ((id, name) in listOf(CHANNEL to R.string.push_channel_name,
            IDEAS_CHANNEL to R.string.push_ideas_channel_name)) {
            val channel = NotificationChannel(id, context.getString(name), NotificationManager.IMPORTANCE_HIGH)
            channel.enableVibration(true)
            manager.createNotificationChannel(channel)
        }
    }

    fun configure(context: Context, url: String, key: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("url", url).putString("key", key).apply()
    }

    private fun openLabel(p: PushContent): String? = when (p.actionSet) {
        "reply" -> if (p.arabic) "رد" else "Reply"
        "read" -> if (p.arabic) "قراءة" else "Read"
        "view" -> if (p.arabic) "عرض" else "View"
        "open" -> p.button.takeIf { it.isNotBlank() }
        else -> null
    }

    private fun openIntent(context: Context, p: PushContent, from: String): PendingIntent {
        // The action makes each tag and each way in a separate PendingIntent. No data URI: deep-link
        // plugins must not read a notification tap as a link.
        val intent = Intent(context, MainActivity::class.java)
            .setAction("com.onespace.onespace.PUSH_OPEN." + from + "." + p.tag)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_OPEN_ID, p.id).putExtra(EXTRA_OPEN_TYPE, p.type)
            .putExtra(EXTRA_OPEN_FROM, from)
        return PendingIntent.getActivity(context, 0, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private fun answerIntent(context: Context, p: PushContent, answer: String): PendingIntent {
        val intent = Intent(context, PushActionReceiver::class.java)
            .setAction("com.onespace.onespace.PUSH_ANSWER." + answer + "." + p.tag)
            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
            .putExtra("answer", answer)
        write(intent, p)
        return PendingIntent.getBroadcast(context, 0, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    /** D221: a photo from the Command Center. Runs on the messaging thread, never the main one. */
    private fun download(context: Context, name: String): Bitmap? {
        val base = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("url", null) ?: return null
        val connection = URL("$base/storage/v1/object/public/onespace-promo/$name.jpg")
            .openConnection() as HttpURLConnection
        return try {
            connection.connectTimeout = 4000
            connection.readTimeout = 4000
            connection.instanceFollowRedirects = false
            if (connection.responseCode != 200 || connection.contentLength > MAX_PHOTO_BYTES) null
            else connection.inputStream.use { BitmapFactory.decodeStream(it) }
        } catch (_: Exception) { null } finally { connection.disconnect() }
    }

    /** A picture inside the app or an uploaded photo. Null leaves plain text. */
    private fun picture(context: Context, p: PushContent): Bitmap? {
        UPLOAD.matchEntire(p.art)?.let { return download(context, it.groupValues[1]) }
        val (photo, name) = ART.matchEntire(p.art)?.destructured ?: return null
        val file = if (photo.isEmpty()) "space/$name.png" else "promo/$name.webp"
        return try {
            context.assets.open("flutter_assets/assets/$file").use { BitmapFactory.decodeStream(it) }
        } catch (_: Exception) { null }
    }

    private fun addPicture(context: Context, builder: NotificationCompat.Builder, p: PushContent) {
        val picture = picture(context, p) ?: return
        builder.setLargeIcon(picture)
        if (p.art.startsWith("photo:") || p.art.startsWith("upload:")) builder.setStyle(NotificationCompat.BigPictureStyle()
            .bigPicture(picture).bigLargeIcon(null as Bitmap?).setSummaryText(p.body))
    }

    private fun base(context: Context, p: PushContent) = NotificationCompat.Builder(context,
        if (p.actionSet == "open") IDEAS_CHANNEL else CHANNEL)
        .setSmallIcon(R.drawable.ic_stat_onespace)
        .setContentTitle(p.title)
        .setContentText(p.body)
        .setStyle(NotificationCompat.BigTextStyle().bigText(p.body))
        .setPriority(NotificationCompat.PRIORITY_HIGH)
        .setDefaults(NotificationCompat.DEFAULT_ALL)
        .setAutoCancel(true)
        .setContentIntent(openIntent(context, p, "body"))

    private fun addButtons(context: Context, builder: NotificationCompat.Builder, p: PushContent) {
        if (p.actionSet == "reminder" && p.token.isNotEmpty()) {
            builder.addAction(0, if (p.arabic) "تم" else "Done", answerIntent(context, p, "done"))
            builder.addAction(0, if (p.arabic) "تأجيل ساعة" else "Snooze 1 hour", answerIntent(context, p, "snooze"))
        } else openLabel(p)?.let { builder.addAction(0, it, openIntent(context, p, "button")) }
    }

    private fun post(context: Context, tag: String, builder: NotificationCompat.Builder) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) return
        NotificationManagerCompat.from(context).notify(tag, NOTIFICATION_ID, builder.build())
    }

    fun clear(context: Context, tag: String) =
        NotificationManagerCompat.from(context).cancel(tag, NOTIFICATION_ID)

    fun show(context: Context, p: PushContent) {
        createChannel(context)
        val builder = base(context, p)
        addPicture(context, builder, p)
        addButtons(context, builder, p)
        post(context, p.tag, builder)
    }

    /** Sends Done / Snooze with the reminder's single-use token. No session is involved. */
    fun answer(context: Context, p: PushContent, answer: String) {
        val outcome = try { send(context, p.token, answer) } catch (_: Exception) { "offline" }
        val text = when (outcome) {
            "ok" -> if (answer == "done") (if (p.arabic) "تم ✓" else "Done ✓")
                else (if (p.arabic) "سنذكّرك بعد ساعة" else "Snoozed for 1 hour")
            "already" -> if (p.arabic) "تم الرد على هذا التذكير من قبل" else "This reminder was already answered"
            "offline" -> if (p.arabic) "تعذّر الحفظ. تحقق من الإنترنت وحاول مرة أخرى"
                else "Not saved. Check your internet and try again"
            else -> if (p.arabic) "تعذّر الحفظ. افتح OneSpace للرد" else "Not saved. Open OneSpace to answer"
        }
        val shown = p.copy(body = text)
        val builder = base(context, shown).setSilent(true)
        // Keep the buttons for a retry; the original text returns with the next alert.
        if (outcome == "offline") addButtons(context, builder, p)
        if (outcome == "ok" || outcome == "already") builder.setTimeoutAfter(6000)
        post(context, p.tag, builder)
    }

    private fun send(context: Context, token: String, answer: String): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val url = prefs.getString("url", null) ?: return "unavailable"
        val key = prefs.getString("key", null) ?: return "unavailable"
        val connection = URL("$url/rest/v1/rpc/push_reminder_action").openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = 4000
            connection.readTimeout = 4500
            connection.doOutput = true
            connection.setRequestProperty("apikey", key)
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use {
                it.write(JSONObject().put("p_token", token).put("p_action", answer).toString().toByteArray())
            }
            if (connection.responseCode !in 200..299) return "offline"
            return connection.inputStream.bufferedReader().use { it.readText() }.trim().trim('"')
        } finally {
            connection.disconnect()
        }
    }
}

class PushActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val answer = intent.getStringExtra("answer") ?: return
        val content = PushNotifications.fromIntent(intent) ?: return
        val pending = goAsync()
        val app = context.applicationContext
        Thread {
            try { PushNotifications.answer(app, content, answer) } finally { pending.finish() }
        }.start()
    }
}
