import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/motion.dart';

void main() {
  Widget app({bool still = false}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 120,
          child: Builder(
            builder: (context) => BookCover(
              title: '見本',
              colorSeed: '作者',
              onTap: () => Navigator.of(context).push(
                BookOpenRoute<void>(
                  from: BookOpening.take(),
                  builder: (_) => const Scaffold(body: Text('本文')),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('表紙を押すと本文が開き、戻ると表紙に戻る', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.byType(BookCover));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // 広がっている途中は、押した表紙と本文の両方がある
    expect(find.text('本文'), findsOneWidget);
    expect(find.byType(BookCover), findsNWidgets(2));
    await tester.pumpAndSettle();
    expect(find.byType(BookCover), findsNothing);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('本文'), findsNothing);
    expect(find.byType(BookCover), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('アニメーションを減らす設定なら、すぐ切り替わる', (tester) async {
    await tester.pumpWidget(app(still: true));
    await tester.tap(find.byType(BookCover));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('本文'), findsOneWidget);
    expect(find.byType(ClipRRect), findsNothing);
  });

  testWidgets('アニメーションを減らす設定なら、読み込みの影も動かない', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true, size: Size(400, 800)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: BookSkeleton(grid: true),
        ),
      ),
    );
    // 動き続けていれば、ここで時間切れになる
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('覚えた表紙は、1回だけ使える', () {
    expect(BookOpening.take(), isNull);
  });
}
