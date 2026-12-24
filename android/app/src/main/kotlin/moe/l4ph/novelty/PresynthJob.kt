package moe.l4ph.novelty

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import java.io.File
import java.util.concurrent.CancellationException
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * 声を先に作っておく仕事（フォークで追加）。
 *
 * 頼まれた文を1つずつ [make] で作り、「作った声の保存」に入れていく。
 * 次のときは休む：電源につながっていない（充電中だけの設定のとき）・
 * 読み上げの最中・電池が熱い。休んでいる間は端末を起こし続けない。
 *
 * すでに作ってある文は [make] がすぐ返すので、途中で止まっても、
 * もう一度頼めば続きから作るのと同じになる。
 */
class PresynthJob(
    private val context: Context,
    private val title: String,
    private val total: Int,
    private val onlyCharging: Boolean,
    private val limitBytes: () -> Long,
    private val isListening: () -> Boolean,
    private val make: (Int) -> File,
) {
    // 状態の名前は Dart 側の PresynthState と同じ
    @Volatile private var state = if (onlyCharging) "waitingCharge" else "working"
    @Volatile private var done = 0
    @Volatile private var stopped = false
    @Volatile private var launched = false
    @Volatile private var worker: Thread? = null

    /** 進み具合が変わったときに呼ぶ（通知の書き換え用）。 */
    @Volatile var onChange: ((PresynthJob) -> Unit)? = null

    /** 終わったときに1回呼ぶ。 */
    @Volatile var onFinish: ((PresynthJob) -> Unit)? = null

    // 休んでいる間に起こすためのベル（電源がつながった・止められた）
    private val bell = Semaphore(0)

    fun status(): Map<String, Any> =
        mapOf("state" to state, "title" to title, "done" to done, "total" to total)

    /** 通知に出す文。 */
    fun label(): String = when (state) {
        "waitingCharge" -> "充電を始めると作り始めます（$done / $total 文）"
        "waitingPlayback" -> "読み上げが止まるのを待っています（$done / $total 文）"
        "cooling" -> "端末が熱いので休んでいます（$done / $total 文）"
        else -> "$done / $total 文"
    }

    fun title(): String = title

    fun progress(): Pair<Int, Int> = done to total

    val isEnded: Boolean get() = state in ENDED

    /** 止める。[force] なら、作っている途中のものも待たない（後片付けのとき）。 */
    fun stop(force: Boolean = false) {
        stopped = true
        if (!isEnded) state = "stopped"
        bell.release()
        if (force) worker?.interrupt()
    }

    @Synchronized
    fun launch() {
        if (launched || stopped) return
        launched = true
        worker = thread(name = "presynth", isDaemon = true) {
            state = try {
                work()
            } catch (e: Throwable) {
                Log.w(TAG, "presynth failed", e)
                "error"
            }
            onFinish?.invoke(this)
        }
    }

    /** 終わり方の名前を返す。 */
    private fun work(): String {
        val wake = (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "novelty:presynth")
            .apply { setReferenceCounted(false) }
        val plugged = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) = bell.release()
        }
        context.registerReceiver(plugged, IntentFilter(Intent.ACTION_POWER_CONNECTED))
        try {
            var bytes = 0L
            var failures = 0
            for (index in 0 until total) {
                var file: File? = null
                while (file == null) {
                    if (!awaitTurn(wake)) return "stopped"
                    // 万一ここで固まっても、端末を起こし続けないよう時間を切る
                    wake.acquire(WAKE_LIMIT_MS)
                    try {
                        file = make(index)
                        failures = 0
                    } catch (e: CancellationException) {
                        // 読み上げの移動・停止で一緒に取り消された。少し待って作り直す
                        bell.tryAcquire(300, TimeUnit.MILLISECONDS)
                    } catch (e: Exception) {
                        // 読めない文が1つあっても先へ進む。続けて失敗したら止める
                        Log.w(TAG, "presynth item $index failed", e)
                        if (++failures >= MAX_FAILURES) return "error"
                        break
                    }
                }
                done = index + 1
                bytes += file?.length() ?: 0L
                onChange?.invoke(this)
                // 上限いっぱいまで作ると、次に聴くところから消えてしまうので手前で止める
                if (done < total && bytes >= limitBytes() * 85 / 100) return "limit"
                if (context.cacheDir.usableSpace < MIN_FREE_BYTES) return "space"
            }
            return "done"
        } finally {
            if (wake.isHeld) wake.release()
            runCatching { context.unregisterReceiver(plugged) }
        }
    }

    // 作ってよい状態になるまで待つ。止められたら false
    private fun awaitTurn(wake: PowerManager.WakeLock): Boolean {
        val since = SystemClock.elapsedRealtime()
        while (true) {
            if (stopped) return false
            val battery = context.registerReceiver(
                null,
                IntentFilter(Intent.ACTION_BATTERY_CHANGED),
            )
            // 満充電や「80%で止める」設定でも、線がつながっていれば充電中とみなす
            val isPlugged = (battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
            // 0.1℃ 単位
            val heat = battery?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0
            // 一度休んだら、少し冷めるまで待つ（行ったり来たりしないように）
            val tooHot = heat >= if (state == "cooling") RESUME_HEAT else PAUSE_HEAT
            val next = when {
                onlyCharging && !isPlugged -> "waitingCharge"
                tooHot -> "cooling"
                isListening() -> "waitingPlayback"
                else -> "working"
            }
            val changed = next != state
            state = next
            if (changed) onChange?.invoke(this)
            if (next == "working") return true
            if (SystemClock.elapsedRealtime() - since > GIVE_UP_MS) return false
            if (wake.isHeld) wake.release()
            bell.drainPermits()
            if (stopped) return false
            bell.tryAcquire(if (next == "waitingPlayback") 10 else 60, TimeUnit.SECONDS)
        }
    }

    companion object {
        private const val TAG = "PresynthJob"
        private val ENDED = setOf("done", "limit", "space", "error", "stopped")
        private const val WAKE_LIMIT_MS = 5 * 60_000L
        private const val MAX_FAILURES = 5
        private const val MIN_FREE_BYTES = 500L shl 20
        private const val PAUSE_HEAT = 420
        private const val RESUME_HEAT = 390
        // 1日待っても充電されなければ、あきらめて片付ける
        private const val GIVE_UP_MS = 24 * 60 * 60_000L
    }
}
