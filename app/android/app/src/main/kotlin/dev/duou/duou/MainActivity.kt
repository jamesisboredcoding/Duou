package dev.duou.duou

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.content.Intent
import android.provider.AlarmClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        chimeChannel()
        MethodChannel(engine.dartExecutor.binaryMessenger, "duou/phone").setMethodCallHandler { call, result ->
            try {
                result.success(run(call.arguments as Map<*, *>))
            } catch (e: ActivityNotFoundException) {
                result.error("unsupported", "The phone's clock app doesn't support that.", null)
            } catch (e: IllegalArgumentException) {
                result.error("bad_input", e.message, null)
            }
        }
    }

    /** The server picks one per notification by the Sounds setting; Android fixes a channel's sound when it's first made. */
    private fun chimeChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val chime = NotificationChannel("duou", "Duou", NotificationManager.IMPORTANCE_HIGH)
        chime.setSound(Uri.parse("android.resource://$packageName/${R.raw.duou_chime}"),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
        val quiet = NotificationChannel("duou_quiet", "Duou (silent)", NotificationManager.IMPORTANCE_HIGH)
        quiet.setSound(null, null)
        getSystemService(NotificationManager::class.java).createNotificationChannels(listOf(chime, quiet))
    }

    /** Does one phone tool call and says what happened, for Claude to read. */
    private fun run(a: Map<*, *>): String {
        fun int(k: String) = (a[k] as? Number)?.toInt()
        val label = (a["label"] as? String)?.takeIf { it.isNotBlank() }
        val hour = int("hour")
        val minute = int("minute")
        when (a["action"]) {
            "open_app" -> return openApp(a["app"] as? String ?: "")
            "set_alarm" -> {
                require(hour in 0..23 && minute in 0..59) { "hour 0-23 and minute 0-59 are required" }
                val days = (a["days"] as? List<*>)?.mapNotNull { (it as? Number)?.toInt() }?.filter { it in 1..7 }
                clock(Intent(AlarmClock.ACTION_SET_ALARM)
                    .putExtra(AlarmClock.EXTRA_HOUR, hour!!).putExtra(AlarmClock.EXTRA_MINUTES, minute!!)
                    .putExtra(AlarmClock.EXTRA_SKIP_UI, true)
                    .apply { label?.let { putExtra(AlarmClock.EXTRA_MESSAGE, it) } }
                    .apply { if (!days.isNullOrEmpty()) putExtra(AlarmClock.EXTRA_DAYS, ArrayList(days)) })
                return "Alarm set for %02d:%02d.".format(hour, minute)
            }
            "dismiss_alarm" -> {
                val i = Intent(AlarmClock.ACTION_DISMISS_ALARM)
                when {
                    label != null -> i.putExtra(AlarmClock.EXTRA_ALARM_SEARCH_MODE, AlarmClock.ALARM_SEARCH_MODE_LABEL).putExtra(AlarmClock.EXTRA_MESSAGE, label)
                    hour != null && minute != null -> i.putExtra(AlarmClock.EXTRA_ALARM_SEARCH_MODE, AlarmClock.ALARM_SEARCH_MODE_TIME)
                        .putExtra(AlarmClock.EXTRA_HOUR, hour).putExtra(AlarmClock.EXTRA_MINUTES, minute)
                    else -> i.putExtra(AlarmClock.EXTRA_ALARM_SEARCH_MODE, AlarmClock.ALARM_SEARCH_MODE_ALL)
                }
                clock(i)
                return "Asked the clock app to turn it off; it may ask the user to confirm."
            }
            "show_alarms" -> clock(Intent(AlarmClock.ACTION_SHOW_ALARMS))
            "set_timer" -> {
                val seconds = int("seconds")
                require(seconds in 1..86400) { "seconds must be 1 to 86400" }
                clock(Intent(AlarmClock.ACTION_SET_TIMER).putExtra(AlarmClock.EXTRA_LENGTH, seconds!!)
                    .putExtra(AlarmClock.EXTRA_SKIP_UI, true)
                    .apply { label?.let { putExtra(AlarmClock.EXTRA_MESSAGE, it) } })
                return "Timer started for $seconds seconds."
            }
            "dismiss_timer" -> clock(Intent(AlarmClock.ACTION_DISMISS_TIMER))
            "show_timers" -> clock(Intent(AlarmClock.ACTION_SHOW_TIMERS))
            else -> throw IllegalArgumentException("Unknown action ${a["action"]}")
        }
        return "Done."
    }

    private fun clock(i: Intent) = startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))

    /** Exact name first, then a name containing it; unknown names get the list of apps back so Claude can retry. */
    private fun openApp(name: String): String {
        val q = name.trim().lowercase()
        require(q.isNotEmpty()) { "app is required" }
        val apps = packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { it.loadLabel(packageManager).toString() to it.activityInfo.packageName }
        val hit = apps.firstOrNull { it.first.lowercase() == q || it.second == q } ?: apps.firstOrNull { it.first.lowercase().contains(q) }
        if (hit == null) throw IllegalArgumentException("No app called $name. Installed: ${apps.map { it.first }.sorted().joinToString()}")
        startActivity(packageManager.getLaunchIntentForPackage(hit.second)!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return "Opened ${hit.first}."
    }
}
