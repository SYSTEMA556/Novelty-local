package moe.l4ph.novelty

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.TextUtils
import android.util.Base64
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import kotlin.concurrent.thread
import org.json.JSONArray
import org.json.JSONTokener

/**
 * 表紙の絵を選ぶ画面（フォークで追加）。
 *
 * 画像検索のページをそのまま出し、押された絵だけを受け取って
 * 端末の一時的な場所に置く。
 *
 * 何冊かまとめて頼まれたときは、1冊選ぶ（とばす）たびに次の本の検索を開く。
 * 「おまかせ」で頼まれたときは、検索の1枚目を、間をあけながら順に受け取る。
 *
 * 押した絵には、縮小した絵と、元の大きな絵の場所の両方が付いていることが多い。
 * 元の絵から順に試し、取れなければ縮小した絵を使う。
 */
class CoverPickerActivity : Activity() {
    /**
     * 頼まれた本と、今どこまで進んだか。
     *
     * 画面が作り直されても続きから進めるよう、画面の外に置く。
     */
    class Session(
        val pages: List<Uri>,
        val titles: List<String>,
        val auto: Boolean,
        private val onOutcome: (Map<String, Any?>) -> Unit,
    ) {
        var index = 0
        var stopped: String? = null
        private val outcomes = ArrayList<Map<String, Any?>>()

        // 1冊の結果。その場でも知らせる（途中で落ちても、済んだ分は残るように）
        fun add(path: String?, code: String?) {
            val outcome = mapOf(
                "index" to index,
                "path" to path,
                "code" to code,
            )
            outcomes.add(outcome)
            index++
            try {
                onOutcome(outcome)
            } catch (e: Exception) {
                Log.w(TAG, "outcome not delivered", e)
            }
        }

        fun result() = mapOf("outcomes" to outcomes, "stopped" to stopped)
    }

    private lateinit var session: Session
    private lateinit var web: WebView
    private lateinit var body: FrameLayout
    private lateinit var busy: View
    private lateinit var caption: TextView
    private val handler = Handler(Looper.getMainLooper())

    // 絵を取りに行っている間は、次の絵を押しても受け付けない
    private var loading = false

    // 次の本の検索を頼んでから、そのページが始まるまで
    private var waiting = false

    // 今の本の結果がもう出た（次の本を待っている）
    private var settled = false

    // 検索のたびに増える番号。遅れて届いた返事を見分ける
    private var step = 0
    private var openedAt = 0L

    // おまかせで、最初の絵を探し始めた時刻（まだなら0）
    private var lookingSince = 0L

    // 続けて断られた回数と、続けて絵が無かった回数
    private var refusals = 0
    private var empties = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // アプリごと片付けられたあとは、続きが分からないので閉じる
        val current = pending
        if (current == null || current.index >= current.pages.size ||
            current.pages.size != current.titles.size || !current.pages.all(::isSearchPage)
        ) {
            finish()
            return
        }
        session = current
        if (session.auto) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        busy = FrameLayout(this).apply {
            setBackgroundColor(0x66000000)
            isClickable = true
            visibility = View.GONE
            addView(
                ProgressBar(context),
                FrameLayout.LayoutParams(WRAP, WRAP, Gravity.CENTER),
            )
        }
        setContentView(layout())
        createWeb()
        open()
    }

    @SuppressLint("SetJavaScriptEnabled", "AddJavascriptInterface")
    private fun createWeb() {
        web = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            addJavascriptInterface(Bridge(), "NoveltyCover")
            webViewClient = Client()
        }
        body.addView(web, 0, FrameLayout.LayoutParams(MATCH, MATCH))
    }

    private inner class Client : WebViewClient() {
        override fun onPageStarted(view: WebView, url: String?, icon: Bitmap?) {
            waiting = false
        }

        // 画面に出たらすぐ押せるように、読み終わる前にも仕掛けておく
        override fun onPageCommitVisible(view: WebView, url: String?) = ready(view)

        override fun onPageFinished(view: WebView, url: String?) = ready(view)

        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: WebResourceError,
        ) {
            if (session.auto && request.isForMainFrame) fail("net_${error.errorCode}")
        }

        override fun onReceivedHttpError(
            view: WebView,
            request: WebResourceRequest,
            response: WebResourceResponse,
        ) {
            if (session.auto && request.isForMainFrame) fail("http_${response.statusCode}")
        }

        // ページを描く部分だけが落ちた。作り直して続ける（何もしないとアプリごと落ちる）
        override fun onRenderProcessGone(
            view: WebView,
            detail: RenderProcessGoneDetail,
        ): Boolean {
            if (view !== web) return true
            body.removeView(view)
            view.destroy()
            createWeb()
            if (!settled) fail("renderer")
            return true
        }

        // 検索のページから外へは出ない（絵を選ぶためだけの画面なので）
        override fun shouldOverrideUrlLoading(
            view: WebView,
            request: WebResourceRequest,
        ): Boolean = request.isForMainFrame && !isSearchPage(request.url)
    }

    // どこかで思わぬ失敗をしても、その本をとばして続ける
    private inline fun guarded(action: () -> Unit) {
        try {
            action()
        } catch (e: Exception) {
            Log.w(TAG, "unexpected failure", e)
            fail("internal_${e.javaClass.simpleName}")
        }
    }

    private fun ready(view: WebView) {
        // 前の本のページが後から読み終わっても、数えない
        if (waiting || settled || view !== web) return
        view.evaluateJavascript(PICK_SCRIPT, null)
        loading = false
        busy.visibility = View.GONE
        if (session.auto && lookingSince == 0L) {
            lookingSince = SystemClock.elapsedRealtime()
            look(step)
        }
    }

    // おまかせ：検索の1枚目が出るのを待って、受け取る
    private fun look(at: Int) {
        if (at != step || settled || loading || isFinishing) return
        val waited = SystemClock.elapsedRealtime() - lookingSince
        if (waited > LOOK_MS) {
            fail("no_image")
            return
        }
        // 検索結果の印が付いた絵を優先し、しばらく無ければ、ただの絵でもよしとする
        val script = "window.__noveltyFirst ? window.__noveltyFirst(${waited > PLAIN_MS}) : null"
        web.evaluateJavascript(script) { answer ->
            if (at != step || settled || loading) return@evaluateJavascript
            guarded {
                val value = JSONTokener(answer ?: "null").nextValue()
                if (value == "blocked") {
                    fail("blocked")
                } else if (value is JSONArray && value.length() > 0) {
                    fetch((0 until value.length()).map { value.getString(it) })
                } else {
                    handler.postDelayed({ guarded { look(at) } }, LOOK_AGAIN_MS)
                }
            }
        }
    }

    // 今の番の本の検索を開く
    private fun open() {
        step++
        settled = false
        waiting = true
        lookingSince = 0L
        openedAt = SystemClock.elapsedRealtime()
        val at = step
        val index = session.index
        val count = "${index + 1} / ${session.pages.size}"
        caption.text = when {
            session.auto -> "おまかせ $count　${session.titles[index]}"
            session.pages.size == 1 -> "表紙にする絵を押してください"
            else -> "$count　${session.titles[index]}"
        }
        if (session.auto) {
            // おまかせでは、絵を取りに行く間以外は幕をかけない
            loading = false
            busy.visibility = View.GONE
            // 何が起きても、この本で止まらないようにする
            handler.postDelayed({ if (at == step) fail("timeout") }, STEP_LIMIT_MS)
        }
        web.loadUrl(session.pages[index].toString())
    }

    // 今の本はうまくいかなかった
    private fun fail(code: String) {
        if (session.auto) {
            settle(null, code)
            return
        }
        loading = false
        busy.visibility = View.GONE
        if (code == "renderer") {
            open()
            return
        }
        Toast.makeText(
            this,
            "この絵は受け取れませんでした。別の絵を押してください（$code）",
            Toast.LENGTH_LONG,
        ).show()
    }

    // 今の本の結果を決めて、次の本へ。もう無ければ終わる
    private fun settle(path: String?, code: String?) {
        if (isFinishing || isDestroyed) return
        // 次の検索を待っている間の「とばす」は、次の本のもの
        if (settled && code != SKIPPED) return
        settled = true
        handler.removeCallbacksAndMessages(null)
        session.add(path, code)
        if (session.index >= session.pages.size) {
            finish()
            return
        }
        // 次のページが出るまで、前の本の絵を押せないようにする
        loading = true
        busy.visibility = View.VISIBLE
        if (!session.auto) {
            open()
            return
        }
        when {
            code == SKIPPED -> Unit
            code == "no_image" -> {
                empties++
                refusals = 0
            }
            code != null && REFUSED.containsMatchIn(code) -> refusals++
            else -> {
                empties = 0
                refusals = 0
            }
        }
        // 断られ続けているのに検索を送り続けない。残りは次の機会に回す
        if (refusals > BACKOFF_MS.size || empties >= MAX_EMPTIES) {
            session.stopped = if (empties >= MAX_EMPTIES) "many_empty" else code
            finish()
            return
        }
        val gap = if (refusals > 0) BACKOFF_MS[refusals - 1] else INTERVAL_MS
        val rest = openedAt + gap - SystemClock.elapsedRealtime()
        caption.text = "おまかせ ${session.index} / ${session.pages.size} 済み　" +
            if (refusals > 0) "混み合っているので ${gap / 1000}秒 休みます" else "次の検索まで待っています"
        handler.postDelayed({ guarded { open() } }, rest.coerceAtLeast(0))
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (::web.isInitialized) {
            (web.parent as? ViewGroup)?.removeView(web)
            web.destroy()
        }
        super.onDestroy()
    }

    private fun layout(): View {
        val space = (16 * resources.displayMetrics.density).toInt()
        val header = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(HEADER_COLOR)
            fun label(words: String, onClick: (() -> Unit)?) = TextView(context).apply {
                text = words
                setTextColor(Color.WHITE)
                textSize = 16f
                setPadding(space, space, space, space)
                if (onClick != null) setOnClickListener { onClick() }
            }
            caption = label("", null).apply {
                maxLines = 2
                ellipsize = TextUtils.TruncateAt.END
            }
            addView(caption, LinearLayout.LayoutParams(0, WRAP, 1f))
            if (session.pages.size > 1) {
                // 絵を取りに行っている間に押されたら、その絵は使わずに次へ進む
                addView(label("とばす") { settle(null, SKIPPED) })
            }
            addView(label(if (session.pages.size > 1) "終わる" else "閉じる") { finish() })
        }
        body = FrameLayout(this).apply {
            addView(busy, FrameLayout.LayoutParams(MATCH, MATCH))
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(HEADER_COLOR)
            addView(header, LinearLayout.LayoutParams(MATCH, WRAP))
            addView(body, LinearLayout.LayoutParams(MATCH, 0, 1f))
            // 時計や戻るボタンと重ならないようにする
            setOnApplyWindowInsetsListener { view, insets ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val bars = insets.getInsets(
                        WindowInsets.Type.systemBars() or
                            WindowInsets.Type.displayCutout() or
                            WindowInsets.Type.ime(),
                    )
                    view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                } else {
                    @Suppress("DEPRECATION")
                    view.setPadding(
                        insets.systemWindowInsetLeft,
                        insets.systemWindowInsetTop,
                        insets.systemWindowInsetRight,
                        insets.systemWindowInsetBottom,
                    )
                }
                insets
            }
        }
    }

    /** ページの中から、押された絵の場所の候補を受け取る。 */
    private inner class Bridge {
        @JavascriptInterface
        fun pick(candidates: String) {
            val urls = runCatching {
                val array = JSONArray(candidates)
                (0 until array.length()).map { array.getString(it) }
            }.getOrDefault(emptyList()).distinct().take(MAX_CANDIDATES)
            runOnUiThread { fetch(urls) }
        }
    }

    private fun fetch(urls: List<String>) {
        if (loading || settled || urls.isEmpty() || isFinishing) return
        loading = true
        busy.visibility = View.VISIBLE
        val agent = web.settings.userAgentString
        val at = step
        // 前の本の返事が遅れて書いても混ざらないよう、検索ごとに別の名前にする
        val file = File(folder(this), "$at")
        thread(name = "cover-pick") {
            var code: String? = "image_type"
            for (address in urls) {
                code = load(address, agent, file)
                if (code == null) break
            }
            val failure = code
            runOnUiThread {
                if (isFinishing || isDestroyed || at != step || settled) {
                    file.delete()
                    return@runOnUiThread
                }
                if (failure == null) settle(file.absolutePath, null) else fail(failure)
            }
        }
    }

    // 絵を1枚取ってきて [file] に置く。できたら null、だめなら理由の印を返す
    private fun load(address: String, agent: String, file: File): String? = try {
        val bytes = when {
            address.startsWith("data:image/") -> Base64.decode(
                address.substringAfter("base64,", ""),
                Base64.DEFAULT,
            )
            address.startsWith("https://") -> download(address, agent)
            else -> null
        }
        if (bytes == null || !isImage(bytes)) {
            "image_type"
        } else {
            try {
                file.parentFile?.mkdirs()
                file.writeBytes(bytes)
                null
            } catch (e: IOException) {
                Log.w(TAG, "image not stored", e)
                "storage"
            }
        }
    } catch (e: Throwable) {
        // 大きすぎて開けない（OutOfMemoryError）ときも、その絵だけをあきらめる
        Log.i(TAG, "image not available: $e")
        when (e) {
            is ImageFailure -> e.code
            is OutOfMemoryError -> "image_large"
            is SocketTimeoutException -> "image_timeout"
            is IOException -> "image_net"
            else -> "internal_${e.javaClass.simpleName}"
        }
    }

    private class ImageFailure(val code: String) : IOException(code)

    private fun download(address: String, agent: String): ByteArray {
        val connection = URL(address).openConnection() as HttpURLConnection
        connection.connectTimeout = TIMEOUT_MS
        connection.readTimeout = TIMEOUT_MS
        connection.setRequestProperty("User-Agent", agent)
        connection.setRequestProperty("Accept", "image/*")
        try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK) {
                throw ImageFailure("image_http_${connection.responseCode}")
            }
            connection.inputStream.use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(1 shl 16)
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    output.write(buffer, 0, n)
                    if (output.size() > MAX_BYTES) throw ImageFailure("image_large")
                }
                return output.toByteArray()
            }
        } finally {
            connection.disconnect()
        }
    }

    // 中身が絵か（「見つかりません」のページなどを表紙にしない）
    private fun isImage(bytes: ByteArray): Boolean {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        return bounds.outWidth >= MIN_SIDE && bounds.outHeight >= MIN_SIDE
    }

    companion object {
        /** いま頼まれている分。何百冊分は Intent に入りきらないことがあるので、ここに置く。 */
        var pending: Session? = null
            private set

        /** [session] を始める準備をする（前の残りは片付ける）。 */
        fun prepare(context: Context, session: Session) {
            folder(context).deleteRecursively()
            pending = session
        }

        /** 終わった分を受け取る。 */
        fun takeResult(): Map<String, Any?>? = pending?.result().also { pending = null }

        private fun folder(context: Context) = File(context.cacheDir, "cover_picks")

        private const val SKIPPED = "skipped"

        // おまかせの速さ。検索サイトに負担をかけないよう、1冊ごとに間をあける
        private const val INTERVAL_MS = 10_000L

        // 断られたら、だんだん長く休む。それでもだめなら終わる
        private val BACKOFF_MS = longArrayOf(30_000, 60_000, 120_000, 300_000)
        private val REFUSED = Regex("^(net_|http_|blocked|timeout)")
        private const val MAX_EMPTIES = 10
        private const val STEP_LIMIT_MS = 60_000L
        private const val LOOK_MS = 12_000L
        private const val LOOK_AGAIN_MS = 700L
        private const val PLAIN_MS = 5_000L

        private const val TAG = "CoverPicker"
        private const val HEADER_COLOR = 0xFF20282B.toInt()
        private const val MATCH = ViewGroup.LayoutParams.MATCH_PARENT
        private const val WRAP = ViewGroup.LayoutParams.WRAP_CONTENT
        private const val TIMEOUT_MS = 10_000
        private const val MAX_BYTES = 30 shl 20
        private const val MIN_SIDE = 60
        private const val MAX_CANDIDATES = 6

        private fun isSearchPage(uri: Uri): Boolean {
            val host = uri.host ?: return false
            return uri.scheme == "https" && (host == "bing.com" || host.endsWith(".bing.com"))
        }

        // 絵を押したら、ページの動きの代わりに、その絵の場所を渡す。
        // 絵の周りに「元の絵の場所」が書いてあれば、そちらを先に渡す。
        private val PICK_SCRIPT = """
            (function () {
              if (window.__noveltyCover) return;
              window.__noveltyCover = true;
              function sources(img) {
                var found = [];
                for (var e = img; e && e !== document.body; e = e.parentElement) {
                  var meta = e.getAttribute('m');
                  if (meta) {
                    try {
                      var data = JSON.parse(meta);
                      found.push(data.murl, data.turl);
                    } catch (_) {}
                  }
                  if (e.href) {
                    try {
                      var params = new URL(e.href, location.href).searchParams;
                      found.push(params.get('mediaurl'), params.get('imgurl'));
                    } catch (_) {}
                  }
                }
                found.push(img.currentSrc || img.src);
                return found.filter(Boolean);
              }
              // おまかせ用：検索の1枚目。plain なら、印の無いただの絵でもよい
              window.__noveltyFirst = function (plain) {
                if (document.querySelector(
                    '#b_captcha, .b_captcha, iframe[src*="captcha"], iframe[src*="challenge"]')) {
                  return 'blocked';
                }
                var images = document.querySelectorAll('img');
                var spare = null;
                for (var i = 0; i < images.length; i++) {
                  var box = images[i].getBoundingClientRect();
                  if (box.width < 60 || box.height < 60) continue;
                  var all = sources(images[i]);
                  var own = images[i].currentSrc || images[i].src;
                  if (all.length > (own ? 1 : 0)) return all;
                  if (!spare && images[i].naturalWidth >= 60 && box.height >= 80) spare = all;
                }
                return plain ? spare : null;
              };
              document.addEventListener('click', function (event) {
                var at = document.elementsFromPoint(event.clientX, event.clientY);
                for (var i = 0; i < at.length; i++) {
                  if (at[i].tagName !== 'IMG') continue;
                  var box = at[i].getBoundingClientRect();
                  if (box.width < 60 || box.height < 60) continue;
                  event.preventDefault();
                  event.stopImmediatePropagation();
                  NoveltyCover.pick(JSON.stringify(sources(at[i])));
                  return;
                }
              }, true);
            })();
        """.trimIndent()
    }
}
