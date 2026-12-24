# Novelty-local

<p align="center">
  <img src="docs/novelty-local/images/hero.png" alt="Novelty-local：読む。聴く。本棚・再生中・読書の記録の画面" width="100%">
</p>

<p align="center">
  スマホや PC にある小説（TXT・EPUB）と、なろう・カクヨムの作品を、<br>
  <b>読んで、そのまま声で聴ける</b>読書アプリです。
</p>

<p align="center">
  <a href="https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local.apk"><img src="docs/novelty-local/images/download-android.png" alt="Android 版 APK をダウンロード" height="56"></a>
  <a href="https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local-setup.exe"><img src="docs/novelty-local/images/download-windows.png" alt="Windows 版インストーラーをダウンロード" height="56"></a>
</p>

<p align="center">
  <a href="#最新アップデート">最新アップデート</a> ・
  <a href="#画面で見る">画面で見る</a> ・
  <a href="docs/novelty-local/README.md">使い方</a> ・
  <a href="https://github.com/SYSTEMA556/Novelty-local/releases/tag/apk-latest">最新版の情報</a> ・
  <a href="https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local-windows.zip">Windows 版 ZIP</a> ・
  <a href="docs/novelty-local/ARCHITECTURE.md">設計</a>
</p>

---

## 最新アップデート

**2026年12月24日 — 本棚をもっと自分らしく。聴きたいときに、すぐ聴けるように。**

今回の更新では、文庫本のような本棚と読み上げ画面を整えたうえで、表紙のカスタマイズや音声の事前生成、保存データの管理を充実させました。すでにお使いの方も、新しく使い始める方も、以下から変更点と操作方法を確認できます。

| 今回の主な改修 | 何ができるようになった？ |
|---|---|
| **表紙のカスタマイズ** | 画像検索で見つけた絵や端末の画像を、好きな本の表紙に設定 |
| **最大30冊の表紙を連続設定** | 最近読んだ本・評価の高い本・最近追加した本から、順番に表紙を選ぶ |
| **読み上げ音声の事前生成** | 30分・1時間・2時間・4時間分の VOICEVOX 音声を先に生成 |
| **本棚・プレイヤーのデザイン刷新** | 明朝体、文庫の装丁、紙の色、深い墨色と真鍮色、広い画面への対応 |
| **Web 小説の取り込み・保存管理** | URL の共有から作品を開く、ダウンロード間隔を調整、読んだ話の自動保存を切り替える |
| **安定性の改善** | 文字を大きくしても操作しやすく、読み上げ速度や作品選択などの不具合を修正 |

### 1. 好きな絵で、自分だけの本棚に

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <a href="docs/novelty-local/images/updates/2026-12-24/cover-picker.png"><img src="docs/novelty-local/images/updates/2026-12-24/cover-picker.png" alt="表紙を変えるメニュー。ネットで探す、端末の画像から選ぶ、ブラウザーで探す" width="250"></a><br>
      <b>好きな絵を表紙に</b><br>画像を選ぶだけで装丁を変更
    </td>
    <td width="50%" align="center" valign="top">
      <a href="docs/novelty-local/images/updates/2026-12-24/cover-batch.png"><img src="docs/novelty-local/images/updates/2026-12-24/cover-batch.png" alt="表紙をまとめて選ぶ。最近読んだ本、評価の高い本、最近追加した本の候補を選べる画面" width="250"></a><br>
      <b>表紙の連続設定</b><br>最大30冊を一度に選択
    </td>
  </tr>
</table>

**新機能：1タップで表紙を設定（Android）**

1. ローカル本棚の作品を長押しして「表紙を変える」を選びます。Web 小説の場合は作品画面の右上のメニューから選びます。
2. 「ネットで探す」を押すと、作品名と作者名を入力した画像検索がアプリ内で開きます。
3. 気に入った画像を1回押すと、そのまま表紙に設定されます。

端末に保存した画像から選ぶ方法は Windows でも利用できます。「元の表紙に戻す」で、アプリが自動生成した装丁に戻せます。設定した表紙は、本棚、再生画面、ミニプレイヤー、しおり、読書記録、通知に反映されます。

**新機能：最大30冊の表紙をまとめて選ぶ（Android）**

本棚の右上の︙から「表紙をまとめて選ぶ」を開きます。「最近読んだ本」「評価の高い本」「最近追加した本」のいずれかを選ぶと、表紙がまだ設定されていない本が最大30冊候補になります。1冊の表紙を選ぶと、自動で次の本に進みます。

合う画像がなければ「とばす」、途中で終了したいときは「終わる」を選択できます。とばした作品は次回の候補から外れ、設定済みの表紙は残ります。

> [!NOTE]
> 画像検索にはインターネット接続が必要です。選んだ画像は端末内に保存され、読書データのバックアップにも含まれます。画像の著作権に注意し、利用が認められた範囲でお楽しみください。

### 2. 聴く前に、音声を用意しておく

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <a href="docs/novelty-local/images/updates/2026-12-24/presynth.png"><img src="docs/novelty-local/images/updates/2026-12-24/presynth.png" alt="先に声を作っておく。30分、1時間、2時間、4時間の選択と、充電中だけ作る設定" width="250"></a><br>
      <b>読み上げ音声の事前生成</b>
    </td>
    <td width="50%" align="center" valign="top">
      <a href="docs/novelty-local/images/updates/2026-12-24/data-storage.png"><img src="docs/novelty-local/images/updates/2026-12-24/data-storage.png" alt="データとストレージ。バックアップ、自動保存、ダウンロード間隔の設定" width="250"></a><br>
      <b>保存容量・ダウンロード管理</b>
    </td>
  </tr>
</table>

**新機能：VOICEVOX 音声を先に生成**

通勤や移動中、音声が生成されるまで待つ時間を減らすため、聴く前に音声をまとめて作っておけます。

- 「再生中」画面の「先に作る」から、**30分・1時間・2時間・4時間**を選択。
- 現在の声、速度、配役、読み方の辞書で生成し、音声キャッシュに保存。
- Android では充電中だけ生成する設定があり、画面を消しても処理を継続できます。読み上げ中や電池が熱いときは休止し、キャッシュ上限に近づけば停止します。
- Windows ではアプリを開いている間に生成します。
- Web 小説は、続きの話も読み込んで準備します。

生成済みの音声を再利用できるため、準備を済ませた範囲は再生時の合成待ちが減ります。保存容量の目安は1時間あたり約165 MB（音声や設定によって変わります）。

**改善：自動保存とダウンロードの間隔**

「データとストレージ」から「読んだ話を自動で保存する」をオフにすると、以後は手動でダウンロードした話だけを保存する運用に切り替えられます。既に保存した話を一括削除する設定ではありません。

また、Web 小説の一括ダウンロードは1話ごとに **1・2・3・5秒** の間隔を設定できるようになりました。サイトへの負担にも配慮しています。

### 3. Web 小説との連携を強化

- **共有から開く（Android）**：ブラウザーなどから作品ページを共有し、「Novelty で開く」を選ぶとアプリ内の作品画面を開けます。なろうの話のURLでは、その話まで開きます。
- **年齢制限付きサイトの表示設定**：18歳以上の利用者が年齢確認のうえで有効にできる機能を追加。初期状態では無効です。無効に戻すと対象作品は各一覧から非表示になり、保存済みのデータは消去されません。
- **作品の取得や表示を改善**：1話だけの連載を短編と誤判定して本文を開けなかった問題、カクヨムのダウンロード一覧で題名が番号になる問題、別作品が誤って開く場合がある問題を修正しました。
- **ライブラリに追加する操作を明確化**：サイト自体への評価と混同しないよう、本棚への追加を分かりやすくしました。
- **ヘルプ・アプリ情報を整備**：このフォークの解説書、配布先、ライセンスや同梱物への案内を更新しました。

### 4. 文庫本のような、新しい読書空間（2026年12月23日〜24日）

<p align="center">
  <a href="docs/novelty-local/images/updates/2026-12-24/desktop-library.png"><img src="docs/novelty-local/images/updates/2026-12-24/desktop-library.png" alt="広い画面に合わせた本棚。続きを聴くカードと最近追加した作品を横並びにし、その下に本を5列表示" width="850"></a><br>
  <sub>PC向けの広い画面：再開カードと最近の本を横並びにし、一覧の表示領域を広く確保。</sub>
</p>

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <a href="docs/novelty-local/images/updates/2026-12-24/library-dark.png"><img src="docs/novelty-local/images/updates/2026-12-24/library-dark.png" alt="本棚のダークモード。墨色の背景と落ち着いた色の文庫本の表紙" width="250"></a><br>
      <b>落ち着いたダークモード</b>
    </td>
    <td width="50%" align="center" valign="top">
      <a href="docs/novelty-local/images/updates/2026-12-24/large-text.png"><img src="docs/novelty-local/images/updates/2026-12-24/large-text.png" alt="文字を拡大したスマートフォン用本棚。横にスクロールするタブと拡大表示された作品情報" width="250"></a><br>
      <b>文字を拡大しても使いやすい</b>
    </td>
  </tr>
</table>

- **作品ごとの装丁**：作者ごとの和の色に、作品名から決まる紙色・幾何学模様を組み合わせ、同じ作者の本も見分けやすくしました。明朝体の縦書き、控えめな影、背表紙を思わせる仕立てを採用。
- **読書と朗読に合った配色**：ライトテーマは温かみのある紙色、ダークテーマは深い墨色。プレイヤーには真鍮を思わせる金色の操作ボタンを採用しました。
- **本棚の見通し**：「続きを聴く」カードから再生を再開し、最近追加した本を横にスクロール。6列の高密度表示にも対応します。ローカルの検索とWeb小説の検索を分け、必要な操作だけを表示します。
- **朗読画面**：作品名、著者、現在の文章、再生位置、残り時間、前後30秒の操作をひとつの画面に集約。一時停止中や停止中の状態も分かるようにしました。
- **閲覧・読書記録・設定の統一**：紙色や余白、見出し、タグなどを整え、画面を切り替えても同じアプリとして使えるデザインにしました。
- **スマートフォンとPCに対応**：狭い画面、大きな文字、広い画面で配置を調整。文字を拡大した場合はライブラリのタブを横にスクロールして選択できます。

<p align="center">
  <a href="docs/novelty-local/images/updates/2026-12-24/ranking-cards.png"><img src="docs/novelty-local/images/updates/2026-12-24/ranking-cards.png" alt="本棚に合わせた紙色のランキングカード。作品名、ジャンル、紹介文が並ぶ" width="280"></a><br>
  <sub>「見つける」のランキングカードも紙色に統一し、作品を比較しやすく。</sub>
</p>

### 5. 読み上げの操作と安定性を向上

- 登場人物の名前を本文から検出する候補を増やし、台詞と地の文の読み分けを改善。
- 変更前の速度で生成した先読みが残らないようにし、速度変更後は新しい速度で先読みを再開。
- 再生中に変更した速さが、別の設定を変更したときに戻ってしまう不具合を修正。
- スリープタイマーが満了した後に、古い停止予約の表示が残らないように改善。
- 文字を大きくした場合も再生操作が押し出されにくいよう、表紙サイズと操作領域を調整。

### 検証・配布情報

この更新記録の対象ビルド：[`e0898e7`（2026年12月24日配布）](https://github.com/SYSTEMA556/Novelty-local/commit/e0898e78b5f8bf9aa5b4de0d7650b3c604611f07)。

| 検証項目 | 結果 |
|---|---|
| Flutter 静的解析 | 指摘 0 件 |
| 通常の自動テスト | 756 件成功（画面生成 25 件は別途実行） |
| 縦書きの自動テスト | 144 件成功 |
| 画面レンダリング | 25 画面成功 |
| Android APK | ビルド・配布成功 |
| Windows 版 | ビルド・インストーラー／ZIP の配布成功 |

[検証結果（GitHub Actions）](https://github.com/SYSTEMA556/Novelty-local/actions/runs/51517907032) ・ [画面生成結果](https://github.com/SYSTEMA556/Novelty-local/actions/runs/51517906956) ・ [全画面の画像](https://github.com/SYSTEMA556/Novelty-local/tree/cab08546d5aaa8ef6705018c1441b9a0bf82cbd4)

<sub>掲載画像は対象ビルドの自動テストで生成した実装画面です。テストデータを使用しています。ビルド・自動テストの成功は、すべての端末での実機動作を保証するものではありません。</sub>

> [!TIP]
> 次のアップデートでも、この「最新アップデート」の先頭に日付・追加機能・改善点・操作手順を追記し、過去の更新記録を残していきます。より詳しい使い方は [解説書](docs/novelty-local/README.md)、最新の配布ファイルは [ダウンロードページ](https://github.com/SYSTEMA556/Novelty-local/releases/tag/apk-latest) から確認できます。

---

## 画面で見る

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/novelty-local/images/player.png" alt="再生中の画面。大きな表紙、いま読んでいる文、シークバー、再生ボタン、速さ・スリープ・配役" width="270"><br>
      <b>🎧 再生中</b><br>30秒の戻し送り、速さ、スリープタイマー。操作はいつも画面の下に。
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/novelty-local/images/library.png" alt="本棚の画面。一番上に「続きを聴く」の札、その下に最近追加した作品と、文庫本ふうの表紙が並ぶ" width="270"><br>
      <b>📚 本棚</b><br>「続きを聴く」を押せば、すぐ続きから。表紙の色は作者ごとに決まります。
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/novelty-local/images/cast.png" alt="配役の画面。花子に四国めたんの声を割り当て、本文から見つけた名前の候補を出している" width="270"><br>
      <b>🎭 配役</b><br>登場人物ごとに声を決められます。話し手の名前は本文から候補を出します。
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/novelty-local/images/records.png" alt="記録の画面。読み終えた冊数のスタンプ、月ごとの冊数、タグ、最近読み終えた本" width="270"><br>
      <b>🏅 記録</b><br>スタンプ、星5つの評価、メモ、タグ。
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top">
      <img src="docs/novelty-local/images/ranking.png" alt="見つけるの画面。ランキングの作品が、本棚と同じ紙の色のカードで並ぶ" width="270"><br>
      <b>🔎 見つける</b><br>なろう・カクヨムのランキングと検索。あらすじの一文が載ったカードで選べます。
    </td>
    <td width="50%" align="center" valign="top">
      <img src="docs/novelty-local/images/settings.png" alt="閲覧設定の画面。上に見本があり、文字の大きさ・行間・色調を変えられる" width="270"><br>
      <b>🎨 閲覧設定</b><br>見本を見ながら、文字・行間・色調を調整。
    </td>
  </tr>
</table>

読み上げを始めると、本文の下に小さな再生バーが出ます。押すと「再生中」の画面が開きます。

<p align="center"><img src="docs/novelty-local/images/mini-player.png" alt="小さな再生バー。題名、いま読んでいる文、30秒戻す、再生、終える" width="420"></p>

<sub>画面は、青空文庫の作品名や、書き下ろしの架空の作品を使った見本のデータです。</sub>

## はじめかた

1. **入れる**：上のボタンから落として開きます。Android 版は ARM64 のスマホ向けです（POCO F6 で使うことを想定しています）。
2. **本を並べる**：「ライブラリ」→「ローカル」の ＋ から、小説の入ったフォルダを選びます。
3. **聴く**：本を開いて画面の真ん中をタップし、上のバーの読み上げボタンを押します。

> [!TIP]
> 新しい版を入れる前に、「その他」→「データとストレージ」から読書データをバックアップしておくと安心です。

## できること

- **📂 手元の本をそのまま**<br>.txt・.epub をフォルダごと。本文は写さず元の場所を読むので、取り込みが速い。Shift_JIS・EUC-JP・JIS・UTF-16 も読めます。
- **🗣 声の演技**<br>VOICEVOX の4人を同梱（ほかの声も追加できます）。台詞と地の文を読み分け、感情で声の調子を変えます。
- **⚡ 待たせない**<br>先の文を裏で作っておき、作った声は端末に残して使い回します。
- **🚗 画面を見ずに**<br>ハンドルやイヤホンのボタン・通知・Android Auto で操作。ナビや電話と譲り合い、画面を消しても続きます。
- **📋 続けて聴く**<br>手元の本となろう・カクヨムを混ぜた連続再生リスト。
- **🔤 正しく読む**<br>読み方の辞書、英単語のカタカナ読み。

<details>
<summary><b>足した機能をすべて見る</b></summary>

<br>

- **端末内の本棚**
  - 一番上に「続きを聴く」（再生ボタンですぐ続きから）と「最近追加した作品」。文庫本ふうの表紙で、色は作者ごと。
  - .txt・.epub をフォルダごと本棚に並べる（本文は写さず元の場所を読むので速い）。再スキャンで差分だけ更新し、無くなったファイルは外す。
  - Shift_JIS・EUC-JP・JIS・UTF-16 も読む。注記の掃除、全角半角、ルビの乱れの除去は選べる。
  - 作者・作品名を読み取る。ルールの追加・手直しもできる。題名からファイルの説明を外し、版違いを1枚にまとめる。
  - あいうえお順の見出し、グリッドとカード、作者ごとの一覧。
  - 並べ替え：おすすめ・文字数・残りの読書時間・評価・ジャンル。
- **読書画面**
  - 1行の文字数、色調、タップ位置、下のシークバー、下端の誤タップ防止。
  - 長押しのしおり（1作品3つまで）と「しおり」タブ。
- **読み上げ**
  - 端末の声、または VOICEVOX（4人を同梱。ほかの声も設定から公式配布元より追加）。
  - 全画面の「再生中」画面（表紙・いま読んでいる文・シークバー・30秒の戻し送り・速さ・スリープタイマー）と、下に出る小さな再生バー。
  - 台詞・地の文・感情に合わせた演技。登場人物ごとの声（作品ごとの配役。本文から話し手の名前を候補に出す）。
  - 読み方の辞書。英単語の読み（辞書 → kanalizer）。
  - 先の文を裏で作っておき（標準2文・全力は最大8文）、作った声は端末に残して同じ文はすぐ流す（上限は設定で変えられる。Windows 版も）。
  - 充電中に、30分〜4時間ぶんの声を先に作っておける。
- **運転中**
  - ハンドルやイヤホンのボタン・通知・Android Auto で操作。ナビや電話と譲り合う。
  - 画面を消しても読み続ける。作品をまたぐ連続再生リスト（ローカルとなろう・カクヨムを混ぜられる）。
- **読書の記録**
  - 読了の印、星5つの評価、メモ、タグ（自動のタグもある）。
  - 「記録」タブ：読了冊数のスタンプカード・月ごとの冊数・タグの一覧。
- **一覧**
  - ランキングのカード表示。
  - 好きな絵を表紙に。画像検索で絵を1回押すか、端末の画像から選ぶ（無料・登録なし）。
  - 読んだ本や評価の高い本の表紙を続けて選べる。「おまかせ」なら検索の1枚目が自動で表紙になる（最大500冊）。
  - 一括ダウンロードは1話ごとに間をあけ、サイトに負担をかけない（1〜5秒から選べる）。
  - 読んだ話の自動保存を切って、手動のダウンロードだけにもできる。
  - 使っていないデータの整理。読書のデータ（記録・しおり・辞書など）の zip バックアップ。
- **Windows 版**
  - インストーラー付き。VOICEVOX と英単語の読みも同梱。

くわしくは [解説書](docs/novelty-local/README.md) を見てください。

</details>

## このリポジトリについて

> [!NOTE]
> **[L4Ph/Novelty](https://github.com/L4Ph/Novelty) に、端末内テキストの本棚と読み上げを足した個人用のフォークです。**
> 元の Novelty とは別物です。不具合は元のリポジトリに報告しないでください。元のリポジトリへ Pull Request は送りません。

- **権限**：下の「最小限の権限」に加えて、フォルダの取り込み（すべてのファイルへのアクセス）と、画面を消しても読み上げを続けるための権限を使います。
- **声**：読み上げの声に **VOICEVOX:四国めたん・ずんだもん・春日部つむぎ・ナースロボ＿タイプＴ**（ほか追加した声） を使用しています。
- **ライセンス**：元の Novelty と同じく非商用です。同梱物は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)、本体は[下の「ライセンス」](#ライセンス)を見てください。

---

## 元プロジェクト Novelty の紹介

[![DeepWiki](https://img.shields.io/badge/DeepWiki-L4Ph%2FNovelty-blue.svg?logo=data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACwAAAAyCAYAAAAnWDnqAAAAAXNSR0IArs4c6QAAA05JREFUaEPtmUtyEzEQhtWTQyQLHNak2AB7ZnyXZMEjXMGeK/AIi+QuHrMnbChYY7MIh8g01fJoopFb0uhhEqqcbWTp06/uv1saEDv4O3n3dV60RfP947Mm9/SQc0ICFQgzfc4CYZoTPAswgSJCCUJUnAAoRHOAUOcATwbmVLWdGoH//PB8mnKqScAhsD0kYP3j/Yt5LPQe2KvcXmGvRHcDnpxfL2zOYJ1mFwrryWTz0advv1Ut4CJgf5uhDuDj5eUcAUoahrdY/56ebRWeraTjMt/00Sh3UDtjgHtQNHwcRGOC98BJEAEymycmYcWwOprTgcB6VZ5JK5TAJ+fXGLBm3FDAmn6oPPjR4rKCAoJCal2eAiQp2x0vxTPB3ALO2CRkwmDy5WohzBDwSEFKRwPbknEggCPB/imwrycgxX2NzoMCHhPkDwqYMr9tRcP5qNrMZHkVnOjRMWwLCcr8ohBVb1OMjxLwGCvjTikrsBOiA6fNyCrm8V1rP93iVPpwaE+gO0SsWmPiXB+jikdf6SizrT5qKasx5j8ABbHpFTx+vFXp9EnYQmLx02h1QTTrl6eDqxLnGjporxl3NL3agEvXdT0WmEost648sQOYAeJS9Q7bfUVoMGnjo4AZdUMQku50McDcMWcBPvr0SzbTAFDfvJqwLzgxwATnCgnp4wDl6Aa+Ax283gghmj+vj7feE2KBBRMW3FzOpLOADl0Isb5587h/U4gGvkt5v60Z1VLG8BhYjbzRwyQZemwAd6cCR5/XFWLYZRIMpX39AR0tjaGGiGzLVyhse5C9RKC6ai42ppWPKiBagOvaYk8lO7DajerabOZP46Lby5wKjw1HCRx7p9sVMOWGzb/vA1hwiWc6jm3MvQDTogQkiqIhJV0nBQBTU+3okKCFDy9WwferkHjtxib7t3xIUQtHxnIwtx4mpg26/HfwVNVDb4oI9RHmx5WGelRVlrtiw43zboCLaxv46AZeB3IlTkwouebTr1y2NjSpHz68WNFjHvupy3q8TFn3Hos2IAk4Ju5dCo8B3wP7VPr/FGaKiG+T+v+TQqIrOqMTL1VdWV1DdmcbO8KXBz6esmYWYKPwDL5b5FA1a0hwapHiom0r/cKaoqr+27/XcrS5UwSMbQAAAABJRU5ErkJggg==)](https://deepwiki.com/L4Ph/Novelty)

[![Release](https://img.shields.io/badge/Download-%E3%83%80%E3%82%A6%E3%83%B3%E3%83%AD%E3%83%BC%E3%83%89-084887)](https://github.com/L4Ph/Novelty/releases/latest)
[![Beta](https://img.shields.io/badge/Beta-%E5%8F%82%E5%8A%A0-0e34a0)](https://groups.google.com/g/novelty-app)

**モダンで、シンプルに。そして透明性高く。**

![縦書き読書画面](https://novelty.l4ph.moe/tategaki.webp)

「小説家になろう」「カクヨム」の作品を読むためにゼロから再設計された、Flutter製のクロスプラットフォーム小説ビューアーです。

## 概要

Noveltyは、最高の読書体験を提供するために開発された、**小説家になろう・カクヨムに対応**したクライアントアプリケーションです。
**オフラインファースト**の設計思想に基づき、ネットワーク接続が不安定な環境や圏外でも、保存されたライブラリからストレスなく読書を継続できます。

サイト抽象レイヤー（`NovelSource` / `NovelSite`）により、なろう・カクヨムを同じ操作感で利用でき、
将来のプロバイダ追加にも対応しています（[docs/architecture/multi_provider.md](docs/architecture/multi_provider.md)）。

複雑な要求や機能を削ぎ落とし、読書に集中できるシンプルさを追求しながら、現代の読書スタイルに求められる必須機能を備えています。

## 主な機能

### 読書体験の追求
*   **縦書き・横書きの完全対応**: 日本語の小説に最適な縦書き表示をサポートしています。好みに合わせて横書きへの切り替えも瞬時に行えます。
*   **詳細なカスタマイズ**: フォントサイズ、フォントの種類、行間などを自由に調整し、自分だけの最適な読書環境を構築できます。

### 快適な作品探索
*   **ランキング機能**: なろう・カクヨムの**プロバイダ切替**に対応。各サイトのランキング種別（日間・週間・月間など）から人気の作品を簡単に見つけられます。
*   **高度な検索**: キーワード、ジャンル、文字数、完結区分など、詳細な条件を指定して作品を検索可能です（なろう）。カクヨムはキーワード検索に対応しています。

### ライブラリとデータ管理
*   **オフライン閲覧**: 徹底したオフラインファースト設計により、作品を一度ダウンロードすれば、通信環境に依存せずいつでもどこでも読書を楽しめます。
*   **閲覧履歴の自動同期**: 読書の進捗は自動的に記録され、どこまで読んだかを忘れることはありません。
*   **バックアップと復元**: ライブラリや履歴データをファイルとしてエクスポート・インポートする機能を搭載しており、機種変更時も安心です。

### プライバシーとセキュリティ
*   **最小限の権限**: ユーザーのプライバシーを最大限尊重するため、**アプリケーションデータのバックアップおよび復元に必要なファイルアクセス権限以外、一切のデバイス権限（カメラ、位置情報、連絡先、マイクなど）を要求しません。**

## 技術スタック

本アプリケーションは、モダンで堅牢な技術選択に基づき開発されています。

*   **Framework**: Flutter
*   **Language**: Dart
*   **State Management**: Riverpod
*   **Routing**: GoRouter
*   **Database**: Drift (SQLite)
*   **API Client**: Dio
*   **CI/CD**: GitHub Actions

## 開発環境のセットアップ

### 前提条件
*   Flutter (stable channel)

### インストール手順

1.  **リポジトリのクローン**
    ```bash
    git clone https://github.com/L4Ph/Novelty.git
    cd Novelty
    ```


2.  **依存関係のインストール**
    ```bash
    flutter pub get
    ```

3.  **コード生成の実行**
    ```bash
    dart run build_runner build -d
    ```

### アプリケーションの実行

```bash
flutter run
```

## APIとドキュメント

本プロジェクトが利用するAPIや、データ構造に関するドキュメントはリポジトリ内に含まれています。

*   なろう小説API (小説情報・ランキング)
*   なろう小説HTML構造 (トップページ・本文ページ)

## コントリビューション

バグ報告、機能提案、プルリクエストなど、あらゆるコントリビューションを歓迎します。

## ライセンス

*   **アプリケーション本体**: [PolyForm Noncommercial 1.0.0](./LICENSE)
    *   非商用利用に限り、自由な再配布、改変を許可します。
*   **packagesディレクトリ**: [MIT License](./packages/LICENSE)
    *   商用利用を含む自由な利用が可能です。

---

*「小説家になろう」は株式会社ヒナプロジェクトの登録商標です。本アプリは非公式のクライアントアプリです。*
