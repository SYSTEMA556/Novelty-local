package moe.l4ph.novelty

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// 読み上げを通知・車のボタンで操作できるよう、audio_service の Activity を土台にする
// （フォークで変更）。この土台では、画面を閉じてもアプリの中身（FlutterEngine）は
// 残って読み上げを続けるので、VOICEVOX も画面ではなくアプリ全体で1つを持つ。
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        if (voicevoxMessenger !== messenger) {
            voicevox?.dispose()
            voicevox = VoicevoxBridge(applicationContext, messenger)
            voicevoxMessenger = messenger
        }
        // 共有で渡された文字や絵は、Flutter 側の準備ができたら取りに来る
        shareChannel = MethodChannel(messenger, SHARE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> {
                        result.success(pendingShare)
                        pendingShare = null
                    }
                    "pickCovers" -> pickCovers(
                        call.argument<List<String>>("urls").orEmpty(),
                        call.argument<List<String>>("titles").orEmpty(),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
        }
        // 「最近使ったアプリ」から戻ったときは、前に渡された文字がもう一度届くので除く
        val fromHistory =
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!fromHistory) receiveShare(intent)
    }

    // 表紙の絵を選ぶ画面を開き、選ばれた絵の場所と、とばした本を返す
    private fun pickCovers(
        urls: List<String>,
        titles: List<String>,
        result: MethodChannel.Result,
    ) {
        coverResult?.success(null)
        coverResult = result
        @Suppress("DEPRECATION")
        startActivityForResult(
            Intent(this, CoverPickerActivity::class.java)
                .putExtra(CoverPickerActivity.EXTRA_URLS, urls.toTypedArray())
                .putExtra(CoverPickerActivity.EXTRA_TITLES, titles.toTypedArray()),
            REQUEST_COVER,
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_COVER) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        fun numbers(name: String) =
            (data?.getIntArrayExtra(name) ?: IntArray(0)).toList()
        val files = numbers(CoverPickerActivity.EXTRA_PICKED).associateWith {
            CoverPickerActivity.pickedFile(this, it).absolutePath
        }
        coverResult?.success(
            mapOf(
                "files" to files,
                "skipped" to numbers(CoverPickerActivity.EXTRA_SKIPPED),
            ),
        )
        coverResult = null
    }

    // もう開いているところへ共有された
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receiveShare(intent)
    }

    private fun receiveShare(intent: Intent) {
        // 絵の置き場所は決まっている（外から好きなファイルを指せないように）
        val image = ShareActivity.imageFile(this)
            .takeIf { intent.getBooleanExtra(EXTRA_SHARED_IMAGE, false) && it.exists() }
        val text = intent.getStringExtra(EXTRA_SHARED_TEXT)
        if (image == null && text == null) return
        // 画面を作り直したときに、もう一度開かないように外しておく
        intent.removeExtra(EXTRA_SHARED_TEXT)
        intent.removeExtra(EXTRA_SHARED_IMAGE)
        pendingShare = mapOf("text" to text, "image" to image?.absolutePath)
        // 画面を閉じても Flutter は動き続けていることがあるので、届いたことを毎回知らせる
        shareChannel?.invokeMethod("arrived", null)
    }

    // メモリが足りなくなってきたら、VOICEVOX の声のモデルを外して空ける
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= TRIM_MEMORY_RUNNING_LOW) voicevox?.trimMemory(level)
    }

    private var shareChannel: MethodChannel? = null

    companion object {
        const val EXTRA_SHARED_TEXT = "moe.l4ph.novelty.SHARED_TEXT"
        const val EXTRA_SHARED_IMAGE = "moe.l4ph.novelty.SHARED_IMAGE"
        private const val SHARE_CHANNEL = "novelty/share"
        private const val REQUEST_COVER = 7301

        // 絵を選び終わるのを待っている相手（画面が作り直されても返せるように）
        private var coverResult: MethodChannel.Result? = null
        private var pendingShare: Map<String, String?>? = null

        // VOICEVOX の読み上げ（フォークで追加）。画面を作り直しても使い回す
        private var voicevox: VoicevoxBridge? = null
        private var voicevoxMessenger: Any? = null
    }
}
