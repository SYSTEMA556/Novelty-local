package moe.l4ph.novelty

import android.app.Activity
import android.content.Intent
import android.os.Bundle

// ほかのアプリの「共有」の受け口（フォークで追加）。
// MainActivity で直接受けると、共有元のアプリの中にもう1つ画面ができてしまい、
// 読み上げと取り合いになる。ここで受けて、いつもの画面に渡す。
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val text = intent
            ?.takeIf { it.action == Intent.ACTION_SEND }
            ?.getStringExtra(Intent.EXTRA_TEXT)
        if (text != null) {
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
                    .putExtra(MainActivity.EXTRA_SHARED_TEXT, text.take(4000)),
            )
        }
        finish()
    }
}
