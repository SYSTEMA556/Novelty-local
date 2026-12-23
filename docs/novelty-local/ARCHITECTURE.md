# Novelty-local 設計メモ（開発者向け）

フォーク「Novelty-local」で足した部分の設計をまとめたものです。元の Novelty の設計は
[docs/architecture/](../architecture/) と [docs/adr/](../adr/)、用語は [CONTEXT.md](../../CONTEXT.md) を見てください。
利用者向けのやさしい解説は [README.md](README.md) にあります。

## 1. 全体像

```mermaid
flowchart LR
  subgraph Device[端末のストレージ]
    TXT[元の .txt<br/>Shift_JIS / UTF-8 …]
  end
  subgraph Store[local_library/ ・ Isolate で処理]
    SCAN[folder_scan<br/>署名で差分判定]
    DEC[plain_text_novel_parser<br/>文字コード判別]
    META[work_meta_detector<br/>作者・作品名の推定]
    JSON[(index.json<br/>texts/&lt;id&gt;.txt<br/>positions.json …)]
  end
  subgraph UI[画面]
    LIB[local_library_view]
    READER[local_work_reader_page<br/>→ local_text_reader_page]
  end
  subgraph Speech[read_aloud/]
    DOC[SpeechDocument<br/>文に分割]
    DIR[speech_direction<br/>演技の推定]
    CTRL[ReadAloudController]
    ENG{SpeechEngine}
    TTS[FlutterTtsEngine]
    VV[VoicevoxEngine]
    MEDIA[ReadAloudMedia<br/>audio_service / audio_session]
  end
  KT[VoicevoxBridge.kt<br/>novelty/voicevox]

  TXT --> SCAN --> DEC --> META --> JSON
  JSON --> LIB --> READER
  READER --> DOC --> DIR --> CTRL --> ENG
  ENG --> TTS
  ENG --> VV --> KT
  CTRL <--> MEDIA
```

Web 小説（なろう・カクヨム）の読書画面 `novel_page.dart` も、同じ `ReadAloudController` と
`ReadAloudMedia` を使います。本文の描画は元の Novelty の `NovelContentView`（`narou_parser` の要素型）を
そのまま使い、ローカルのテキストもその要素型に変換してから渡します。

## 2. フォルダ構成と責務

フォークで足したコードは、元の Novelty の `screens/`・`widgets/`・`utils/` に混ぜず、
**機能ごとのフォルダ**にまとめています（元の Novelty のファイルは元の場所のまま）。
各フォルダの中は「ロジック（端末の機能に触らない・テストで固定）」と `ui/`（画面）に分けます。

```text
lib/
├── local_library/          端末内の本棚（.txt・.epub）
│   ├── data/               作品の型・保存（JSON と本文ファイル）・Riverpod の状態
│   ├── import/             取り込み・再スキャン（folder_scan）、EPUB の読み取り
│   ├── meta/               作者・作品名の読み取り（ルール・推定・表示用の題名・あいうえお順）
│   └── ui/                 本棚・読書画面・取り込み・取り込みと整理・ルール編集
├── reading_records/        読書の記録（読了・評価・メモ・タグ、自動タグ）
│   └── ui/                 記録シート・「記録」タブ（スタンプ・月ごと・タグ一覧）
├── bookmarks/              長押しのしおり（Web 小説の分。ローカルは positions.json）
│   └── ui/                 しおりシート・「しおり」タブ
├── read_aloud/             読み上げ（文への分割・演技・再生の状態機械・メディア操作）
│   ├── playlist/           連続再生リスト（作品をまたいで読み続ける）
│   ├── pronunciation/      読み方の辞書・英単語の読み（辞書 → kanalizer）
│   ├── voicevox/           VOICEVOX（Android は Kotlin、Windows は FFI。窓口は voicevox_native）
│   └── ui/                 読み上げバー・辞書シート・連続再生リストのシート
├── reader/                 読書画面の共通部品（ページ送り・位置バー・タップ位置・行の長さ・
│                           色調・Web 小説の話の中の位置）
├── text/                   文字コード（Shift_JIS・EUC-JP・JIS・UTF-16）・本文の解析・全角半角
├── backup/                 フォークで足したデータのバックアップ（zip）
└── theme/                  見た目の決まり（余白・角の丸み・カードの色・テーマ）
```

| 層 | 例 | 責務 | 端末の機能 |
|---|---|---|---|
| 永続化 | `local_library/data/local_library_store.dart` | JSON・本文ファイルの読み書き、取り込み・再スキャンの段取り | ファイルのみ |
| 純粋ロジック | `local_library/import/folder_scan.dart` | 差分の判定（`planScan`）、元ファイルの読み込みと UTF-8 化 | ファイルのみ |
| 純粋ロジック | `local_library/meta/work_meta_detector.dart`・`meta_rules.dart` | 作者・作品名の推定ルール | なし |
| 状態 | `local_library/data/local_library_providers.dart` | Riverpod の `AsyncNotifier` 群（手書き、コード生成なし） | なし |
| 純粋ロジック | `text/plain_text_novel_parser.dart` | 文字コード判別・本文の掃除・ルビ解析 | なし |
| 純粋ロジック | `reading_records/book_tags.dart` | 自動のタグ（文字数・作者名・ファイル名・本文の言葉） | なし |
| 純粋ロジック | `read_aloud/speech_document.dart`・`speech_direction.dart` | 文への分割、演技（役割・感情・間）の推定 | なし |
| 純粋ロジック＋保存 | `read_aloud/voice_cast.dart` | 作品ごとの配役。地の文から話し手を見分ける（当てられない台詞は台詞用の声） | SharedPreferences（`reader.cast.v1`） |
| 索引 | `local_library/data/shelf_index.dart` | 連続再生で1冊だけ引くための SQLite 索引（`works.json` から作り直せる） | SQLite・Isolate |
| 状態機械 | `read_aloud/read_aloud_controller.dart` | 再生・一時停止・移動、先読み、世代管理 | 静的フック経由のみ |
| 純粋ロジック | `read_aloud/read_aloud_remote.dart` | ボタン・割り込みを操作に置き換える規則 | なし |
| 端末連携 | `read_aloud/read_aloud_media.dart` | メディアセッション・音のフォーカス | audio_service / audio_session |
| 端末連携 | `read_aloud/voicevox/voicevox_engine.dart` ↔ `VoicevoxBridge.kt` / `voicevox_desktop.dart` | VOICEVOX の合成と再生 | MethodChannel / FFI |
| 永続化 | `backup/novelty_local_backup.dart` | `reader/`・`local_library/` の JSON を zip に | ファイルのみ |

「純粋ロジック」の層は端末の機能に触らず、`flutter test` だけで振る舞いを固定しています。
端末連携の層は薄く保ち、判断はすべて純粋ロジックの層に寄せています。
テスト（`test/`）も同じフォルダ構成です。

## 3. 保存先

`getApplicationDocumentsDirectory()/local_library/`：

| ファイル | 中身 | 備考 |
|---|---|---|
| `index.json` | 作品一覧（`LocalWork`） | |
| `texts/<id>.txt` | 本文の写し | 「ファイルを選んで取り込む」作品だけ。フォルダの作品は写さず `sourcePath` の元のファイルを読む（ADR-0007） |
| `positions.json` | 読書位置・しおり | 表示方式ごとの位置と、読み上げ位置（`ttsOffset`） |
| `rules.json` / `authors.json` | 作者の読み取りルール / 表示名と読み | |
| `sources.json` | 再スキャン用に覚えたフォルダと、ファイルごとの署名 | |
| `playlist.json` / `text_options.json` | 連続再生リスト / 読み込み設定 | |

`getApplicationDocumentsDirectory()/reader/`：

| ファイル | 中身 |
|---|---|
| `reading_journal.json` | 読書の記録（読了・評価・メモ・タグ）。鍵はローカルが作品 ID、Web が `web:<サイト>:<id>` |
| `web_pins.json` / `web_positions.json` | Web 小説のしおり / 話の中の位置 |
| `reading_dictionary.json` | 読み方の辞書 |

`sources.json` と `texts/` 以外は、データとストレージの「読書のデータを保存」で zip にできます
（`backup/novelty_local_backup.dart`）。

約束ごと:

- **書き込みは原子的**：一時ファイルに書いてから rename（`_writeAtomically`）。
- **作品 ID = ファイル名の FNV ハッシュ**：同じ名前のファイルを取り込み直しても、しおりが残る。
- **本文の掃除・表記ゆれは表示のときに適用**する（設定を切り替えられるように）。
- **フォルダの作品は元のファイルを読む**：取り込みは冒頭だけを読んで索引を作り、文字数は見積もってから裏で数え直す。
  再スキャンで無くなったファイルは本棚から外す（読書位置・記録は残す）。

## 4. スレッドと Isolate

- 取り込み・再スキャン・UTF-8 化・本文の解析・読み仮名の辞書の展開は `Isolate.run` で行います。
- `Isolate.run` に渡すクロージャは**必ずトップレベル関数を経由**します。メソッドの中で
  クロージャを作ると `this`（ストアや Riverpod の参照）をつかみ、Isolate に送れずに落ちるためです。
- VOICEVOX の合成は Kotlin 側の専用スレッド1本で行います（優先度キュー）。

## 5. 読み上げ

### 5-1. 再生ループ

`ReadAloudController._loop` は文ごとに `apply（声の調整）→ speak → 次の文を prefetch` を繰り返します。

- **世代番号**：再生・移動・停止のたびに `_generation` を進め、`await` から戻るたびに比べます。
  古いループは何もせずに抜けるので、ロックが要りません。
- **読み方の辞書は音声にだけ効く**：`ReadingDictionary.apply` で置き換えるのはエンジンに渡す文字列だけで、
  `SpeechSegment` の文字位置（しおり・読書位置の基準）は変えない。長い表記から1回だけ置き換える。
- **一時停止は文の頭から再開**：端末の音声合成も VOICEVOX も、文の途中からは再開できないためです。
- **先読みの順番**：今の文を頼んでから、次の文の先読みを送ります。逆にすると、VOICEVOX の
  キューで今の文が先読みの後ろに回ります。

### 5-2. VOICEVOX

- コアは `voicevox_core` 0.17.1 の Java API、ONNX Runtime 1.23.2、Open JTalk の辞書を CI で取得して APK に同梱します。
  同梱する声のモデルは 0・11 の `.vvm` です。ほかは設定から公式の配布元より落とし、SHA-256 で照合します。
- メモリの扱いは `VoicevoxBridge.kt` の先頭のコメントにまとめています。要点は次の4つです。
  1. 声のモデルは使うときに読み込みます。
  2. 同時に持つモデルは2〜3個までです。
  3. ネイティブヒープを監視します。
  4. Dart 側で長い文を80文字までに分けます。
  過去に、長時間の読み上げでネイティブのメモリ不足（scudo）で落ちていたことへの対策です。
- VOICEVOX が使えないときは、そのセッションの間は端末の音声合成に切り替えます。切り替えるときは、
  端末の声の設定を先に適用してから読みます（適用前に読むと、文が一瞬で飛ばされるため）。

### 5-3. 画面の外からの操作（運転中）

- `ReadAloudController` は端末の機能を知りません。読み始めと後始末のときに静的フック
  （`onStartedPlaying` / `onDisposed`）を呼ぶだけです。`ReadAloudMedia.init()` がフックを登録します。
- **割り込みの規則**は `ReadAloudRemote` にあり、テストで固定しています。
  - ナビの案内（duck）と電話（pause）：止めて、終わったら同じ文から再開します。
  - 他のアプリに音を取られたとき（unknown）とユーザーが止めたとき：再開しません。
  - Bluetooth が切れたとき：止めます。
  - `AudioSessionConfiguration.speech()` は `androidWillPauseWhenDucked: true` なので、
    OS は自動で音量を下げず、知らせだけを送ってきます。
- **フォアグラウンドサービスを切らさない**：画面が消えている間は、Android 12 以降、
  フォアグラウンドサービスを新しく始められません。次のように扱います。
  - 一時停止中もサービスは止めません（`androidStopForegroundOnPause: false`）。
  - 話・作品の切り替わりでは、45秒間「再生中（buffering）」として待ちます。
- **連続再生は build の外で進める**：画面が消えている間は Flutter がフレームを作らず、build が走りません。
  そこで、次の作品の読み込み・解析・読み上げの作成と開始を `LocalWorkReaderPage` のコールバックの中で行い、
  できた読み上げを `LocalTextReaderPage(sharedReadAloud: …)` に渡します。
- **連続再生リストは画面を開かずに流す**：`PlaylistPlayer`（Riverpod の `Notifier`）が、ローカルの作品と Web 小説を
  読み込み、読み上げを作って始め、読み終えたら次の作品・次の話へ進みます。
  - Web 小説は、閲覧履歴の「最後に読んだ話」から最終話まで読みます。話を進めるたびに履歴も進めます。
  - リストの鍵は、ローカルは作品 ID、Web は `web:<サイト>:<作品 ID>` です。前の版のリスト（ID だけ）もそのまま読めます。
  - 端末の声は1つなので、`ReadAloudController` は新しい読み上げが始まると前のものを止めます。
    このときエンジンの停止は呼びません（新しい読み上げの声まで止まるため）。
- `MainActivity` は `AudioServiceActivity` を継承します。FlutterEngine がキャッシュされ、Activity より長く生きるので、
  `VoicevoxBridge` は companion object でアプリ全体に1つだけ持ち、Activity が作り直されても使い回します。

## 6. 文字コード

`PlainTextNovelParser.decodeDetailed` は次の順に試します。

1. **BOM**：UTF-8 / UTF-16LE / UTF-16BE を見分けます。
2. **BOM の無い UTF-16**：1バイトおきに 0 が並んでいるかで判定します。0 のバイトは UTF-8 としては正しいので、UTF-8 より先に見ます。
3. **UTF-8**：厳密に読みます（不正なバイトがあれば次へ進みます）。
4. **Shift_JIS（CP932）と EUC-JP**：両方で読み、`errors × 100 + 半角カナの数` が小さいほうを採ります。
   - 半角カナを数えるのは、EUC-JP を Shift_JIS として読むと、エラーにならずに半角カナだらけになるためです。
   - 読めないバイトが 16 個を超え、しかも全体の 2% を超えたら、テキストではないとみなします。

対応表は `tool/gen_japanese_tables.py` が Python の `cp932` / `euc_jp` のコーデックから作り、zlib と base64 で
`lib/text/japanese_legacy_tables.dart` に埋め込みます（約 57KB）。依存パッケージは増やしていません。

元ファイルの UTF-8 化（任意）は、読めないバイトが1つでもあれば行いません。書き直したファイルは署名を測り直すので、
次の再スキャンで「書き換わった」とは扱いません。

## 7. CI と配布

`.github/workflows/ci.yml`：

| ジョブ | 内容 |
|---|---|
| Analyze & Test | `flutter analyze`（info も 0 件が条件）・`flutter test` |
| Test (tategaki) | `packages/tategaki` のテスト |
| Build Android APK | VOICEVOX の取得 → release ビルド → リリース `apk-latest` に `novelty-local.apk` を上書きで公開 |

- **署名**：リポジトリの Secret `ANDROID_KEYSTORE_BASE64`（JKS、エイリアス `novelty`、パスワード `android`）を使います。
  - Secret が無いときは、その場で作った鍵で署名し、警告を出します。その APK は前の版の上からは入りません。
  - 鍵は **RSA 2048 / SHA256withRSA** にしてください。RSA 4096 / SHA384withRSA の鍵で署名した APK は、
    署名の検証が通るのに Xiaomi（HyperOS）の端末で「パッケージが無効」として入りませんでした。
- APK は約 450MB あり、そのほとんどが声のモデル（約 300MB）です。リリースへ直接上げているのは、
  スマホでは Actions の成果物（zip）を展開できなかったためです。
- R8 が VOICEVOX のコアと Gson のクラスを消さないよう、`android/app/proguard-rules.pro` で残しています。

## 8. テスト

| 対象 | テスト |
|---|---|
| 文字コード・本文の掃除・ルビ | `test/text/plain_text_novel_parser_test.dart` |
| 表記ゆれ | `test/text/text_width_test.dart` |
| 取り込み・再スキャン・UTF-8 化 | `test/local_library/data/local_library_store_test.dart`・`import/folder_scan_test.dart` |
| 作者の読み取り・表示用の題名・版違い | `test/local_library/meta/` |
| 連続再生リスト | `test/read_aloud/playlist/read_aloud_playlist_test.dart` |
| 読み上げの状態機械 | `test/read_aloud/read_aloud_controller_test.dart` |
| ボタン・割り込みの規則・30秒移動 | `test/read_aloud/read_aloud_remote_test.dart` |
| 英単語の読み・読み方の辞書 | `test/read_aloud/pronunciation/` |
| 自動のタグ・記録・スタンプ | `test/reading_records/book_tags_test.dart` |
| 読書のデータのバックアップ | `test/backup/novelty_local_backup_test.dart` |

音声エンジンは、手で1文ずつ進められる偽物（`speak` が `Completer` を返す）に差し替えて試します。
端末連携の層（`read_aloud_media.dart`・`VoicevoxBridge.kt`）は自動テストが無く、実機で確かめています。

## 9. 決めたこと（ADR）

- [ADR-0003 ローカル本棚はアプリ内に複製して持つ](../adr/0003-local-library-copy-in.md)
- [ADR-0004 VOICEVOX を APK に同梱する](../adr/0004-bundle-voicevox.md)
- [ADR-0005 読み上げをメディアセッションとして扱い、連続再生を build の外で進める](../adr/0005-read-aloud-media-session.md)
- [ADR-0006 署名の鍵を Secret に固定し、RSA 2048 にする](../adr/0006-fixed-signing-key.md)
- [ADR-0007 フォルダから取り込んだ作品は、本文を写さず元の場所を読む](../adr/0007-reference-source-files.md)

## 10. 元の Novelty との境目

- フォークで足したファイルには、先頭のライブラリコメントか本文のコメントに「フォークで追加」と書いてあります。
- 元からあるファイルに手を入れたところは、`// フォークで追加` などのコメントで示しています。
- 元の Novelty の更新を取り込む手順は [README.md の 9章](README.md#9-元の-novelty-の更新に追いつくには) にあります。
