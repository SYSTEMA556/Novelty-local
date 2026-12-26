import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/domain/ranking_filter_state.dart';
import 'package:novelty/domain/search_state.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/screens/explore_page.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExplorePage', () {
    testWidgets('オフラインモード中はオフライン用の画面が表示される', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
            rankingFilterStateProvider(
              NovelSource.narou,
              'd',
            ).overrideWithValue(const RankingFilterState()),
          ],
          child: const MaterialApp(
            home: ExplorePage(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(
        find.text('オフラインモード中は検索・ランキングを利用できません'),
        findsOneWidget,
      );
      expect(find.text('ライブラリに戻る'), findsOneWidget);
    });

    testWidgets('オフラインモード中に検索アイコンをタップすると説明が表示される', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
            rankingFilterStateProvider(
              NovelSource.narou,
              'd',
            ).overrideWithValue(const RankingFilterState()),
          ],
          child: const MaterialApp(
            home: ExplorePage(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(
          SnackBar,
          'オフラインモード中は検索・ランキングを利用できません',
        ),
        findsOneWidget,
      );
    });

    testWidgets('オフラインモード中にフィルターアイコンをタップすると説明が表示される', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
            rankingFilterStateProvider(
              NovelSource.narou,
              'd',
            ).overrideWithValue(const RankingFilterState()),
          ],
          child: const MaterialApp(
            home: ExplorePage(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.filter_list));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(
          SnackBar,
          'オフラインモード中は検索・ランキングを利用できません',
        ),
        findsOneWidget,
      );
    });

    testWidgets('プロバイダ切替でランキングタブが切り替わる', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
          ],
          child: const MaterialApp(
            home: ExplorePage(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 初期状態はなろう（四半期タブあり）
      expect(find.text('四半期'), findsOneWidget);

      // カクヨムに切り替える
      await tester.tap(find.byKey(const Key('app_bar_source_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('カクヨム').last);
      await tester.pumpAndSettle();

      // カクヨムのランキング種別（年間タブ）が表示される
      expect(find.text('年間'), findsOneWidget);
      expect(find.text('四半期'), findsNothing);
    });

    testWidgets('青空文庫に切り替えると、探す欄が出てランキングは消える', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
            aozoraCatalogProvider.overrideWithBuild(
              (ref, notifier) =>
                  AozoraCatalog(const [], fetchedAt: DateTime(2026)),
            ),
            localWorksProvider.overrideWithBuild((ref, notifier) => const []),
          ],
          child: const MaterialApp(home: ExplorePage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('app_bar_source_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('青空文庫').last);
      await tester.pumpAndSettle();
      expect(find.text('作品名・作者・よみがな'), findsOneWidget);
      expect(find.text('四半期'), findsNothing);
      expect(find.byIcon(Icons.filter_list), findsNothing);

      // 元のサイトへ戻れる
      await tester.tap(find.byKey(const Key('app_bar_source_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('小説家になろう').last);
      await tester.pumpAndSettle();
      expect(find.text('四半期'), findsOneWidget);
    });

    testWidgets('青空文庫も、カード表示に切り替えられる', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final works = [
        for (var i = 0; i < 9; i++)
          AozoraWork(id: '$i', title: '作品$i', author: '作者', textUrl: ''),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
            aozoraCatalogProvider.overrideWithBuild(
              (ref, notifier) =>
                  AozoraCatalog(works, fetchedAt: DateTime(2026)),
            ),
            localWorksProvider.overrideWithBuild(
              (ref, notifier) => [
                LocalWork(
                  id: LocalLibraryStore.idForFileName(works.first.fileName),
                  title: works.first.title,
                  fileName: works.first.fileName,
                  charCount: 100,
                  addedAt: DateTime(2026),
                ),
              ],
            ),
          ],
          child: const MaterialApp(home: ExplorePage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('app_bar_source_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('青空文庫').last);
      await tester.pumpAndSettle();
      expect(find.byType(BookCover), findsNothing);

      await tester.tap(find.byTooltip('カードで表示'));
      await tester.pumpAndSettle();
      expect(find.byType(BookCover), findsWidgets);
      expect(find.byType(ListTile), findsNothing);
      // 本棚にある1冊は印だけ、ほかは入れるボタン
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byTooltip('本棚に入れる'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('一覧で表示'));
      await tester.pumpAndSettle();
      expect(find.byType(BookCover), findsNothing);
      expect(find.byType(ListTile), findsWidgets);
    });
  });
}
