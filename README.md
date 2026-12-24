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
  <a href="docs/novelty-local/README.md">使い方</a> ・
  <a href="https://github.com/SYSTEMA556/Novelty-local/releases/tag/apk-latest">最新版の情報</a> ・
  <a href="https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local-windows.zip">Windows 版 ZIP</a> ・
  <a href="docs/novelty-local/ARCHITECTURE.md">設計</a>
</p>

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
  - 読んだ本や評価の高い本の表紙を、30冊まで続けて選べる。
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
