package moe.l4ph.novelty

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.SystemClock

/**
 * 声を先に作っている間、画面を消してもアプリを眠らせないための常駐サービス
 * （フォークで追加）。中身の仕事は [PresynthJob]、ここは通知を出すだけ。
 */
class PresynthService : Service() {
    private var lastNotifiedAt = 0L

    // 今受け持っている仕事（入れ替えたあと、前の仕事の知らせを無視するため）
    private var active: PresynthJob? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val bridge = VoicevoxBridge.current
        if (intent?.action == ACTION_STOP) {
            bridge?.stopPresynth()
            return START_NOT_STICKY
        }
        // 呼ばれたらすぐ通知を出す決まり（出さないとアプリごと止められる）
        showForeground(notification("準備しています", "", null))
        val job = bridge?.launchPresynth()
        synchronized(this) { active = job }
        if (job == null) {
            finish(null)
            return START_NOT_STICKY
        }
        job.onChange = { update(it) }
        job.onFinish = { finish(it) }
        // onFinish を付ける前に終わっていたとき
        if (job.isEnded) finish(job) else update(job)
        return START_NOT_STICKY
    }

    private fun showForeground(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    // 1文ごとに書き換えると多すぎるので、間をあける
    @Synchronized
    private fun update(job: PresynthJob) {
        if (active !== job) return
        val now = SystemClock.elapsedRealtime()
        val working = job.status()["state"] == "working"
        if (working && now - lastNotifiedAt < NOTIFY_INTERVAL_MS) return
        lastNotifiedAt = now
        manager().notify(
            NOTIFICATION_ID,
            notification(job.title(), job.label(), job.progress()),
        )
    }

    @Synchronized
    private fun finish(job: PresynthJob?) {
        if (active !== job) return
        active = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun manager() =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun notification(
        title: String,
        text: String,
        progress: Pair<Int, Int>?,
    ): Notification {
        manager().createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                "声づくり",
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
        val immutable = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(this, 0, it, immutable)
        }
        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, PresynthService::class.java).setAction(ACTION_STOP),
            immutable,
        )
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_charging)
            .setContentTitle("先に声を作っています")
            .setContentText(if (text.isEmpty()) title else "$title　$text")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .apply { progress?.let { (done, total) -> setProgress(total, done, false) } }
            .addAction(Notification.Action.Builder(null, "やめる", stop).build())
            .build()
    }

    companion object {
        private const val CHANNEL_ID = "moe.l4ph.novelty.presynth"
        private const val NOTIFICATION_ID = 5561
        private const val ACTION_STOP = "moe.l4ph.novelty.PRESYNTH_STOP"
        private const val NOTIFY_INTERVAL_MS = 5_000L

        fun start(context: Context) {
            context.startForegroundService(Intent(context, PresynthService::class.java))
        }
    }
}
