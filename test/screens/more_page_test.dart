import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/screens/more_page.dart';
import 'package:novelty/sites/adult_sites.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// path_providerのモック実装
class FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async {
    return '/mock/documents';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PathProviderPlatform.instance = FakePathProviderPlatform();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    // 他のテストへの状態漏れを防ぐため、モックSharedPreferencesをリセットする
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('オフラインモードスイッチが表示される', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MorePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('オフラインモード'), findsOneWidget);
    expect(find.text('通信を行わず、保存済みのコンテンツのみ利用します'), findsOneWidget);
  });

  testWidgets('オフラインモードスイッチを切り替えると設定が永続化される', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MorePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // オフラインモードのSwitchListTileを明示的に指定
    final switchListTile = find.widgetWithText(SwitchListTile, 'オフラインモード');
    expect(switchListTile, findsOneWidget);

    await tester.tap(switchListTile);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('is_offline_mode'), isTrue);
  });

  testWidgets('チュートリアルを押すと完了済みの案内を最初から再開する', (tester) async {
    SharedPreferences.setMockInitialValues({
      'koneri.guide.v1.step': 'done',
    });
    final router = GoRouter(
      initialLocation: '/more',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('ライブラリ')),
        GoRoute(path: '/more', builder: (_, _) => const MorePage()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, child) => KoneriGuideHost(child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('チュートリアル'), findsOneWidget);
    await tester.tap(find.text('チュートリアル'));
    await tester.pumpAndSettle();

    expect(find.text('ライブラリ'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('koneri.guide.v1.step'), 'library');
  });

  group('成人向けサイト', () {
    final toggle = find.widgetWithText(SwitchListTile, '成人向けサイトを使う');

    Future<ProviderContainer> open(WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: MorePage())),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        toggle,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(tester.element(find.byType(MorePage)));
    }

    testWidgets('最初は切ってあり、いいえと答えると切ったまま', (tester) async {
      final container = await open(tester);
      expect(
        container.read(visibleSourcesProvider),
        isNot(contains(NovelSource.novel18)),
      );

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('いいえ'));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('adult_sites_enabled'), isNull);
      expect(
        container.read(visibleSourcesProvider),
        isNot(contains(NovelSource.novel18)),
      );
    });

    testWidgets('18歳以上と答えると使え、切ると隠れる', (tester) async {
      final container = await open(tester);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '18歳以上です'));
      await tester.pumpAndSettle();
      expect(
        container.read(visibleSourcesProvider),
        contains(NovelSource.novel18),
      );

      // 切るときは確かめない
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        container.read(visibleSourcesProvider),
        isNot(contains(NovelSource.novel18)),
      );
    });
  });
}
