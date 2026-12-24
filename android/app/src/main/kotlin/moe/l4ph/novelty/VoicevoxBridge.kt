package moe.l4ph.novelty

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.app.ActivityManager
import android.os.BatteryManager
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import jp.hiroshiba.voicevoxcore.blocking.Onnxruntime
import jp.hiroshiba.voicevoxcore.blocking.OpenJtalk
import jp.hiroshiba.voicevoxcore.blocking.Synthesizer
import jp.hiroshiba.voicevoxcore.blocking.VoiceModelFile
import java.io.File
import java.util.concurrent.Callable
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.FutureTask
import java.util.concurrent.PriorityBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import java.util.zip.ZipInputStream

/**
 * VOICEVOX（端末の中で声を作る音声合成）と Flutter をつなぐ橋渡し。
 *
 * - 声の部品（辞書・声のモデル）は APK の assets/voicevox に同梱し、
 *   初回だけアプリの保存領域へ展開する（コアはファイルの場所を指定して読むため）
 * - 声を作る処理は重いので専用のスレッドで1つずつ行い、
 *   次に読む文を先に作っておく（先読み）ことで文と文の間の待ちを減らす
 * - 作った声（WAV）は MediaPlayer で鳴らし、鳴り終わったら Flutter に知らせる
 *
 * 開発者向けのメモ（フォークで追加）:
 * - チャンネル `novelty/voicevox` のメソッド:
 *   status / prepare / synthesize(text, styleId, speed, pitch, intonation, volume, fresh)
 *   / prefetch(..., ahead) / configure(performance) / cancelPending / lastTiming
 *   / play(path) / stop
 *   / models / extraDir / kanalize(words) / installModel(path, name, sha256) / removeModel(name)
 * - 声のモデルは2種類：APK に同梱したもの（assets/voicevox の .vvm）と、
 *   あとから公式の配布元から落としたもの（filesDir/voicevox/extra の .vvm）。
 *   ダウンロード自体は Dart 側が行い、ここでは中身の確かめ（SHA-256）と登録だけをする。
 * - 合成スレッドは1本。[PrioritizedTask] の優先度キューで、今読む文（NOW）を
 *   先読み（NOW + ahead）より先に処理する。実行中のタスクは取り消さない
 *   （コアの合成は途中で止められず、取り消すと同じ文を二度作ることになるため）。
 * - メモリ: 声のモデルは使うときに読み、同時に持つ数を標準2・全力3に制限する。
 *   ネイティブヒープが端末の総メモリの 1/9（全力は 1/6）を超えたら、
 *   いったん全部外して GC し、最後に使ったモデルだけ読み直す。
 *   onTrimMemory でも1つまで減らす。長い文は Dart 側で80文字までに分ける。
 * - インスタンスは MainActivity の companion でアプリ全体に1つ。Activity が
 *   作り直されても（画面を閉じても読み上げが続く間）使い回す。
 */
class VoicevoxBridge(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL).also {
        it.setMethodCallHandler(this)
    }
    private val main = Handler(Looper.getMainLooper())

    // 声を作る専用スレッド（コアは1つずつ使う）。
    // 「今読む文」を先読みより先に作れるよう、優先度順に取り出す。
    private val synthesisQueue = PriorityBlockingQueue<Runnable>()
    private val synthesisThread = ThreadPoolExecutor(
        1, 1, 0L, TimeUnit.MILLISECONDS, synthesisQueue,
    )
    private val taskSequence = AtomicLong()

    /** 優先度付きの仕事（数字が小さいほど先。同じなら頼まれた順）。 */
    private inner class PrioritizedTask<T>(
        val priority: Int,
        callable: Callable<T>,
    ) : FutureTask<T>(callable), Comparable<PrioritizedTask<*>> {
        private val sequence = taskSequence.incrementAndGet()

        @Volatile var started = false
            private set

        override fun run() {
            started = true
            super.run()
        }

        override fun compareTo(other: PrioritizedTask<*>): Int =
            compareValuesBy(this, other, { it.priority }, { it.sequence })
    }

    private fun <T> runOnSynthesis(priority: Int, block: () -> T): PrioritizedTask<T> =
        PrioritizedTask(priority, Callable { block() }).also { synthesisThread.execute(it) }

    // 結果を待つためのスレッド（メインスレッドを止めないため）
    private val waiters: ExecutorService = Executors.newCachedThreadPool()

    @Volatile private var synthesizer: Synthesizer? = null
    private var prepareFuture: Future<*>? = null

    // 作り直しに使う部品（使うスレッド数を変えるときに作り直す）
    private var onnxruntime: Onnxruntime? = null
    private var openJtalk: OpenJtalk? = null
    private var builtThreads = 0

    // 声の種類の番号 → その声が入っているモデルのファイル
    private val modelOfStyle = HashMap<Int, String>()

    // 読み込み済みのモデル（ファイル → ID）。使う声のモデルだけ読み込んでメモリを節約する
    private val loadedModels = LinkedHashMap<String, java.util.UUID>()

    /**
     * パフォーマンスモード。
     * 0: 標準（4コアまで使い、先読みは2文、モデルは使うものだけ読み込む）
     * 1: 全力（高速コア、判別できない場合は全コア・優先度高め・最大8文先まで作り溜め・全モデルを読み込んでおく）
     * 2: 充電中だけ全力
     */
    @Volatile private var performanceMode = 0

    // 作った声（または作っている途中）を、文と声の設定ごとに少しだけ覚えておく。
    // ファイルそのものは下の「声の保存場所」が持つので、ここから外しても消さない
    private val cache = object : LinkedHashMap<String, Future<File>>(8, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Future<File>>): Boolean =
            size > CACHE_SIZE
    }

    // ---- 声の保存場所（アプリを閉じても残る） ----
    //
    // 同じ文・同じ声・同じ速さなら、作り直さずにすぐ流す（少し戻って聴き直すとき、
    // 続きから再開したときに待たない）。上限を超えたら、長く使っていないものから消す。

    private val diskDir: File by lazy { File(context.cacheDir, DISK_DIR).apply { mkdirs() } }

    // 保存している声の合計（バイト）。-1 はまだ数えていない
    private val diskBytes = AtomicLong(-1)

    @Volatile private var diskLimitBytes = DISK_LIMIT_MB.toLong() shl 20

    private fun diskFileOf(request: SynthesisRequest): File {
        val digest = java.security.MessageDigest.getInstance("SHA-256")
            .digest("$DISK_VERSION|${request.key}".toByteArray())
        val name = digest.joinToString("") { "%02x".format(it) }
        return File(diskDir, "$name.wav")
    }

    private fun countDisk(): Long {
        val files = diskDir.listFiles { f -> f.name.endsWith(".wav") } ?: emptyArray()
        return files.sumOf { it.length() }.also { diskBytes.set(it) }
    }

    // 上限を超えていたら、長く使っていないもの（更新日時の古い順）から 9 割まで減らす
    private fun trimDisk() {
        val total = diskBytes.get().takeIf { it >= 0 } ?: countDisk()
        if (total <= diskLimitBytes) return
        val files = (diskDir.listFiles { f -> f.name.endsWith(".wav") } ?: return)
            .sortedBy { it.lastModified() }
        var size = files.sumOf { it.length() }
        val target = diskLimitBytes * 9 / 10
        for (file in files) {
            if (size <= target) break
            val length = file.length()
            if (file.delete()) size -= length
        }
        diskBytes.set(size)
    }

    private fun diskInfo(): Map<String, Any> {
        val files = diskDir.listFiles { f -> f.name.endsWith(".wav") } ?: emptyArray()
        val bytes = files.sumOf { it.length() }
        diskBytes.set(bytes)
        return mapOf(
            "bytes" to bytes,
            "files" to files.size,
            "limitBytes" to diskLimitBytes,
        )
    }

    private fun clearDisk() {
        synchronized(cache) {
            // 作っている途中のものは残す（出来上がったら、また保存される）
            cache.entries.removeAll { it.value.isDone }
        }
        diskDir.listFiles { f -> f.name.endsWith(".wav") }?.forEach { it.delete() }
        diskBytes.set(0)
    }

    private var player: MediaPlayer? = null
    private var playResult: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(
                mapOf("available" to hasBundledAssets(), "ready" to (synthesizer != null)),
            )
            "prepare" -> waitInBackground(result) { ensurePrepared(); true }
            // 入っている声のモデルの一覧（準備しなくても答えられる）
            "models" -> waitInBackground(result) {
                runOnSynthesis(PRIORITY_SETUP) {
                    runCatching { migrateOldCopies(voicevoxRoot(), bundledModels()) }
                    modelsInfo()
                }.get()
            }
            "extraDir" -> result.success(extraDir().absolutePath)
            // 英単語の読みの推測（合成とは別のスレッドで行う）
            "kanalize" -> {
                val words = call.argument<List<String>>("words") ?: emptyList()
                waitInBackground(result) { Kanalizer.convert(words) }
            }
            "installModel" -> {
                val path = call.argument<String>("path")!!
                val name = call.argument<String>("name")!!
                val sha256 = call.argument<String>("sha256")
                waitInBackground(result) { installModel(File(path), name, sha256) }
            }
            "removeModel" -> {
                val name = call.argument<String>("name")!!
                waitInBackground(result) { removeModel(name) }
            }
            "synthesize" -> {
                val request = SynthesisRequest.from(call)
                // 診断では、取っておいた声を使わず必ず作り直して速さを測る
                val fresh = call.argument<Boolean>("fresh") == true
                if (fresh) {
                    synchronized(cache) { cache.remove(request.key) }
                }
                waitInBackground(result) {
                    val watch = System.nanoTime()
                    val file = synthesize(request, PRIORITY_NOW, fresh = fresh).get()
                    lastWaitMs = (System.nanoTime() - watch) / 1_000_000
                    file.absolutePath
                }
            }
            "prefetch" -> {
                val request = SynthesisRequest.from(call)
                val ahead = call.argument<Int>("ahead") ?: 1
                // 準備が済んでいて、今のモードで作り溜める範囲のときだけ先に作る（待たない）
                if (synthesizer != null && ahead <= prefetchDepth()) {
                    synthesize(request, PRIORITY_NOW + ahead)
                }
                result.success(null)
            }
            // 声を先に作っておく（PresynthJob.kt）
            "presynthStart" -> startPresynth(call, result)
            "presynthStatus" -> result.success(presynth?.status())
            "presynthStop" -> {
                presynth?.stop()
                result.success(null)
            }
            "diskCache" -> waitInBackground(result) { diskInfo() }
            "clearDiskCache" -> waitInBackground(result) { clearDisk(); diskInfo() }
            "configure" -> {
                performanceMode = call.argument<Int>("performance") ?: 0
                call.argument<Int>("cacheMb")?.let { mb ->
                    diskLimitBytes = mb.coerceIn(50, 16384).toLong() shl 20
                    waiters.execute { runCatching { trimDisk() } }
                }
                // 準備済みなら、スレッド数の変更や全モデルの読み込みを裏で行う
                if (synthesizer != null) runOnSynthesis(PRIORITY_SETUP) { applyPerformance() }
                result.success(mapOf("fullPower" to isFullPower()))
            }
            "play" -> play(call.argument<String>("path")!!, result)
            "cancelPending" -> {
                cancelPending()
                result.success(null)
            }
            "lastTiming" -> result.success(
                mapOf(
                    "synthesisMs" to lastSynthesisMs,
                    "threads" to builtThreads,
                    "fastCores" to performanceCores,
                    "cores" to Runtime.getRuntime().availableProcessors(),
                    "waitMs" to lastWaitMs,
                    "audioMs" to lastAudioMs,
                    "nativeMb" to nativeMb(),
                    "peakNativeMb" to peakNativeMb,
                    "javaMb" to (Runtime.getRuntime().let { it.totalMemory() - it.freeMemory() } / (1024 * 1024)),
                    "limitMb" to nativeLimitMb(),
                    "refreshes" to refreshCount,
                ),
            )
            "stop" -> {
                stopPlayback()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // ---- 声を先に作っておく ----

    @Volatile private var presynth: PresynthJob? = null

    // 最後に鳴らし終えた時刻（文と文の間も「聴いている途中」とみなすため）
    @Volatile private var lastPlayedAt = 0L

    private fun isListening(): Boolean =
        player != null || SystemClock.elapsedRealtime() - lastPlayedAt < LISTENING_GRACE_MS

    private fun startPresynth(call: MethodCall, result: MethodChannel.Result) {
        val requests = (call.argument<List<Map<*, *>>>("items") ?: emptyList())
            .map { SynthesisRequest.from(it) }
        presynth?.stop()
        val job = PresynthJob(
            context = context,
            title = call.argument<String>("title") ?: "",
            total = requests.size,
            onlyCharging = call.argument<Boolean>("onlyCharging") != false,
            limitBytes = { diskLimitBytes },
            isListening = ::isListening,
        ) { index ->
            // 今読む文・先読みより後回しにする
            synthesize(requests[index], PRIORITY_PRESYNTH).get()
        }
        presynth = job
        try {
            PresynthService.start(context)
            result.success(null)
        } catch (e: Exception) {
            presynth = null
            result.error("presynth", e.message ?: e.toString(), null)
        }
    }

    /** 常駐サービスの準備ができたら呼ばれる。用意してあった声づくりを始める。 */
    fun launchPresynth(): PresynthJob? = presynth?.also { it.launch() }

    fun stopPresynth() {
        presynth?.stop()
    }

    fun dispose() {
        presynth?.stop(force = true)
        if (current === this) current = null
        stopPlayback()
        channel.setMethodCallHandler(null)
        synthesisThread.shutdownNow()
        waiters.shutdownNow()
    }

    // ---- 準備 ----

    private fun hasBundledAssets(): Boolean = runCatching {
        val files = context.assets.list(ASSET_DIR)?.toSet() ?: emptySet()
        files.contains(DICT_ZIP) && bundledModels().isNotEmpty()
    }.getOrDefault(false)

    // APK に同梱した声のモデル（CI で入れたものをそのまま使う）
    private fun bundledModels(): List<String> = runCatching {
        context.assets.list(ASSET_DIR)?.filter { it.endsWith(".vvm") }?.sorted()
    }.getOrNull() ?: emptyList()

    private fun voicevoxRoot(): File = File(context.filesDir, "voicevox").apply { mkdirs() }

    // あとから追加した声のモデルの置き場所
    private fun extraDir(): File = File(voicevoxRoot(), "extra").apply { mkdirs() }

    // モデルの中の声をすべて「声の種類 → ファイル」に登録する
    private fun registerStyles(file: File) {
        VoiceModelFile(file.absolutePath).use { model ->
            for (character in model.metas) {
                for (style in character.styles) {
                    modelOfStyle[style.id] = file.absolutePath
                }
            }
        }
    }

    private fun modelsInfo(): Map<String, Any> = mapOf(
        "bundled" to bundledModels(),
        "extra" to (extraDir().listFiles { f -> f.name.endsWith(".vvm") }
            ?.map { it.name }?.sorted() ?: emptyList<String>()),
    )

    private fun sha256Of(file: File): String {
        val digest = java.security.MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(1 shl 20)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /**
     * 落としたモデル [downloaded] を確かめて extra へ移し、使えるようにする。
     * 中身が壊れていたら（SHA-256 が違う・コアで開けない）消して失敗にする。
     */
    private fun installModel(downloaded: File, name: String, sha256: String?): Map<String, Any> {
        require(name.matches(Regex("[0-9]+\\.vvm"))) { "モデルの名前が正しくありません: $name" }
        try {
            if (sha256 != null) {
                val actual = step("ダウンロードの確認") { sha256Of(downloaded) }
                check(actual.equals(sha256, ignoreCase = true)) {
                    "ダウンロードしたファイルが壊れています（もう一度お試しください）"
                }
            }
            val target = File(extraDir(), name)
            // 合成スレッドで差し替える（読み込み中のモデルを横から消さないため）
            return runOnSynthesis(PRIORITY_SETUP) {
                unloadPath(target.absolutePath)
                target.delete()
                check(downloaded.renameTo(target)) { "モデルを置けませんでした" }
                if (synthesizer != null) {
                    try {
                        step("声のモデルの確認（$name）") { registerStyles(target) }
                    } catch (e: Exception) {
                        target.delete()
                        throw e
                    }
                }
                modelsInfo()
            }.get()
        } finally {
            downloaded.delete()
        }
    }

    // 追加したモデルを消す（同梱のものは消せない）
    private fun removeModel(name: String): Map<String, Any> =
        runOnSynthesis(PRIORITY_SETUP) {
            val target = File(extraDir(), name)
            unloadPath(target.absolutePath)
            modelOfStyle.entries.removeAll { it.value == target.absolutePath }
            target.delete()
            synchronized(cache) { cache.clear() }
            modelsInfo()
        }.get()

    private fun unloadPath(path: String) {
        val id = loadedModels.remove(path) ?: return
        runCatching { synthesizer?.unloadVoiceModel(id) }
    }

    // 以前の版は 2.vvm などを APK に同梱して filesDir/voicevox にコピーしていた。
    // 今の APK に入っていないモデルは、追加分として extra へ移して使い続ける
    // （落とし直さずに済むように）。
    private fun migrateOldCopies(root: File, bundled: List<String>) {
        val old = root.listFiles { f -> f.isFile && f.name.endsWith(".vvm") } ?: return
        for (file in old) {
            if (file.name in bundled) continue
            val target = File(extraDir(), file.name)
            if (target.exists()) file.delete() else file.renameTo(target)
        }
    }

    private fun ensurePrepared() {
        val future = synchronized(this) {
            prepareFuture ?: runOnSynthesis(PRIORITY_SETUP) { prepare() }.also { prepareFuture = it }
        }
        try {
            future.get()
        } catch (e: Exception) {
            // 失敗したら次の呼び出しでやり直せるようにする
            synchronized(this) { if (prepareFuture === future) prepareFuture = null }
            throw e
        }
    }

    private fun prepare() {
        if (synthesizer != null) return
        // 前回までに作った声の一時ファイルが残っていれば消す（ストレージを食わないよう）
        runCatching {
            context.cacheDir.listFiles { f -> f.name.startsWith("voicevox_") }
                ?.forEach { it.delete() }
        }
        val root = voicevoxRoot()
        val bundled = bundledModels()
        runCatching { migrateOldCopies(root, bundled) }
        val dictDir = File(root, "dict")
        val dictMarker = File(dictDir, ".done")
        if (!dictMarker.exists()) {
            step("辞書の展開") {
                dictDir.deleteRecursively()
                dictDir.mkdirs()
                unzipAsset("$ASSET_DIR/$DICT_ZIP", dictDir)
                dictMarker.writeText("ok")
            }
        }
        val modelFiles = bundled.map { name ->
            val target = File(root, name)
            val expected = assetLength("$ASSET_DIR/$name")
            if (!target.exists() || (expected >= 0 && target.length() != expected)) {
                step("声のモデルのコピー（$name）") { copyAsset("$ASSET_DIR/$name", target) }
            }
            target
        }
        // 辞書は展開先の中のフォルダ（open_jtalk_dic_utf_8-1.11）を使う
        val dictPath = dictDir.listFiles()?.firstOrNull { it.isDirectory }?.absolutePath
            ?: dictDir.absolutePath

        onnxruntime = step("ONNX Runtime の読み込み") { Onnxruntime.loadOnce().perform() }
        openJtalk = step("辞書の読み込み（$dictPath）") { OpenJtalk(dictPath) }
        // どの声がどのモデルに入っているかだけ先に調べる（読み込みは使うときに行う）
        for (file in modelFiles) {
            step("声のモデルの確認（${file.name}）") { registerStyles(file) }
        }
        // あとから追加したモデル（壊れているものは飛ばす）
        val extra = extraDir().listFiles { f -> f.name.endsWith(".vvm") }?.sortedBy { it.name }
        for (file in extra ?: emptyList()) {
            runCatching { registerStyles(file) }
                .onFailure { Log.w(TAG, "extra model ${file.name} skipped", it) }
        }
        step("音声合成の準備") { build(desiredThreads()) }
        Log.i(TAG, "VOICEVOX ready")
    }

    // 指定したスレッド数でコアを作り、読み込み済みだったモデルを読み込み直す
    private fun build(threads: Int) {
        val synth = Synthesizer.builder(onnxruntime!!, openJtalk!!)
            .cpuNumThreads(threads)
            .build()
        val paths = loadedModels.keys.toList()
        // 古いコアのモデルを外してから差し替える（コアのメモリは GC まで残るため）
        unloadDownTo(0)
        synthesizer = synth
        System.gc()
        builtThreads = threads
        for (path in paths) loadModel(path)
        Log.i(TAG, "VOICEVOX built with $threads threads")
    }

    private fun loadModel(path: String) {
        if (loadedModels.containsKey(path)) return
        val synth = synthesizer ?: return
        step("声のモデルの読み込み（${File(path).name}）") {
            VoiceModelFile(path).use { model ->
                synth.loadVoiceModel(model).perform()
                loadedModels[path] = model.id
            }
        }
    }

    // 声の種類に必要なモデルを読み込む（標準では、使わない声のモデルは外してメモリを空ける）
    private fun ensureModelFor(styleId: Int) {
        val path = modelOfStyle[styleId]
            ?: throw IllegalArgumentException("声の種類 $styleId が見つかりません")
        if (loadedModels.containsKey(path)) {
            // 最近使った順に並べ直す
            loadedModels[path]?.let { loadedModels.remove(path); loadedModels[path] = it }
            return
        }
        // 声のモデルは1つで数百MBのメモリを使うため、同時に読み込む数を絞る
        // （全部読み込むとメモリが足りずにアプリが落ちることがあった）
        val limit = if (isFullPower()) MAX_LOADED_MODELS_FULL else MAX_LOADED_MODELS_STANDARD
        unloadDownTo(limit - 1)
        loadModel(path)
    }

    // 使っていない順にモデルを外して、[keep] 個以下にする（合成スレッドで呼ぶ）
    private fun unloadDownTo(keep: Int) {
        while (loadedModels.size > keep.coerceAtLeast(0)) {
            val (oldPath, oldId) = loadedModels.entries.first().toPair()
            runCatching { synthesizer?.unloadVoiceModel(oldId) }
            loadedModels.remove(oldPath)
        }
    }

    /**
     * 端末のメモリが足りなくなってきたときに呼ばれる（MainActivity.onTrimMemory）。
     * 最後に使ったモデル1つだけを残して外し、取っておいた声も捨てる。
     */
    fun trimMemory(level: Int) {
        if (synthesizer == null) return
        Log.i(TAG, "trimMemory $level")
        runOnSynthesis(PRIORITY_SETUP) { unloadDownTo(1) }
        cancelPending()
    }

    // ---- メモリの見張り ----

    // 声を作るたびに、計算用のメモリ（ONNX Runtime の作業領域）が少しずつ膨らみ、
    // 数分読むとアプリが落ちることがあった。ネイティブ側のメモリが上限を超えたら、
    // 声のモデルを一度外して作業領域ごと手放し、最後に使ったモデルだけ読み込み直す。
    @Volatile private var refreshCount = 0

    private fun nativeMb(): Long = Debug.getNativeHeapAllocatedSize() / (1024 * 1024)

    // 端末のメモリの量に合わせた上限（8GB の端末で標準 約900MB・全力 約1300MB）
    private fun nativeLimitMb(): Long {
        val info = ActivityManager.MemoryInfo()
        runCatching {
            (context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
                .getMemoryInfo(info)
        }
        val totalMb = (info.totalMem / (1024 * 1024)).coerceAtLeast(2048)
        return if (isFullPower()) totalMb / 6 else totalMb / 9
    }

    // 合成スレッドで呼ぶ
    @Volatile private var peakNativeMb = 0L

    private fun watchMemory() {
        val used = nativeMb()
        if (used > peakNativeMb) peakNativeMb = used
        if (used < nativeLimitMb()) return
        val keep = loadedModels.keys.lastOrNull()
        Log.i(TAG, "native ${used}MB >= ${nativeLimitMb()}MB, refreshing models")
        unloadDownTo(0)
        // 古いものの後片付け（ネイティブのメモリは Java の GC で解放されるものがある）
        System.gc()
        @Suppress("DEPRECATION")
        System.runFinalization()
        if (keep != null) runCatching { loadModel(keep) }
        refreshCount++
        Log.i(TAG, "native after refresh ${nativeMb()}MB")
    }

    // ---- パフォーマンスモード ----

    private fun isCharging(): Boolean = runCatching {
        val status = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            ?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL
    }.getOrDefault(false)

    private fun isFullPower(): Boolean =
        performanceMode == 1 || (performanceMode == 2 && isCharging())

    private fun prefetchDepth(): Int = if (isFullPower()) PREFETCH_FULL else PREFETCH_STANDARD

    // 標準は4コアまで（熱と電池を抑える）、全力は速いコアの数だけ。
    //
    // スマホの CPU は速いコアと遅いコア（省電力用）の組み合わせ（big.LITTLE）。
    // ONNX Runtime は仕事を同じ量ずつ分けるので、遅いコアにも配ると
    // 速いコアが遅いコアの終わりを待つことになり、かえって遅くなる。
    // 例：Snapdragon 8s Gen 3（速い1＋中4＋省電力3）なら、8ではなく5にする。
    private fun desiredThreads(): Int {
        val fast = performanceCores
        return if (isFullPower()) fast else fast.coerceAtMost(4)
    }

    // 速いコアの数（一番速いコアの 3/4 以上の周波数まで上がるコア）。
    // 調べられなければ全コアとみなす
    private val performanceCores: Int by lazy {
        val all = Runtime.getRuntime().availableProcessors().coerceIn(1, 16)
        val freqs = (0 until all).mapNotNull { cpu ->
            runCatching {
                File("/sys/devices/system/cpu/cpu$cpu/cpufreq/cpuinfo_max_freq")
                    .readText().trim().toLong()
            }.getOrNull()
        }
        val top = freqs.maxOrNull()
        val count = if (top == null || freqs.size < all) {
            all
        } else {
            freqs.count { it * 4 >= top * 3 }
        }
        Log.i(TAG, "CPU: $all cores, fast=$count, max freqs=$freqs")
        count.coerceIn(1, all)
    }

    // 合成スレッドで呼ぶ：スレッド数が変わっていれば作り直す
    private fun applyPerformance() {
        if (synthesizer == null) return
        runCatching {
            val threads = desiredThreads()
            if (threads != builtThreads) build(threads)
        }.onFailure { Log.w(TAG, "performance change failed", it) }
    }

    // 声を作るスレッドの優先度（全力のときは音声処理並みに上げる）
    private fun applyThreadPriority() {
        val priority = if (isFullPower()) {
            Process.THREAD_PRIORITY_AUDIO
        } else {
            Process.THREAD_PRIORITY_DEFAULT
        }
        runCatching { Process.setThreadPriority(priority) }
    }

    // どの段階で失敗したかが分かるよう、段階の名前を付けて投げ直す
    private fun <T> step(name: String, block: () -> T): T = try {
        block()
    } catch (e: Throwable) {
        throw RuntimeException("$name に失敗: $e", e)
    }

    private fun assetLength(path: String): Long = runCatching {
        context.assets.openFd(path).use { it.length }
    }.getOrDefault(-1L)

    private fun copyAsset(path: String, target: File) {
        val tmp = File(target.parentFile, target.name + ".tmp")
        context.assets.open(path).use { input ->
            tmp.outputStream().use { output -> input.copyTo(output, 1 shl 20) }
        }
        tmp.renameTo(target)
    }

    private fun unzipAsset(path: String, dir: File) {
        ZipInputStream(context.assets.open(path).buffered()).use { zip ->
            var entry = zip.nextEntry
            while (entry != null) {
                val out = File(dir, entry.name)
                // 展開先の外へ書き出さない
                if (!out.canonicalPath.startsWith(dir.canonicalPath)) {
                    throw SecurityException("bad zip entry: ${entry.name}")
                }
                if (entry.isDirectory) {
                    out.mkdirs()
                } else {
                    out.parentFile?.mkdirs()
                    out.outputStream().use { zip.copyTo(it, 1 shl 20) }
                }
                entry = zip.nextEntry
            }
        }
    }

    // ---- 声を作る ----

    private data class SynthesisRequest(
        val text: String,
        val styleId: Int,
        val speed: Double,
        val pitch: Double,
        val intonation: Double,
        val volume: Double,
    ) {
        val key: String get() = "$styleId|$speed|$pitch|$intonation|$volume|$text"

        companion object {
            fun from(map: Map<*, *>) = SynthesisRequest(
                text = map["text"] as? String ?: "",
                styleId = (map["styleId"] as? Number)?.toInt() ?: 2,
                speed = (map["speed"] as? Number)?.toDouble() ?: 1.0,
                pitch = (map["pitch"] as? Number)?.toDouble() ?: 0.0,
                intonation = (map["intonation"] as? Number)?.toDouble() ?: 1.0,
                volume = (map["volume"] as? Number)?.toDouble() ?: 1.0,
            )

            fun from(call: MethodCall) = SynthesisRequest(
                text = call.argument<String>("text") ?: "",
                styleId = call.argument<Int>("styleId") ?: 2,
                speed = call.argument<Double>("speed") ?: 1.0,
                pitch = call.argument<Double>("pitch") ?: 0.0,
                intonation = call.argument<Double>("intonation") ?: 1.0,
                volume = call.argument<Double>("volume") ?: 1.0,
            )
        }
    }

    /**
     * 声を作る（同じ文・同じ設定なら、できているもの・作っている途中のものを使う）。
     *
     * [priority] が小さいほど先に作る。今読む文は [PRIORITY_NOW]、
     * n 文先の先読みは PRIORITY_NOW + n。作っている途中の仕事は取り消さない
     * （途中で捨てると、その分の計算が丸ごと無駄になるため）。
     */
    private fun synthesize(
        request: SynthesisRequest,
        priority: Int,
        fresh: Boolean = false,
    ): Future<File> = synchronized(cache) {
        cache[request.key]?.let { existing ->
            // 削除済み・失敗済みの結果を使い回さない。処理中の仕事は待たずに共有する。
            if (!existing.isDone) return existing
            val file = runCatching { existing.get() }.getOrNull()
            if (file != null && file.length() > WAV_HEADER_BYTES) return existing
            cache.remove(request.key)
        }
        // 前に作って保存してある声なら、そのまま使う（作り直さない）
        val saved = diskFileOf(request)
        if (!fresh && saved.length() > WAV_HEADER_BYTES) {
            saved.setLastModified(System.currentTimeMillis())
            val done = FutureTask(Callable { saved }).apply { run() }
            cache[request.key] = done
            return done
        }
        val future = runOnSynthesis(priority) {
            ensurePreparedOnSynthesisThread()
            applyThreadPriority()
            ensureModelFor(request.styleId)
            val synth = synthesizer ?: throw IllegalStateException("VOICEVOX is not ready")
            val query = step("読みの解析") {
                synth.createAudioQuery(request.text, request.styleId)
            }.apply {
                speedScale = request.speed
                pitchScale = request.pitch
                intonationScale = request.intonation
                volumeScale = request.volume
                prePhonemeLength = 0.05
                postPhonemeLength = 0.05
            }
            val started = System.nanoTime()
            val wav = step("声の合成") { synth.synthesis(query, request.styleId).perform() }
            lastSynthesisMs = (System.nanoTime() - started) / 1_000_000
            watchMemory()
            // 24kHz・16bit・モノラルの WAV（先頭 44 バイトはヘッダー）
            lastAudioMs = ((wav.size - 44).coerceAtLeast(0) / 48).toLong()
            // 書きかけのファイルを読まないよう、別名で書いてから名前を変える
            val target = diskFileOf(request)
            val partial = File(diskDir, "${target.name}.part")
            partial.writeBytes(wav)
            if (!partial.renameTo(target)) {
                partial.delete()
                throw java.io.IOException("音声ファイルを保存できませんでした")
            }
            if (diskBytes.get() >= 0) diskBytes.addAndGet(wav.size.toLong())
            waiters.execute { runCatching { trimDisk() } }
            target
        }
        cache[request.key] = future
        future
    }

    // 並んでいるだけでまだ始まっていない先読みを取り消す（移動・停止のとき）
    private fun cancelPending() = synchronized(cache) {
        val stale = cache.entries.filter { (_, f) ->
            f is PrioritizedTask<*> && f.priority > PRIORITY_NOW && !f.started && !f.isDone
        }.map { it.key }
        for (key in stale) cache.remove(key)?.cancel(false)
        synthesisQueue.removeIf { it is PrioritizedTask<*> && it.isCancelled }
    }

    // 処理時間の記録（診断で「声1秒を作るのに何秒かかるか」を見るため）
    @Volatile private var lastSynthesisMs = 0L
    @Volatile private var lastWaitMs = 0L
    @Volatile private var lastAudioMs = 0L

    // 準備は同じスレッドで行うため、ここでは待たずにその場で行う
    private fun ensurePreparedOnSynthesisThread() {
        if (synthesizer == null) prepare()
    }

    // ---- 鳴らす ----

    private fun play(path: String, result: MethodChannel.Result) {
        stopPlayback()
        val mp = MediaPlayer()
        try {
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            mp.setDataSource(path)
            mp.setOnCompletionListener { finishPlayback(it, true) }
            mp.setOnErrorListener { p, what, extra ->
                Log.w(TAG, "playback error $what/$extra")
                finishPlayback(p, false)
                true
            }
            player = mp
            playResult = result
            mp.setOnPreparedListener { ready ->
                if (player === ready) {
                    runCatching { ready.start() }.onFailure { finishPlayback(ready, false) }
                }
            }
            mp.prepareAsync()
        } catch (e: Exception) {
            Log.w(TAG, "playback failed", e)
            mp.release()
            player = null
            playResult = null
            result.error("play", e.message, null)
        }
    }

    private fun finishPlayback(mp: MediaPlayer, completed: Boolean) {
        if (player !== mp) return
        lastPlayedAt = SystemClock.elapsedRealtime()
        player = null
        mp.release()
        playResult?.success(completed)
        playResult = null
    }

    private fun stopPlayback() {
        val mp = player ?: return
        runCatching { mp.stop() }
        finishPlayback(mp, false)
    }

    // ---- 補助 ----

    private fun waitInBackground(result: MethodChannel.Result, block: () -> Any?) {
        waiters.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: java.util.concurrent.CancellationException) {
                // 移動・停止で取り消された先読み。失敗ではないので null を返す
                main.post { result.success(null) }
            } catch (e: Throwable) {
                val cause = (e as? java.util.concurrent.ExecutionException)?.cause ?: e
                Log.w(TAG, "VOICEVOX failed", cause)
                // 原因の連鎖を短くまとめて Flutter 側に見せる
                val chain = generateSequence(cause) { it.cause }
                    .take(4)
                    .joinToString("\n← ") { it.toString() }
                main.post { result.error("voicevox", cause.message ?: cause.toString(), chain) }
            }
        }
    }

    init {
        current = this
    }

    companion object {
        /** 今使っている橋渡し（常駐サービスから声づくりを頼むため）。 */
        @Volatile var current: VoicevoxBridge? = null
            private set

        private const val TAG = "VoicevoxBridge"
        const val CHANNEL = "novelty/voicevox"
        private const val ASSET_DIR = "voicevox"
        private const val DICT_ZIP = "open_jtalk_dic.zip"
        private const val CACHE_SIZE = 20
        private const val DISK_DIR = "tts_cache"
        // 声の作り方が変わったら上げる（前の版で作った声を使わないように）
        private const val DISK_VERSION = 1
        private const val DISK_LIMIT_MB = 300
        private const val WAV_HEADER_BYTES = 44L
        private const val PREFETCH_FULL = 8
        private const val PREFETCH_STANDARD = 2

        private const val PRIORITY_SETUP = 0
        private const val PRIORITY_NOW = 10
        private const val PRIORITY_PRESYNTH = 1000
        private const val LISTENING_GRACE_MS = 20_000L

        // 標準モードで同時に読み込んでおくモデルの数（メモリを抑える）
        private const val MAX_LOADED_MODELS_STANDARD = 2
        private const val MAX_LOADED_MODELS_FULL = 3

        // 同梱するモデルは CI（.github/workflows/ci.yml）で決める。
        //   0.vvm: 四国めたん・ずんだもん・春日部つむぎ　11.vvm: ナースロボ＿タイプＴ
        // ほかはアプリの設定画面から公式の配布元より追加する（voicevox_models.dart）。
    }
}
