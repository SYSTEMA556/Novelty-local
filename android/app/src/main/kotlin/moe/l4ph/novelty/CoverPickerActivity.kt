package moe.l4ph.novelty

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.TextUtils
import android.util.Base64
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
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
import java.net.URL
import kotlin.concurrent.thread
import org.json.JSONArray

/**
 * 表紙の絵を選ぶ画面（フォークで追加）。
 *
 * 画像検索のページをそのまま出し、押された絵だけを受け取って
 * [pickedFile] に置く。選ぶのは本人で、アプリが勝手に集めはしない。
 *
 * 何冊かまとめて頼まれたときは、1冊選ぶ（とばす）たびに次の本の検索を開く。
 *
 * 押した絵には、縮小した絵と、元の大きな絵の場所の両方が付いていることが多い。
 * 元の絵から順に試し、取れなければ縮小した絵を使う。
 */
class CoverPickerActivity : Activity() {
    private lateinit var web: WebView
    private lateinit var busy: View

    // 絵を取りに行っている間は、次の絵を押しても受け付けない
    @Volatile private var loading = false

    // 頼まれた本（検索のページと題名）と、今どこまで進んだか
    private var pages: List<Uri> = emptyList()
    private var titles: List<String> = emptyList()
    private var index = 0

    // 次の本の検索を頼んでから、そのページが始まるまで
    private var waiting = false
    private val picked = ArrayList<Int>()
    private val skipped = ArrayList<Int>()
    private lateinit var caption: TextView

    @SuppressLint("SetJavaScriptEnabled", "AddJavascriptInterface")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pages = intent.getStringArrayExtra(EXTRA_URLS).orEmpty().map(Uri::parse)
        titles = intent.getStringArrayExtra(EXTRA_TITLES).orEmpty().toList()
        if (pages.isEmpty() || pages.size != titles.size || !pages.all(::isSearchPage)) {
            finish()
            return
        }
        folder(this).deleteRecursively()
        folder(this).mkdirs()
        web = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            addJavascriptInterface(Bridge(), "NoveltyCover")
            webViewClient = object : WebViewClient() {
                override fun onPageStarted(view: WebView, url: String?, icon: Bitmap?) {
                    waiting = false
                }

                // 画面に出たらすぐ押せるように、読み終わる前にも仕掛けておく
                override fun onPageCommitVisible(view: WebView, url: String?) = ready(view)

                override fun onPageFinished(view: WebView, url: String?) = ready(view)

                // 検索のページから外へは出ない（絵を選ぶためだけの画面なので）
                override fun shouldOverrideUrlLoading(
                    view: WebView,
                    request: WebResourceRequest,
                ): Boolean = request.isForMainFrame && !isSearchPage(request.url)
            }
        }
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
        open()
    }

    private fun ready(view: WebView) {
        // 前の本のページが後から読み終わっても、数えない
        if (waiting) return
        view.evaluateJavascript(PICK_SCRIPT, null)
        loading = false
        busy.visibility = View.GONE
    }

    // 今の番の本の検索を開く
    private fun open() {
        caption.text =
            if (pages.size == 1) {
                "表紙にする絵を押してください"
            } else {
                "${index + 1} / ${pages.size}　${titles[index]}"
            }
        waiting = true
        web.loadUrl(pages[index].toString())
    }

    // 次の本へ。もう無ければ終わる
    private fun next(chosen: Boolean) {
        (if (chosen) picked else skipped).add(index)
        // 途中で戻るボタンを押されても、選んだ分は渡せるようにしておく
        setResult(
            RESULT_OK,
            Intent()
                .putExtra(EXTRA_PICKED, picked.toIntArray())
                .putExtra(EXTRA_SKIPPED, skipped.toIntArray()),
        )
        index++
        if (index >= pages.size) {
            finish()
            return
        }
        // 次のページが出るまで、前の本の絵を押せないようにする
        loading = true
        busy.visibility = View.VISIBLE
        open()
    }

    override fun onDestroy() {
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
            if (pages.size > 1) {
                // 絵を取りに行っている間に押されたら、その絵は使わずに次へ進む
                addView(label("とばす") { next(chosen = false) })
            }
            addView(label(if (pages.size > 1) "終わる" else "閉じる") { finish() })
        }
        val body = FrameLayout(this).apply {
            addView(web, FrameLayout.LayoutParams(MATCH, MATCH))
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
        if (loading || urls.isEmpty() || isFinishing) return
        loading = true
        busy.visibility = View.VISIBLE
        val agent = web.settings.userAgentString
        val at = index
        thread(name = "cover-pick") {
            val image = urls.firstNotNullOfOrNull { load(it, agent) }
            val saved = image != null && runCatching {
                pickedFile(this, at).writeBytes(image)
            }.isSuccess
            runOnUiThread {
                if (isFinishing || isDestroyed || at != index) return@runOnUiThread
                if (saved) {
                    next(chosen = true)
                } else {
                    loading = false
                    busy.visibility = View.GONE
                    Toast.makeText(
                        this,
                        "この絵は受け取れませんでした。別の絵を押してください",
                        Toast.LENGTH_LONG,
                    ).show()
                }
            }
        }
    }

    // 絵を1枚取ってくる。取れない・絵として開けないときは null
    private fun load(address: String, agent: String): ByteArray? = try {
        val bytes = when {
            address.startsWith("data:image/") -> Base64.decode(
                address.substringAfter("base64,", ""),
                Base64.DEFAULT,
            )
            address.startsWith("https://") -> download(address, agent)
            else -> null
        }
        bytes?.takeIf(::isImage)
    } catch (e: Exception) {
        Log.i(TAG, "image not available: $e")
        null
    }

    private fun download(address: String, agent: String): ByteArray {
        val connection = URL(address).openConnection() as HttpURLConnection
        connection.connectTimeout = TIMEOUT_MS
        connection.readTimeout = TIMEOUT_MS
        connection.setRequestProperty("User-Agent", agent)
        connection.setRequestProperty("Accept", "image/*")
        try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK) {
                throw IOException("status ${connection.responseCode}")
            }
            connection.inputStream.use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(1 shl 16)
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    output.write(buffer, 0, n)
                    if (output.size() > MAX_BYTES) throw IOException("too large")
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
        const val EXTRA_URLS = "urls"
        const val EXTRA_TITLES = "titles"
        const val EXTRA_PICKED = "picked"
        const val EXTRA_SKIPPED = "skipped"

        private fun folder(context: Context) = File(context.cacheDir, "cover_picks")

        /** [index] 番目の本に選ばれた絵を置く場所。 */
        fun pickedFile(context: Context, index: Int) = File(folder(context), "$index")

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
