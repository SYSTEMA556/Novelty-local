# Novelty-local

端末の TXT・EPUB を本棚に並べて、画面を消しても VOICEVOX で小説を聴ける読書アプリです。

## 最新版をダウンロード

**[Android 版 APK を直接ダウンロード](https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local.apk)**

POCO F6 などの ARM64 端末向け。ダウンロードした `novelty-local.apk` を開いてインストールします。

**Windows 版**　[インストーラー](https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local-setup.exe) ｜ [展開して使う ZIP](https://github.com/SYSTEMA556/Novelty-local/releases/download/apk-latest/novelty-local-windows.zip)

[配布版の更新内容](https://github.com/SYSTEMA556/Novelty-local/releases/tag/apk-latest) ｜ [使い方と読み上げ設定](docs/novelty-local/README.md)

### 開発中の読み上げ機能を試す

[検証版のビルド一覧](https://github.com/SYSTEMA556/Novelty-local/actions/workflows/ci.yml?query=branch%3Afeature%2Fphase6-playback-review) ｜ [最新の枝で成功したビルド](https://github.com/SYSTEMA556/Novelty-local/actions/workflows/ci.yml?query=branch%3Afeature%2Fphase6-playback-review+is%3Asuccess)

最新の枝がビルド中の場合は、[テスト済みの前版（07f39bf）](https://github.com/SYSTEMA556/Novelty-local/actions/runs/51319345489) も利用できます。

1. GitHub にログインし、緑のチェックが付いた最新の実行を開きます。
2. ページ下部の **Artifacts** で `novelty-local-apk` または `novelty-local-windows` を選びます。
3. Android では ZIP を展開し、中の `app-release.apk` を開きます。

検証版は配布前の機能を含みます。更新前に読書記録をバックアップしてください。成果物の保存期間は14日です。

---

> [!NOTE]
> **このリポジトリは [L4Ph/Novelty](https://github.com/L4Ph/Novelty) に、端末内テキストの本棚と読み上げを足してみた個人用の試作フォーク「Novelty-local」です。**
> 元の Novelty とは別物です。不具合は元のリポジトリに報告しないでください。元のリポジトリへ Pull Request は送りません。
> 足した機能・使い方は [docs/novelty-local/README.md](docs/novelty-local/README.md)、開発者向けの設計は [ARCHITECTURE.md](docs/novelty-local/ARCHITECTURE.md) にあります。
> このフォークは、下の「最小限の権限」に加えて、フォルダの取り込み（すべてのファイルへのアクセス）と、画面を消しても読み上げを続けるための権限を使います。
> 読み上げの声に **VOICEVOX:四国めたん・ずんだもん・春日部つむぎ・ナースロボ＿タイプＴ**（ほか追加した声） を使用しています。同梱物のライセンスは [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) を見てください。

## Novelty-local で足した機能

元の Novelty（なろう・カクヨムのビューア）に、次のものを足しています。詳しくは [解説書](docs/novelty-local/README.md) を見てください。

- **端末内の本棚**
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
  - 台詞・地の文・感情に合わせた演技。読み方の辞書。英単語の読み（辞書 → kanalizer）。
  - 先の文を裏で作っておき（標準2文・全力5文）、作った声は端末に残して同じ文はすぐ流す（上限 100MB〜1GB）。
- **運転中**
  - ハンドルやイヤホンのボタン・通知・Android Auto で操作。ナビや電話と譲り合う。
  - 画面を消しても読み続ける。作品をまたぐ連続再生リスト（ローカルとなろう・カクヨムを混ぜられる）。
- **読書の記録**
  - 読了の印、星5つの評価、メモ、タグ（自動のタグもある）。
  - 「記録」タブ：読了冊数のスタンプカード・月ごとの冊数・タグの一覧。
- **一覧**
  - ランキングのカード表示。
  - 使っていないデータの整理。読書のデータ（記録・しおり・辞書など）の zip バックアップ。
- **Windows 版**
  - インストーラー付き。VOICEVOX と英単語の読みも同梱。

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
