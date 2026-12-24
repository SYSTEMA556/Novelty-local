/// 表紙の絵を使えなかった理由を、読んで分かる日本語にする（フォークで追加）。
library;

/// [code] の説明。問い合わせのときに役立つよう、元の印も添える。
String coverErrorMessage(String code) => switch (code) {
  'image_type' => '絵として開けませんでした（$code）',
  'storage' => '端末に保存できませんでした。空き容量を確かめてください（$code）',
  _ => 'アプリの中で思わぬエラーが起きました（$code）',
};
