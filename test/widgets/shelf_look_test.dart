import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/cover_title_size.dart';
import 'package:novelty/widgets/novel_cover_grid.dart';
import 'package:novelty/widgets/shelf_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ShelfLook> load(ShelfPlace place) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(shelfLookProvider(place));
    await pumpEventQueue();
    return container.read(shelfLookProvider(place));
  }

  test('はじめは一覧。前にグリッドを選んでいたら引き継ぐ', () async {
    SharedPreferences.setMockInitialValues({});
    for (final place in ShelfPlace.values) {
      expect(await load(place), ShelfLook.list);
    }
    SharedPreferences.setMockInitialValues({
      'local_grid_enabled': true,
      'ranking_card_view': true,
    });
    expect(await load(ShelfPlace.local), ShelfLook.band);
    expect(await load(ShelfPlace.ranking), ShelfLook.story);
    expect(await load(ShelfPlace.web), ShelfLook.list);
  });

  test('場所ごとに覚える。その場所に無い見せ方は使わない', () async {
    SharedPreferences.setMockInitialValues({'shelf_look_web': 'story'});
    expect(await load(ShelfPlace.web), ShelfLook.list);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(shelfLookProvider(ShelfPlace.local).notifier)
        .select(ShelfLook.plain);
    await pumpEventQueue();
    expect(await load(ShelfPlace.local), ShelfLook.plain);
    expect(await load(ShelfPlace.web), ShelfLook.list);
  });

  testWidgets('ボタンから選べる', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: ShelfLookButton(place: ShelfPlace.web)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('見せ方'));
    await tester.pumpAndSettle();
    expect(find.text(ShelfLook.story.label), findsNothing);
    await tester.tap(find.text(ShelfLook.quiet.label));
    await tester.pumpAndSettle();
    expect(find.byIcon(ShelfLook.quiet.icon), findsOneWidget);
  });

  testWidgets('見せ方の画面で、題名の大きさを変えられる', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => CoverTitleSize.current.value = CoverTitleSize.normal);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ShelfLookButton(place: ShelfPlace.web),
                Expanded(
                  child: NovelCoverGrid(
                    look: ShelfLook.band,
                    novels: [NovelInfo(workId: 'n1', title: '山月記')],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double height() => tester.getSize(find.text('山月記')).height;
    final before = height();

    await tester.tap(find.byTooltip('見せ方'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('特大'));
    await tester.pumpAndSettle();
    // 選んでも閉じず、後ろの表紙がすぐ変わる
    expect(find.text('表紙の題名の大きさ'), findsOneWidget);
    expect(height(), greaterThan(before));
    expect(tester.takeException(), isNull);

    CoverTitleSize.current.value = CoverTitleSize.normal;
    await CoverTitleSize.load();
    expect(CoverTitleSize.current.value, CoverTitleSize.huge);
  });

  testWidgets('Web小説の表紙は、狭くても大きな文字でも崩れない', (tester) async {
    addTearDown(() => CoverTitleSize.current.value = CoverTitleSize.normal);
    for (final look in [ShelfLook.band, ShelfLook.quiet, ShelfLook.plain]) {
      CoverTitleSize.current.value = look == ShelfLook.quiet
          ? CoverTitleSize.huge
          : CoverTitleSize.normal;
      for (final (size, scale) in [
        (const Size(320, 640), 2.0),
        (const Size(393, 852), 1.0),
        (const Size(1280, 800), 1.0),
      ]) {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: NovelCoverGrid(
                look: look,
                ranked: true,
                novels: [
                  for (var i = 0; i < 7; i++)
                    NovelInfo(
                      workId: 'n$i',
                      title: i == 0 ? 'とても長い題名の作品です' * 4 : '作品$i',
                      writer: i == 1 ? null : '長い名前の作者さん$i',
                      novelType: i == 2 ? 2 : 1,
                      end: 1,
                      generalAllNo: i == 3 ? null : i * 80,
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(BookCover), findsWidgets);
        expect(
          find.textContaining('320話'),
          look == ShelfLook.band && size.width > 1000
              ? findsOneWidget
              : anything,
        );
      }
    }
  });
}
