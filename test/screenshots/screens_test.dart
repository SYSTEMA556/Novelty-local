// 主な画面を画像に書き出す（デザインの確認用。フォークで追加）。
//
// ふだんのテストでは飛ばす。NOVELTY_SCREENSHOTS=1 のときだけ動き、
// `flutter test --update-goldens test/screenshots` で
// test/screenshots/goldens/*.png を書き出す（.github/workflows/screenshots.yml）。
//
// 本物のフォント（Noto Sans JP・Material Icons）を読み込み、
// 架空の本棚（青空文庫の作品名）を一時フォルダに作って描く。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/bookmarks/ui/pins_tab.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/cover_batch_sheet.dart';
import 'package:novelty/covers/cover_paste.dart';
import 'package:novelty/covers/cover_sheet.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/koneri_secrets/koneri_card.dart';
import 'package:novelty/koneri_secrets/koneri_dialog.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/meta/kanji_reader.dart';
import 'package:novelty/local_library/ui/local_text_reader_page.dart';
import 'package:novelty/local_library/ui/local_work_reader_page.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/read_aloud/presynth/presynth.dart';
import 'package:novelty/read_aloud/presynth/presynth_sheet.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/reading_records/ui/reading_record_tab.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/screens/data_storage_page.dart';
import 'package:novelty/screens/explore_page.dart';
import 'package:novelty/screens/library_page.dart';
import 'package:novelty/screens/more_page.dart';
import 'package:novelty/screens/scaffold_page.dart';
import 'package:novelty/screens/settings/reader_settings_page.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/cover_title_size.dart';
import 'package:novelty/widgets/motion.dart';
import 'package:novelty/widgets/novel_card.dart';
import 'package:novelty/widgets/novel_cover_grid.dart';
import 'package:novelty/widgets/shelf_look.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _enabled = Platform.environment['NOVELTY_SCREENSHOTS'] == '1';

class _FakePaths extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  _FakePaths(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

// 架空の本棚（青空文庫の作品）
const _books = [
  ('夏目漱石', '吾輩は猫である', 330000),
  ('夏目漱石', 'こころ', 175000),
  ('芥川龍之介', '羅生門', 6300),
  ('芥川龍之介', '蜘蛛の糸', 3100),
  ('宮沢賢治', '銀河鉄道の夜', 38000),
  ('太宰治', '走れメロス', 10000),
  ('太宰治', '人間失格', 78000),
  ('江戸川乱歩', 'D坂の殺人事件', 22000),
  ('中島敦', '山月記', 7300),
  ('梶井基次郎', '檸檬', 5000),
  ('森鴎外', '舞姫', 17000),
  ('樋口一葉', 'たけくらべ', 33000),
  ('泉鏡花', '高野聖', 52000),
  ('夢野久作', 'ドグラ・マグラ', 520000),
];

Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final bytes = await File(path).readAsBytes();
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }

  const jp = 'assets/fonts/NotoSansJP.ttf';
  // 指定の無い文字（Roboto）も日本語のフォントで描く
  for (final family in [appUiFontFamily, 'Roboto', '.SF UI Text']) {
    await load(family, jp);
  }
  await load('GenEiKoburiMincho', 'assets/fonts/GenEiKoburiMin6-R.ttf');
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      p.normalize(
        p.join(p.dirname(Platform.resolvedExecutable), '../../../../..'),
      );
  final icons = p.join(
    root,
    'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (File(icons).existsSync()) await load('MaterialIcons', icons);
}

Future<void> _writeLibrary(Directory docs) async {
  final store = LocalLibraryStore(
    Directory(p.join(docs.path, 'local_library')),
  );
  final now = DateTime(2026, 12, 9, 7, 40);
  final works = <LocalWork>[];
  for (final (i, (author, title, chars)) in _books.indexed) {
    final fileName = '[$author] $title.txt';
    final id = LocalLibraryStore.idForFileName(fileName);
    works.add(
      LocalWork(
        id: id,
        title: title,
        author: author,
        fileName: fileName,
        charCount: chars,
        addedAt: now.subtract(Duration(days: i * 3)),
      ),
    );
    final body = '$title\n$author\n\n　吾輩は猫である。名前はまだ無い。\n' * 40;
    File(p.join(store.textsDir.path, '$id.txt'))
      ..createSync(recursive: true)
      ..writeAsStringSync(body);
  }
  await store.saveWorks(works);
  final positions = <String, ReadingPosition>{
    works[0].id: ReadingPosition(
      offsets: const {},
      progress: 0.42,
      updatedAt: now.subtract(const Duration(hours: 2)),
      pins: [
        PinnedBookmark(
          offset: 1200,
          fraction: 0.12,
          snippet: '吾輩はここで始めて人間というものを見た。',
          createdAt: now.subtract(const Duration(days: 5)),
        ),
        PinnedBookmark(
          offset: 52000,
          fraction: 0.31,
          snippet: '主人は毎日学校へ行く。帰ると書斎に這入ったぎり',
          createdAt: now.subtract(const Duration(days: 2)),
        ),
      ],
    ),
    works[4].id: ReadingPosition(
      offsets: const {},
      progress: 0.78,
      updatedAt: now.subtract(const Duration(days: 1)),
      pins: [
        PinnedBookmark(
          offset: 9000,
          fraction: 0.24,
          snippet: 'ではみなさんは、そういうふうに川だと云われたり',
          createdAt: now.subtract(const Duration(days: 1)),
        ),
      ],
    ),
    works[6].id: ReadingPosition(
      offsets: const {},
      progress: 1,
      updatedAt: now.subtract(const Duration(days: 4)),
    ),
  };
  await store.savePositions(positions);

  // 読書の記録
  final journal = {
    works[6].id: JournalEntry(
      updatedAt: now,
      rating: 5,
      memo: '最後の手記の書き出しが忘れられない。',
      finishedAt: now.subtract(const Duration(days: 4)),
      tags: const ['再読したい'],
    ),
    works[2].id: JournalEntry(
      updatedAt: now,
      rating: 4,
      finishedAt: now.subtract(const Duration(days: 20)),
    ),
    works[8].id: JournalEntry(
      updatedAt: now,
      rating: 5,
      finishedAt: now.subtract(const Duration(days: 40)),
      autoTags: const ['時代・歴史'],
    ),
    works[5].id: JournalEntry(
      updatedAt: now,
      rating: 3,
      finishedAt: now.subtract(const Duration(days: 70)),
    ),
  };
  final file = File(p.join(docs.path, 'reader', 'reading_journal.json'));
  await file.create(recursive: true);
  await file.writeAsString(
    jsonEncode({for (final e in journal.entries) e.key: e.value.toJson()}),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory docs;

  setUpAll(() async {
    if (!_enabled) return;
    await _loadFonts();
  });

  setUp(() async {
    docs = Directory.systemTemp.createTempSync('screens');
    PathProviderPlatform.instance = _FakePaths(docs.path);
  });

  tearDown(() => docs.deleteSync(recursive: true));

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget page, {
    Brightness brightness = Brightness.light,
    Map<String, Object> prefs = const {},
    double textScale = 1,
    bool verifyLocalTab = false,
    Size logicalSize = const Size(393, 852),
    TargetPlatform? platform,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    // 端末の「文字の大きさ」
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues(prefs);
    debugPrint('[$name] 本棚を用意');
    await tester.runAsync(() => _writeLibrary(docs));
    debugPrint('[$name] 描く');
    // スマホと広い画面を同じ3倍の解像度で描く。
    tester.view
      ..physicalSize = logicalSize * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    final scheme = noveltyEditorialScheme(brightness);
    // 影を本物と同じようにぼかして描く（テストでは黒い枠になる）
    debugDisableShadows = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          kanjiReaderProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: noveltyTheme(scheme, fontFamily: appUiFontFamily)
              .copyWith(platform: platform),
          home: page,
        ),
      ),
    );
    // ファイルの読み込み（本物の非同期）を待つ
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (then != null) {
      await then(tester);
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
    }
    // アニメーション（グラフの伸びなど）を終わらせる
    await tester.pump(const Duration(seconds: 1));
    if (verifyLocalTab) {
      expect(find.byTooltip('Web小説を検索'), findsNothing);
      expect(find.byTooltip('Web小説を絞り込む'), findsNothing);
      expect(find.byTooltip('テキストファイルを取り込む'), findsOneWidget);
      if (logicalSize.width < 480 && textScale > 1.3) {
        expect(tester.widget<TabBar>(find.byType(TabBar)).isScrollable, isTrue);
      }
    }
    addTearDown(db.close);
    debugPrint('[$name] 画像にする');
    try {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
    } finally {
      debugDisableShadows = true;
    }
    debugPrint('[$name] 後片付け');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    debugPrint('[$name] 済み');
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  const grid = {'local_grid_enabled': true, 'local_grid_columns': 2};

  // 1画面ぶんのテスト（ふだんは飛ばす。固まっても2分で打ち切る）
  void screen(String description, WidgetTesterCallback body) => testWidgets(
    description,
    body,
    skip: !_enabled,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  screen('本棚（グリッド）', (tester) async {
    await shoot(
      tester,
      '01_library_grid',
      const LibraryPage(),
      prefs: grid,
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（追加順）', (tester) async {
    await shoot(
      tester,
      '35_library_added',
      const LibraryPage(),
      prefs: grid,
      then: (t) async {
        await tab(t, 'ローカル');
        for (var i = 0; i < 12; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
          await t.pump(const Duration(milliseconds: 300));
        }
        await t.tap(find.byTooltip('並び替え'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('追加順').last);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
      },
    );
  });

  screen('本棚（グリッド・暗い）', (tester) async {
    await shoot(
      tester,
      '02_library_grid_dark',
      const LibraryPage(),
      prefs: grid,
      brightness: Brightness.dark,
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（リスト）', (tester) async {
    await shoot(
      tester,
      '03_library_list',
      const LibraryPage(),
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（高密度・狭い画面）', (tester) async {
    await shoot(
      tester,
      '16_library_dense',
      const LibraryPage(),
      prefs: const {
        'local_grid_enabled': true,
        'local_grid_columns': 6,
      },
      logicalSize: const Size(360, 800),
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（文字拡大）', (tester) async {
    await shoot(
      tester,
      '17_library_large_text',
      const LibraryPage(),
      prefs: grid,
      logicalSize: const Size(360, 800),
      textScale: 1.6,
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（デスクトップ）', (tester) async {
    await shoot(
      tester,
      '18_library_desktop',
      const LibraryPage(),
      prefs: const {
        'local_grid_enabled': true,
        'local_grid_columns': 5,
      },
      logicalSize: const Size(1100, 760),
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（製品のナビゲーション付き・デスクトップ）', (tester) async {
    await shoot(
      tester,
      '47_shoon_library_desktop',
      ShoonAdaptiveShell(
        selectedIndex: 0,
        onSelected: (_) {},
        child: const LibraryPage(),
      ),
      prefs: const {
        'local_grid_enabled': true,
        'local_grid_columns': 5,
      },
      logicalSize: const Size(1280, 800),
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('本棚（製品のナビゲーション付き・スマホ）', (tester) async {
    await shoot(
      tester,
      '48_shoon_library_mobile',
      ShoonAdaptiveShell(
        selectedIndex: 0,
        onSelected: (_) {},
        child: const LibraryPage(),
      ),
      prefs: const {
        'local_grid_enabled': true,
        'local_grid_columns': 3,
      },
      verifyLocalTab: true,
      then: (t) => tab(t, 'ローカル'),
    );
  });

  screen('しおり', (tester) async {
    await shoot(
      tester,
      '04_pins',
      const Scaffold(body: SafeArea(child: AllPinsView())),
    );
  });

  screen('記録', (tester) async {
    await shoot(
      tester,
      '05_records',
      const Scaffold(body: SafeArea(child: ReadingRecordView())),
    );
  });

  screen('記録（暗い）', (tester) async {
    await shoot(
      tester,
      '06_records_dark',
      const Scaffold(body: SafeArea(child: ReadingRecordView())),
      brightness: Brightness.dark,
    );
  });

  screen('もっと', (tester) async {
    await shoot(tester, '07_more', const MorePage());
  });

  screen('成人向けの年齢確認', (tester) async {
    await shoot(
      tester,
      '21_adult_confirm',
      const MorePage(),
      then: (t) async {
        final toggle = find.text('成人向けサイトを使う');
        await t.scrollUntilVisible(
          toggle,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.tap(toggle);
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  screen('閲覧設定', (tester) async {
    await shoot(tester, '08_reader_settings', const ReaderSettingsPage());
  });

  screen('Windowsの縦書き本文幅設定', (tester) async {
    await shoot(
      tester,
      '52_reader_width_settings',
      const ReaderSettingsPage(),
      platform: TargetPlatform.windows,
      logicalSize: const Size(1280, 800),
      prefs: const {'is_vertical': true, 'reader_width_percent': 100},
      then: (t) async {
        final viewport = find.byKey(const ValueKey('reader-width-viewport'));
        final initialWidth = t.getSize(viewport).width;
        final choice = find.widgetWithText(ChoiceChip, '標準');
        await t.ensureVisible(choice);
        await t.pumpAndSettle();
        await t.tap(choice);
        await t.pumpAndSettle();
        expect(t.getSize(viewport).width, closeTo(initialWidth * 0.65, 1));
        expect(find.text('本文の表示幅: 65%'), findsOneWidget);
      },
    );
  });

  screen('読書画面', (tester) async {
    const author = '夏目漱石';
    const title = '吾輩は猫である';
    const chars = 330000;
    const fileName = '[$author] $title.txt';
    await shoot(
      tester,
      '10_reader',
      LocalWorkReaderPage(
        work: LocalWork(
          id: LocalLibraryStore.idForFileName(fileName),
          title: title,
          author: author,
          fileName: fileName,
          charCount: chars,
          addedAt: DateTime(2026),
        ),
      ),
      // 本文の組版に時間がかかるので長めに待つ
      then: (_) async {},
    );
  });

  screen('読書画面（操作を出す）', (tester) async {
    const author = '夏目漱石';
    const title = '吾輩は猫である';
    const fileName = '[$author] $title.txt';
    await shoot(
      tester,
      '11_reader_controls',
      LocalWorkReaderPage(
        work: LocalWork(
          id: LocalLibraryStore.idForFileName(fileName),
          title: title,
          author: author,
          fileName: fileName,
          charCount: 330000,
          addedAt: DateTime(2026),
        ),
      ),
      then: (t) => t.tapAt(const Offset(196, 426)),
    );
  });

  for (final (name, vertical, paged) in const [
    ('49_reader_width_horizontal', false, false),
    ('50_reader_width_vertical', true, false),
    ('51_reader_width_vertical_paged', true, true),
  ]) {
    screen('Windowsの本文幅65% $name', (tester) async {
      // 本文幅の検証は、ファイル解析を別 Isolate で待たずに
      // 読書ページそのものへ解析済みの見本を渡して行う。
      final elements = <NovelContentElement>[
        for (var i = 0; i < 20; i++) ...[
          PlainText('　春の午後、古い図書室の窓を開けた。'),
          NewLine(),
          PlainText('　風がページをめくり、遠い山の匂いを運んできた。'),
          NewLine(),
          PlainText('　私は新しい物語を、ゆっくり読み始めた。'),
          NewLine(),
          NewLine(),
        ],
      ];
      await shoot(
        tester,
        name,
        LocalTextReaderPage(title: '春の図書室', elements: elements),
        platform: TargetPlatform.windows,
        logicalSize: const Size(1280, 800),
        prefs: {
          'reader_width_percent': 65,
          'is_vertical': vertical,
          'is_page_flip': paged,
        },
        then: (t) async {
          final body = find.byKey(const ValueKey('reader-width-viewport'));
          expect(body, findsOneWidget);
          expect(t.getSize(body).width, closeTo(832, 1));
        },
      );
    });
  }

  screen('再生中の画面', (tester) async {
    final controller = _listeningController();
    addTearDown(controller.dispose);
    await shoot(
      tester,
      '12_player',
      _PlayerHost(controller: controller),
      then: (t) async {
        await t.tap(find.text('開く'));
        await t.pumpAndSettle();
        expect(find.text('停止中'), findsOneWidget);
        expect(find.byTooltip('再開'), findsOneWidget);
      },
    );
  });

  screen('再生中の画面（文字を大きくしたとき）', (tester) async {
    final controller = _listeningController();
    addTearDown(controller.dispose);
    await shoot(
      tester,
      '14_player_large_text',
      _PlayerHost(controller: controller),
      textScale: 1.6,
      then: (t) async {
        await t.tap(find.text('開く'));
        await t.pumpAndSettle();
      },
    );
  });

  screen('再生中の画面（デスクトップ）', (tester) async {
    final controller = _listeningController();
    addTearDown(controller.dispose);
    await shoot(
      tester,
      '25_player_desktop',
      _PlayerHost(controller: controller),
      logicalSize: const Size(1100, 760),
      then: (t) async {
        await t.tap(find.text('開く'));
        await t.pumpAndSettle();
        expect(find.byTooltip('再開'), findsOneWidget);
      },
    );
  });

  screen('配役のシート', (tester) async {
    VoicevoxModels.installed.value = {
      for (final v in voicevoxCharacters.take(6)) ?v.model,
    };
    addTearDown(() => VoicevoxModels.installed.value = null);
    final controller = _listeningController();
    addTearDown(controller.dispose);
    addTearDown(() => VoiceCast.restore('{}'));
    await shoot(
      tester,
      '15_cast',
      _PlayerHost(controller: controller),
      then: (t) async {
        await VoiceCast.assign(
          'local:sample',
          '花子',
          voicevoxCharacters.first.voice,
        );
        await t.tap(find.text('開く'));
        await t.pumpAndSettle();
        await t.tap(find.text('配役'));
        await t.pumpAndSettle();
      },
    );
  });

  screen('小さな再生バー', (tester) async {
    final controller = _listeningController();
    addTearDown(controller.dispose);
    await shoot(
      tester,
      '13_mini_player',
      Scaffold(
        body: const Center(child: Text('（本文）')),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: ReadAloudBar(controller: controller),
          ),
        ),
      ),
    );
  });

  for (final brightness in Brightness.values) {
    screen('ランキングのカード（${brightness.name}）', (tester) async {
      await shoot(
        tester,
        '19_ranking_cards_${brightness.name}',
        const _RankingCards(),
        brightness: brightness,
      );
    });
  }

  screen('先に声を作っておく', (tester) async {
    final controller = _listeningController();
    addTearDown(controller.dispose);
    await shoot(
      tester,
      '22_presynth',
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  unawaited(showPresynthSheet(context, controller)),
              child: const Text('開く'),
            ),
          ),
        ),
      ),
      then: (t) async {
        Presynth.useService = true;
        await t.tap(find.text('開く'));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  screen('表紙を変える', (tester) async {
    await shoot(
      tester,
      '23_cover_sheet',
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => unawaited(
                showCoverSheet(
                  context,
                  coverKey: 'local:sample',
                  title: '銀河鉄道の夜',
                  author: '宮沢賢治',
                  colorSeed: 'local:宮沢賢治',
                ),
              ),
              child: const Text('開く'),
            ),
          ),
        ),
      ),
      then: (t) async {
        await t.tap(find.text('開く'));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  screen('表紙をまとめて選ぶ', (tester) async {
    await shoot(
      tester,
      '24_cover_batch',
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => unawaited(showCoverBatchSheet(context)),
              child: const Text('開く'),
            ),
          ),
        ),
      ),
      then: (t) async {
        await t.tap(find.text('開く'));
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  screen('絵を貼り付ける（Windows）', (tester) async {
    await shoot(
      tester,
      '26_cover_paste',
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => unawaited(
                showCoverPasteDialog(context, const [
                  CoverJob(
                    query: (title: '銀河鉄道の夜', author: '宮沢賢治'),
                    coverKeys: ['local:a'],
                  ),
                  CoverJob(
                    query: (title: 'こころ', author: '夏目漱石'),
                    coverKeys: ['local:b'],
                  ),
                ], open: (_) async => true),
              ),
              child: const Text('開く'),
            ),
          ),
        ),
      ),
      logicalSize: const Size(1000, 640),
      then: (t) async {
        await t.tap(find.text('開く'));
        await t.pump(const Duration(milliseconds: 500));
      },
    );
  });

  screen('絵の表紙と題名', (tester) async {
    await tester.runAsync(() async {
      final image = await File('assets/app_icon/shoon.png').readAsBytes();
      for (final key in ['a', 'b']) {
        await CustomCovers.save(key, image);
      }
    });
    await shoot(
      tester,
      '27_cover_title',
      Scaffold(
        body: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (key, title) in [
                ('a', '家族八景'),
                ('b', '転生したら町内会長でした 〜回覧板を止めた者から順に消えていく〜'),
              ])
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: SizedBox(
                    width: 165,
                    child: BookCover(
                      title: title,
                      colorSeed: 'local:作者',
                      coverKey: key,
                      status: '読みかけ 0%',
                      details: '13.0万字・約4.3時間',
                      onTap: () {},
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      then: (t) async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 800)),
        );
        await t.pump();
      },
    );
    CustomCovers.files.value = const {};
  });

  for (final (name, size, scale, text) in [
    ('28_koneri', const Size(393, 852), 1.0, 0),
    ('29_koneri_wide', const Size(852, 393), 1.0, 20),
    ('30_koneri_large_text', const Size(360, 640), 2.0, 20),
  ]) {
    screen('コネリちゃんのヒミツ $name', (tester) async {
      await shoot(
        tester,
        name,
        const LibraryPage(),
        logicalSize: size,
        textScale: scale,
        then: (t) async {
          const all = KoneriSecrets.builtIn;
          await t.runAsync(() => KoneriSecrets.replace([all[text]]));
          await t.tap(find.byType(KoneriButton).first);
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
        },
      );
      KoneriSecrets.reset();
      koneriDialogOpen.value = false;
    });
  }

  screen('読み込み中のコネリちゃん', (tester) async {
    await shoot(
      tester,
      '31_koneri_loading',
      const Scaffold(body: KoneriLoading()),
    );
  });

  screen('10種類の表情', (tester) async {
    await shoot(
      tester,
      '32_koneri_faces',
      Scaffold(
        body: Center(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final face in KoneriExpression.values)
                KoneriPortrait(expression: face, size: 112),
            ],
          ),
        ),
      ),
    );
  });

  for (final (name, step, size, scale) in [
    ('40_guide_library', 'library', const Size(393, 852), 1.0),
    ('41_guide_explore', 'explore', const Size(393, 852), 1.0),
    ('42_guide_large', 'explore', const Size(360, 640), 2.0),
    ('43_guide_wide', 'library', const Size(1280, 800), 1.0),
    ('44_guide_rotated', 'library', const Size(393, 852), 1.0),
  ]) {
    screen('案内 $name', (tester) async {
      router.go(step == 'library' ? '/' : '/explore');
      await shoot(
        tester,
        name,
        KoneriGuideHost(child: Router.withConfig(config: router)),
        prefs: {'koneri.guide.v1.step': step},
        logicalSize: size,
        textScale: scale,
        then: (t) async {
          if (!name.endsWith('rotated')) return;
          t.view.physicalSize = const Size(852 * 3, 393 * 3);
          await t.pump();
        },
      );
    });
  }

  screen('案内 読み上げ', (tester) async {
    await shoot(
      tester,
      '45_guide_reader',
      KoneriGuideHost(
        child: LocalWorkReaderPage(
          work: LocalWork(
            id: LocalLibraryStore.idForFileName('[夏目漱石] 吾輩は猫である.txt'),
            title: '吾輩は猫である',
            author: '夏目漱石',
            fileName: '[夏目漱石] 吾輩は猫である.txt',
            charCount: 330000,
            addedAt: DateTime(2026),
          ),
        ),
      ),
      prefs: {'koneri.guide.v1.step': 'reader'},
      then: (t) => t.pump(),
    );
  });

  screen('レア衣装', (tester) async {
    await shoot(
      tester,
      '46_koneri_rare',
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 360,
            child: KoneriSecretCard(
              pick: KoneriSecrets.pickForDialog(draw: (_) => 0),
              onClose: () {},
            ),
          ),
        ),
      ),
    );
  });

  const phone = Size(393, 852);
  for (final (name, look, size, pick, dark, platform) in [
    ('33_aozora', 'list', phone, '', false, null),
    ('34_aozora_title', 'list', phone, '並び替え/作品名順', false, null),
    ('36_aozora_card', 'band', phone, '並び替え/人気順', false, null),
    ('37_aozora_card_title', 'band', phone, '並び替え/作品名順', false, null),
    ('57_aozora_card_newest', 'band', phone, '', false, null),
    ('38_aozora_sort', 'band', phone, '並び替え', false, null),
    ('39_aozora_length', 'band', phone, '文章量で絞り込む', false, null),
    ('50_aozora_dark', 'band', phone, '並び替え', true, null),
    ('51_aozora_card_dark', 'band', phone, '', true, null),
    ('52_aozora_small', 'band', const Size(320, 640), '', false, null),
    ('53_aozora_landscape', 'band', const Size(852, 393), '', false, null),
    (
      '54_aozora_windows',
      'band',
      const Size(1280, 800),
      '並び替え/人気順',
      false,
      TargetPlatform.windows,
    ),
    (
      '55_aozora_windows_sort',
      'band',
      const Size(1280, 800),
      '並び替え',
      false,
      TargetPlatform.windows,
    ),
    (
      '56_aozora_windows_narrow',
      'band',
      const Size(500, 700),
      '文章量で絞り込む',
      false,
      TargetPlatform.windows,
    ),
    ('58_aozora_quiet', 'quiet', phone, '', false, null),
    ('59_aozora_plain', 'plain', phone, '', false, null),
    ('60_aozora_look', 'band', phone, '見せ方', false, null),
  ]) {
    screen('青空文庫 $name', (tester) async {
      AozoraWork work(
        String id,
        String title,
        String author, {
        String writing = '新字新仮名',
        String translator = '',
      }) => AozoraWork(
        id: id,
        title: title,
        author: author,
        authorReading: author == '夏目漱石' ? 'なつめそうせき' : '',
        translator: translator,
        writing: writing,
        textUrl: '',
      );
      writeAozoraCatalog(
        p.join(docs.path, 'aozora', 'catalog.json'),
        AozoraCatalog([
          work('456', '銀河鉄道の夜', '宮沢賢治'),
          work('773', 'こころ', '夏目漱石'),
          work('55882', '赤毛組合', 'アーサー・コナン・ドイル', translator: '大久保ゆう'),
          work('789', '吾輩は猫である', '夏目漱石'),
          work('799', '夢十夜', '夏目漱石', writing: '旧字旧仮名'),
          work('1567', '走れメロス', '太宰治'),
          work('624', '山月記', '中島敦'),
          work('56669', '少年探偵団　怪人と少年探偵の知恵くらべ', '江戸川乱歩'),
          for (var i = 8; i < 60; i++)
            work('90000$i', '${'あかさたなはまやらわ'[i % 10]}の話 $i', '作者'),
        ], fetchedAt: DateTime.now()),
      );
      await shoot(
        tester,
        name,
        const ExplorePage(),
        prefs: {'aozora_look': look},
        platform: platform,
        brightness: dark ? Brightness.dark : Brightness.light,
        logicalSize: size,
        then: (t) async {
          await t.tap(find.byKey(const Key('app_bar_source_dropdown')));
          await t.pump(const Duration(seconds: 1));
          await t.tap(find.text('青空文庫').last);
          await t.pump(const Duration(seconds: 1));
          for (var i = 0; i < 4; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)),
            );
            await t.pump(const Duration(milliseconds: 300));
          }
          if (pick.isEmpty) return;
          final [menu, ...choice] = pick.split('/');
          await t.tap(find.byTooltip(menu));
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          if (choice.isEmpty) return;
          await t.tap(find.text(choice.single).last);
          await t.pump();
          await t.pump(const Duration(seconds: 1));
        },
      );
    });
  }

  for (final ms in [70, 130, 190, 270]) {
    screen('本を開く途中 $ms', (tester) async {
      await shoot(
        tester,
        '61_open_$ms',
        const LibraryPage(),
        prefs: {'local_grid_enabled': true},
        then: (t) async {
          await tab(t, 'ローカル');
          for (var i = 0; i < 6; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)),
            );
            await t.pump(const Duration(milliseconds: 300));
          }
          await t.tap(find.byType(BookCover).at(1));
          await t.pump();
          await t.pump(Duration(milliseconds: ms));
          // その瞬間で止めて撮る
          timeDilation = 10000;
        },
      );
      timeDilation = 1;
    });
  }

  screen('見せ方と題名の大きさ', (tester) async {
    await shoot(
      tester,
      '68_look_sheet',
      const LibraryPage(),
      then: (t) async {
        await t.tap(find.byTooltip('見せ方'));
        await t.pump();
      },
    );
  });

  for (final (name, look) in [
    ('63_local_band', 'band'),
    ('64_local_quiet', 'quiet'),
    ('65_local_plain', 'plain'),
  ]) {
    screen('手持ちの本 $name', (tester) async {
      await shoot(
        tester,
        name,
        const LibraryPage(),
        prefs: {'shelf_look_local': look},
        then: (t) async {
          await tab(t, 'ローカル');
          // 本棚の読み込み（本物の非同期）を待つ
          for (var i = 0; i < 6; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)),
            );
            await t.pump(const Duration(milliseconds: 300));
          }
          await t.drag(find.text('すべての本'), const Offset(0, -420));
          await t.pump(const Duration(seconds: 1));
        },
      );
    });
  }

  for (final look in [ShelfLook.band, ShelfLook.plain]) {
    screen('ランキングの表紙 ${look.name}', (tester) async {
      await shoot(
        tester,
        '66_web_${look.name}',
        Scaffold(
          appBar: AppBar(title: const Text('見つける')),
          body: NovelCoverGrid(
            look: look,
            ranked: true,
            novels: [
              for (final (i, (title, _, _, _)) in _RankingCards._items.indexed)
                NovelInfo(
                  workId: 'n$i',
                  title: title,
                  writer: '作者その${i + 1}',
                  novelType: i == 3 ? 2 : 1,
                  end: i.isEven ? 1 : 0,
                  generalAllNo: (i + 1) * 47,
                ),
            ],
          ),
        ),
      );
    });
  }

  for (final size in [CoverTitleSize.small, CoverTitleSize.huge]) {
    screen('題名の大きさ ${size.name}', (tester) async {
      CoverTitleSize.current.value = size;
      await shoot(
        tester,
        '67_title_${size.name}',
        const LibraryPage(),
        prefs: {'shelf_look_local': 'band'},
        then: (t) async {
          await tab(t, 'ローカル');
          // 本棚の読み込み（本物の非同期）を待つ
          for (var i = 0; i < 6; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)),
            );
            await t.pump(const Duration(milliseconds: 300));
          }
          await t.drag(find.text('すべての本'), const Offset(0, -420));
          await t.pump(const Duration(seconds: 1));
        },
      );
      CoverTitleSize.current.value = CoverTitleSize.normal;
    });
  }

  screen('読み込み中の本の影', (tester) async {
    await shoot(
      tester,
      '62_skeleton',
      const Scaffold(body: BookSkeleton(grid: true)),
    );
  });

  screen('データとストレージ', (tester) async {
    await shoot(tester, '20_data_storage', const DataStoragePage());
  });

  screen('Web小説タブ（空）', (tester) async {
    await shoot(tester, '09_library_web_empty', const LibraryPage());
  });
}

/// 画面の書き出し用の、声を出さないエンジン。
class _SilentEngine implements SpeechEngine {
  @override
  Future<void> apply(
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
  }) async {}

  @override
  Future<void> prefetch(
    String text,
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
    int ahead = 1,
  }) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

/// 書き出し用の読み上げ（書き下ろしの文を60文。40文目まで読んだところ）。
ReadAloudController _listeningController() {
  const sentence = [
    '雨あがりの坂道を、ゆっくりと上っていく。',
    'ふと見上げた空に、名前のない雲がひとつ浮かんでいた。',
  ];
  // 話し手の候補が出るよう、はじめのほうに会話を少し入れる
  const talk = '花子「行こう」太郎「うん」花子「早く」太郎「待って」';
  final text = [talk, for (var i = 0; i < 60; i++) ...sentence].join();
  return ReadAloudController(
    document: SpeechDocument.fromElements([PlainText(text)]),
    engine: _SilentEngine(),
    mediaTitle: '吾輩は猫である',
    mediaSubtitle: '夏目漱石',
    dictionaryScope: 'local:sample',
  )..seekToSegment(80);
}

/// 再生中の画面を開くためのボタンだけの画面。
class _PlayerHost extends StatelessWidget {
  const _PlayerHost({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => unawaited(
          showListeningSheet(context, controller, refresh: () async {}),
        ),
        child: const Text('開く'),
      ),
    ),
  );
}

/// ランキングのカードの見本（題名・あらすじは書き下ろし）。
class _RankingCards extends StatelessWidget {
  const _RankingCards();

  static const _items = [
    ('雨の日だけ開く古書店', '201', '異世界〔恋愛〕', '傘を忘れた日に、その店は見つかる。'),
    ('最果ての灯台守は眠れない', '202', 'ハイファンタジー', '海の底から、毎晩だれかが灯りを数えている。'),
    ('経理部のドラゴン', '301', 'ヒューマンドラマ', '領収書のない財宝は、認められません。'),
    ('月面郵便局の午後', '401', '宇宙〔SF〕', '最後の一通は、百年前の消印だった。'),
    ('名探偵は推理をしない', '304', '推理〔文芸〕', '犯人のほうから、いつも電話がかかってくる。'),
    ('転生したら町内会長でした', '102', '現実世界〔恋愛〕', '回覧板を止めた者から、順に消えていく。'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('見つける')),
    body: GridView.count(
      padding: const EdgeInsets.all(8),
      crossAxisCount: 2,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 0.86,
      children: [
        for (final (i, (title, genre, label, blurb)) in _items.indexed)
          NovelCard(
            title: title,
            colorSeed: 'narou:$genre',
            colorVariant: title,
            rank: i + 1,
            label: label,
            blurb: blurb,
            badge: i.isEven ? '連載' : '完結',
            meta: '全${(i + 2) * 17}話',
            onTap: () {},
          ),
      ],
    ),
  );
}
