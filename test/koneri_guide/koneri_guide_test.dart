import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('初回から完了まで進み、再起動しても復元できる', () async {
    final guide = KoneriGuideController();
    addTearDown(guide.dispose);
    await guide.load();
    expect(guide.value, KoneriGuideStep.library);
    await guide.advance();
    expect(guide.value, KoneriGuideStep.explore);
    await guide.advance();
    expect(guide.value, KoneriGuideStep.reader);
    await guide.advance();
    expect(guide.value, KoneriGuideStep.done);

    final restored = KoneriGuideController();
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.value, KoneriGuideStep.done);
    await restored.restart();
    expect(restored.value, KoneriGuideStep.library);
  });

  test('スキップは途中の段階でも保存される', () async {
    final guide = KoneriGuideController();
    addTearDown(guide.dispose);
    await guide.load();
    await guide.advance();
    await guide.skip();
    final restored = KoneriGuideController();
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.value, KoneriGuideStep.done);
  });

  testWidgets('案内は実画面で表示し、次へで進み、スキップできる', (tester) async {
    var moved = false;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KoneriGuideHost(child: child!),
        home: Scaffold(
          body: Center(
            child: KoneriGuideAnchor(
              step: KoneriGuideStep.library,
              onNext: () => moved = true,
              child: const Text('見つける'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('スキップ'), findsOneWidget);
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(moved, isTrue);
    expect(find.text('1 / 3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('横向きと拡大文字でも閉じられる', (tester) async {
    tester.view
      ..physicalSize = const Size(640, 320)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KoneriGuideHost(
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(640, 320),
              textScaler: TextScaler.linear(2),
            ),
            child: child!,
          ),
        ),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: KoneriGuideAnchor(
              step: KoneriGuideStep.library,
              child: Text('見つける'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('スキップ'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsNothing);
  });

  testWidgets('回転とウィンドウ変更に追従し、戻る操作では完了しない', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KoneriGuideHost(child: child!),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: KoneriGuideAnchor(
              step: KoneriGuideStep.library,
              child: Text('見つける'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final size in const [Size(360, 800), Size(800, 360), Size(960, 600)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final spot = tester.getRect(find.byKey(const ValueKey('guide-spot')));
      expect(spot.contains(tester.getCenter(find.text('見つける'))), isTrue);
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsNothing);
    final restored = KoneriGuideController();
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.value, KoneriGuideStep.library);
    expect(tester.takeException(), isNull);
  });

  test('手持ちの本、青空文庫、操作バーの出し方を説明する', () {
    expect(KoneriGuideStep.library.message, contains('TXT'));
    expect(KoneriGuideStep.explore.message, contains('青空文庫'));
    expect(KoneriGuideStep.reader.message, contains('真ん中'));
  });

  testWidgets('ステップ2から見本を開き、明示操作でのみ再生する', (tester) async {
    SharedPreferences.setMockInitialValues({'koneri.guide.v1.step': 'explore'});
    var played = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KoneriGuideHost(child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: KoneriGuideAnchor(
                step: KoneriGuideStep.explore,
                onNext: () {
                  unawaited(Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: Center(
                          child: KoneriGuideAnchor(
                            step: KoneriGuideStep.reader,
                            actionLabel: '実際に読ませてみよう',
                            onNext: () => played++,
                            child: const Icon(Icons.volume_up),
                          ),
                        ),
                      ),
                    ),
                  ));
                },
                child: const Text('サイト'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(played, 0);
    await tester.tap(find.text('実際に読ませてみよう'));
    await tester.pumpAndSettle();
    expect(played, 1);
    expect(tester.takeException(), isNull);
  });
}
