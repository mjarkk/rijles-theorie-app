package nl.rijles.rijles_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Wakes on the alarm itself and on everything that clears or shifts alarms: reboot, update, new time or zone. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders(context).wake()
}

/** Keeps the whole plan in storage and only the first moment as a system alarm. */
class Reminders(private val context: Context) {
    private val store = context.getSharedPreferences("herinnering", Context.MODE_PRIVATE)
    private val notifications = context.getSystemService(NotificationManager::class.java)

    fun plan(items: List<Map<String, String>>?) {
        notifications.cancel(NOTIFICATION)
        save(items.orEmpty().map { JSONObject(it) })
        wake()
    }

    fun wake() {
        val now = Date()
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(now)
        val (due, coming) = load().partition { !moment(it).after(now) }
        // Due on an earlier day means the phone was off: too late to be useful.
        due.lastOrNull { it.getString("at").startsWith(today) }?.let(::show)
        save(coming)

        val alarms = context.getSystemService(AlarmManager::class.java)
        val alarm = PendingIntent.getBroadcast(
            context, 0, Intent(context, ReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val next = coming.minOfOrNull { moment(it).time }
        // setAndAllowWhileIdle may be an hour late. This one waits only while the phone lies
        // unused in doze, and then shows up as soon as it is picked up.
        if (next == null) alarms.cancel(alarm) else alarms.setWindow(AlarmManager.RTC_WAKEUP, next, WINDOW_MS, alarm)
    }

    private fun moment(item: JSONObject): Date =
        SimpleDateFormat("yyyy-MM-dd'T'HH:mm", Locale.ROOT).parse(item.getString("at"))!!

    private fun load(): List<JSONObject> {
        val items = JSONArray(store.getString("plan", "[]"))
        return List(items.length(), items::getJSONObject)
    }

    private fun save(items: List<JSONObject>) = store.edit().putString("plan", JSONArray(items).toString()).apply()

    private fun show(item: JSONObject) {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL, "Dagelijkse herinnering", NotificationManager.IMPORTANCE_DEFAULT),
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(
            context, 0, context.packageManager.getLaunchIntentForPackage(context.packageName),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val text = item.getString("text")
        notifications.notify(
            NOTIFICATION,
            builder
                .setSmallIcon(R.drawable.ic_herinnering)
                .setColor(context.getColor(R.color.bord))
                .setContentTitle(item.getString("title"))
                .setContentText(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }

    private companion object {
        const val CHANNEL = "herinnering"
        const val NOTIFICATION = 1

        /** The smallest window Android allows without the exact alarm permission. */
        const val WINDOW_MS = 10 * 60 * 1000L
    }
}
