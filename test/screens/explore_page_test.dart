import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_index.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/aozora/aozora_view.dart';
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

    testWidgets('青空文庫の見せ方を選べる', (tester) async {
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
      expect(find.byType(BookCover), findsWidgets);
      expect(find.byType(ListTile), findsNothing);
      // 本棚にある1冊は印だけ、ほかは入れるボタン
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byTooltip('本棚に入れる'), findsWidgets);
      expect(tester.takeException(), isNull);

      Future<void> look(AozoraLook look) async {
        await tester.tap(find.byTooltip('見せ方'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(look.label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await look(AozoraLook.quiet);
      expect(find.byType(BookCover), findsWidgets);
      await look(AozoraLook.plain);
      expect(find.byType(BookCover), findsWidgets);
      await look(AozoraLook.list);
      expect(find.byType(BookCover), findsNothing);
      expect(find.byType(ListTile), findsWidgets);
    });

    testWidgets('検索・文章量・並び順を、組み合わせて使える', (tester) async {
      SharedPreferences.setMockInitialValues({});
      AozoraWork work(String id, String title, String author) =>
          AozoraWork(id: id, title: title, author: author, textUrl: '');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isOfflineModeProvider.overrideWithValue(true),
            searchStateProvider.overrideWithValue(const SearchState()),
            aozoraCatalogProvider.overrideWithBuild(
              (ref, notifier) => AozoraCatalog([
                work('1', '順位なしの短編', '太宰治'),
                work('2', '二位の短編', '太宰治'),
                work('3', '一位の短編', '太宰治'),
                work('4', '長編', '太宰治'),
                work('5', '別人の短編', '夏目漱石'),
              ], fetchedAt: DateTime(2026)),
            ),
            aozoraIndexProvider.overrideWith(
              (ref) async => AozoraIndex.fromTsv(
                '1\t6000\t\n2\t6000\t2\n3\t12000\t1\n'
                '4\t90000\t3\n5\t6000\t4',
              ),
            ),
            localWorksProvider.overrideWithBuild((ref, notifier) => const []),
          ],
          child: const MaterialApp(home: ExplorePage()),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> pick(String site) async {
        await tester.tap(find.byKey(const Key('app_bar_source_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(site).last);
        await tester.pumpAndSettle();
      }

      await pick('青空文庫');
      expect(find.text('5作品'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '太宰治');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('4作品'), findsOneWidget);

      await tester.tap(find.byTooltip('文章量で絞り込む'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('短編'));
      await tester.pumpAndSettle();
      expect(find.text('3作品'), findsOneWidget);

      // 外を押して閉じたら、何も変わらない
      await tester.tap(find.byTooltip('並び替え'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('新しい順'), findsOneWidget);

      await tester.tap(find.byTooltip('並び替え'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('人気順'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('見せ方'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AozoraLook.list.label));
      await tester.pumpAndSettle();
      double topOf(String title) => tester.getTopLeft(find.text(title)).dy;
      expect(topOf('一位の短編'), lessThan(topOf('二位の短編')));
      expect(topOf('二位の短編'), lessThan(topOf('順位なしの短編')));
      expect(find.textContaining('順位なし・6,000字・約12分'), findsOneWidget);

      // 見せ方を変えても、別のサイトから戻っても、条件は残る
      await tester.tap(find.byTooltip('見せ方'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AozoraLook.band.label));
      await tester.pumpAndSettle();
      expect(find.byType(BookCover), findsNWidgets(3));
      await pick('小説家になろう');
      await pick('青空文庫');
      expect(find.text('3作品'), findsOneWidget);
      expect(find.text('太宰治'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
