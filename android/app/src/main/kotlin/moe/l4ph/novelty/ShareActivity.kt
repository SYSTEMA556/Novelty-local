package moe.l4ph.novelty

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import java.io.File
import java.io.IOException

// ほかのアプリの「共有」の受け口（フォークで追加）。
// MainActivity で直接受けると、共有元のアプリの中にもう1つ画面ができてしまい、
// 読み上げと取り合いになる。ここで受けて、いつもの画面に渡す。
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val shared = intent?.takeIf { it.action == Intent.ACTION_SEND }
        val hasImage = shared?.type?.startsWith("image/") == true && saveImage(shared)
        val text = shared?.getStringExtra(Intent.EXTRA_TEXT)
        if (shared != null && !hasImage && text == null) {
            Toast.makeText(this, "受け取れませんでした", Toast.LENGTH_SHORT).show()
        }
        if (hasImage || text != null) {
            startActivity(
                Intent(this, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    )
                    // 長い文章を渡されても困らないよう、頭だけ見る
                    .putExtra(MainActivity.EXTRA_SHARED_TEXT, text?.take(4000))
                    .putExtra(MainActivity.EXTRA_SHARED_IMAGE, hasImage),
            )
        }
        finish()
    }

    // 絵を読む許可はこの画面が閉じると消えるので、ここで写しておく
    private fun saveImage(shared: Intent): Boolean {
        val uri = streamOf(shared) ?: return false
        val target = imageFile(this)
        return try {
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(1 shl 16)
                    var total = 0L
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        total += n
                        if (total > MAX_IMAGE_BYTES) throw IOException("too large")
                        output.write(buffer, 0, n)
                    }
                }
                true
            } ?: false
        } catch (e: Exception) {
            Log.w("ShareActivity", "image copy failed", e)
            target.delete()
            false
        }
    }

    private fun streamOf(shared: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            shared.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            shared.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    companion object {
        private const val MAX_IMAGE_BYTES = 30L shl 20

        /** 受け取った絵を置く場所（いつも1枚だけ）。 */
        fun imageFile(context: Context): File = File(context.cacheDir, "shared_cover")
    }
}
