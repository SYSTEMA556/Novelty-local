import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/domain/search_state.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/koneri_secrets/koneri_dialog.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/settings_group.dart';
import 'package:url_launcher/url_launcher.dart';

/// "もっと"ページ（設定ハブ）のウィジェット。
class MorePage extends ConsumerStatefulWidget {
  /// コンストラクタ
  const MorePage({super.key});

  @override
  ConsumerState<MorePage> createState() => _MorePageState();
}

class _MorePageState extends ConsumerState<MorePage> {
  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: NoveltySpace.xl),
          children: [
            // 見出し（ロゴと名前を小さく。以前は上の 200 がロゴだけだった）
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NoveltySpace.xl,
                NoveltySpace.xl,
                NoveltySpace.xl,
                NoveltySpace.l,
              ),
              child: Row(
                children: [
                  // 押すと、コネリちゃんのヒミツ
                  KoneriButton(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(NoveltyRadius.m),
                      child: Image.asset(
                        'assets/app_icon/shoon.png',
                        width: 52,
                        height: 52,
                        cacheWidth: 208,
                      ),
                    ),
                  ),
                  const SizedBox(width: NoveltySpace.l),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '書音コネリ',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Web小説と手元のテキストを、読む・聴く',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _buildFeaturesSection(settingsAsync.value),
            _buildQuickActions(settingsAsync),
            _buildSettingsSection(),
            _buildAdultSection(settingsAsync.value),
            _buildAppInfoSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(AsyncValue<AppSettings> settingsAsync) {
    final settings = settingsAsync.value;
    return SettingsGroup(
      title: 'モード',
      children: [
        SettingsSwitchTile(
          icon: Icons.cloud_off,
          color: const Color(0xFF5F6270),
          title: 'オフラインモード',
          subtitle: '通信を行わず、保存済みのコンテンツのみ利用します',
          value: settings?.isOfflineMode ?? false,
          onChanged: settings == null
              ? null
              : (value) async {
                  await ref
                      .read(settingsProvider.notifier)
                      .setIsOfflineMode(isOfflineMode: value);
                },
        ),
        SettingsSwitchTile(
          icon: Icons.visibility_off,
          color: const Color(0xFF4A3A6B),
          title: 'シークレットモード',
          subtitle: '閲覧履歴の記録を一時停止します',
          value: settings?.isIncognito ?? false,
          onChanged: settings == null
              ? null
              : (value) async {
                  await ref
                      .read(settingsProvider.notifier)
                      .setIsIncognito(isIncognito: value);
                },
        ),
      ],
    );
  }

  Widget _buildFeaturesSection(AppSettings? settings) {
    return SettingsGroup(
      title: '機能',
      children: [
        if (KoneriGuideHost.maybeOf(context) case final guide?)
          SettingsTile(
            icon: Icons.tour_outlined,
            color: const Color(0xFF506453),
            title: 'チュートリアル',
            subtitle: 'コネリさんの操作案内を最初から見る',
            onTap: () async {
              await guide.restart();
              if (mounted) const LibraryRoute().go(context);
            },
          ),
        SettingsSwitchTile(
          icon: Icons.auto_awesome_outlined,
          color: const Color(0xFF794044),
          title: '読み込み中のコネリちゃん',
          subtitle: 'ヒミツの自動表示。オフでもコネリちゃんのボタンから読めます',
          value: settings?.koneriLoadingTips ?? true,
          onChanged: settings == null
              ? null
              : (enabled) async {
                  await ref
                      .read(settingsProvider.notifier)
                      .setKoneriLoadingTips(enabled: enabled);
                },
        ),
        SettingsTile(
          icon: Icons.download,
          color: const Color(0xFF2B7180),
          title: 'ダウンロードキュー',
          subtitle: '保存中・保存待ちの作品',
          onTap: () => const DownloadsRoute().go(context),
        ),
      ],
    );
  }

  Widget _buildSettingsSection() {
    return SettingsGroup(
      title: '設定',
      children: [
        SettingsTile(
          icon: Icons.palette_outlined,
          color: const Color(0xFFB4583A),
          title: '一般設定',
          subtitle: 'ライト・ダークの切り替え',
          onTap: () => const AppearanceSettingsRoute().go(context),
        ),
        SettingsTile(
          icon: Icons.chrome_reader_mode_outlined,
          color: const Color(0xFF2E4B71),
          title: '閲覧設定',
          subtitle: '文字の大きさ・行間・縦書き・色調',
          onTap: () => const ReaderSettingsRoute().go(context),
        ),
        SettingsTile(
          icon: Icons.storage_outlined,
          color: const Color(0xFF2F5D50),
          title: 'データとストレージ',
          subtitle: 'バックアップ・復元・キャッシュの削除',
          onTap: () => const DataStorageRoute().go(context),
        ),
      ],
    );
  }

  /// 成人向けのサイト（最初は切ってある。入れるときに年齢を確かめる）
  Widget _buildAdultSection(AppSettings? settings) {
    return SettingsGroup(
      title: '成人向け（18歳以上）',
      children: [
        SettingsSwitchTile(
          icon: Icons.eighteen_up_rating_outlined,
          color: const Color(0xFF8E2A4B),
          title: '成人向けサイトを使う',
          subtitle: 'ノクターン・ムーンライト・ミッドナイトノベルズ',
          value: settings?.adultSitesEnabled ?? false,
          onChanged: settings == null ? null : _setAdultSites,
        ),
      ],
    );
  }

  Future<void> _setAdultSites(bool enabled) async {
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(settingsProvider.notifier);
    if (enabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => const _AdultConfirmDialog(),
      );
      if (confirmed != true) return;
    } else {
      // 成人向けの検索結果を画面に残さない
      ref.read(searchStateProvider.notifier).reset();
    }
    await notifier.setAdultSitesEnabled(enabled: enabled);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? '「見つける」の上のサイト名から「なろうR18」を選べます'
              : '成人向けの作品を、本棚や履歴からも隠しました（消してはいません）',
        ),
      ),
    );
  }

  Widget _buildAppInfoSection() {
    return SettingsGroup(
      title: 'アプリ情報',
      children: [
        SettingsTile(
          icon: Icons.info_outline,
          color: const Color(0xFF6B4A32),
          title: 'アプリについて',
          onTap: () => const AboutRoute().go(context),
        ),
        SettingsTile(
          icon: Icons.help_outline,
          color: const Color(0xFFA0722A),
          title: 'ヘルプ',
          subtitle: '使い方と、読み上げ・配役の説明',
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            // このフォークの解説書（元のアプリのヘルプには、足した機能の説明が無い）
            const url =
                'https://github.com/SYSTEMA556/shoon-koneri/blob/feat/local-text-file/docs/novelty-local/README.md';
            if (!await launchUrl(Uri.parse(url))) {
              messenger.showSnackBar(
                const SnackBar(content: Text('ヘルプを開けませんでした')),
              );
            }
          },
        ),
      ],
    );
  }
}

/// 成人向けサイトを使う前の年齢確認。
class _AdultConfirmDialog extends StatelessWidget {
  const _AdultConfirmDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.eighteen_up_rating_outlined),
      title: const Text('18歳以上ですか？'),
      content: const Text(
        'ここから先のサイトには、18歳未満の方が見てはいけない作品が含まれます。\n\n'
        '「18歳以上です」を選ぶと、各サイトの年齢確認にも同じ答えを送ります。\n\n'
        '切っている間は、本棚・履歴・しおり・記録にも出しません。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('いいえ'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('18歳以上です'),
        ),
      ],
    );
  }
}
