import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/koneri_secrets/koneri_card.dart';
import 'package:novelty/koneri_secrets/koneri_dialog.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';

void main() {
  tearDown(KoneriSecrets.reset);

  Widget app(Widget body) => MaterialApp(
    home: Scaffold(
      appBar: AppBar(actions: const [KoneriButton()]),
      body: body,
    ),
  );

  testWidgets('ボタンですぐ出て、閉じるでも戻るでも消える', (tester) async {
    final scroll = ScrollController(initialScrollOffset: 300);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      app(
        ListView(
          controller: scroll,
          children: [for (var i = 0; i < 99; i++) Text('本$i')],
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(KoneriButton)).shortestSide,
      greaterThanOrEqualTo(48),
    );
    expect(find.bySemanticsLabel('コネリちゃんのヒミツ'), findsOneWidget);

    // 続けて押しても1枚だけ
    await tester.tap(find.byType(KoneriButton));
    await tester.tap(find.byType(KoneriButton), warnIfMissed: false);
    await tester.pump();
    expect(find.byType(KoneriSecretCard), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(KoneriSecretCard), findsOneWidget);

    await tester.tap(find.text('閉じる'));
    await tester.pumpAndSettle();
    expect(find.byType(KoneriSecretCard), findsNothing);

    await tester.tap(find.byType(KoneriButton));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(KoneriSecretCard), findsNothing);
    expect(scroll.offset, 300);
  });

  testWidgets('小さい画面・横向き・大きい文字・長い文でも、はみ出さず閉じられる', (tester) async {
    addTearDown(tester.view.reset);
    for (final size in const [Size(320, 480), Size(640, 320), Size(900, 700)]) {
      for (final scale in [1.0, 2.0]) {
        for (final length in [5, 500]) {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          var closed = false;
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: Center(
                  child: KoneriSecretCard(
                    pick: KoneriPick(
                      number: 1000,
                      text: '嘘' * length,
                      expression: KoneriExpression.shy,
                    ),
                    onClose: () => closed = true,
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('閉じる'));
          expect(closed, isTrue, reason: '$size $scale $length');
        }
      }
    }
  });

  testWidgets('レア衣装でも既存の札から閉じられる', (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: KoneriSecretCard(
              pick: KoneriSecrets.pickForDialog(draw: (_) => 0),
              onClose: () => closed = true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('コネリちゃんのヒミツ'), findsOneWidget);
    expect(
      tester.widget<KoneriPortrait>(find.byType(KoneriPortrait)).rare,
      isTrue,
    );
    await tester.tap(find.text('閉じる'));
    expect(closed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('読み込みが0.3秒を超えたときだけ小さい札を出し、終われば消える', (tester) async {
    await tester.pumpWidget(app(const KoneriLoading()));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(KoneriCompactCard), findsNothing);
    await tester.pumpWidget(app(const Text('済み')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(KoneriCompactCard), findsNothing);

    await tester.pumpWidget(app(const KoneriLoading()));
    await tester.pump(const Duration(milliseconds: 350));
    final card = tester.widget<KoneriCompactCard>(
      find.byType(KoneriCompactCard),
    );
    // 読み込みの間は同じ文のまま
    await tester.pump(const Duration(seconds: 5));
    expect(
      tester.widget<KoneriCompactCard>(find.byType(KoneriCompactCard)).pick,
      same(card.pick),
    );

    // 大きい札と重ねない
    await tester.tap(find.byType(KoneriButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(KoneriSecretCard), findsOneWidget);
    expect(find.byType(KoneriCompactCard), findsNothing);
    await tester.tap(find.text('閉じる'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.pumpWidget(app(const Text('済み')));
    expect(find.byType(KoneriCompactCard), findsNothing);
  });

  testWidgets('ヒミツを非表示にしても読み込み表示と手動の札は使える', (tester) async {
    await tester.pumpWidget(
      const KoneriPresentationScope(
        showLoadingTips: false,
        child: MaterialApp(
          home: Scaffold(
            body: KoneriLoading(),
            floatingActionButton: KoneriButton(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(KoneriCompactCard), findsNothing);
    await tester.tap(find.byType(KoneriButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(KoneriSecretCard), findsOneWidget);
    await tester.tap(find.text('閉じる'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('読み込みが2つ重なっても、札は1枚', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [KoneriLoadingCard(), KoneriLoadingCard()],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(KoneriCompactCard), findsOneWidget);
  });
}
