import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
                  Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(NoveltyRadius.m),
                    ),
                    child: SvgPicture.asset(
                      'assets/app_icon/base.svg',
                      colorFilter: ColorFilter.mode(
                        scheme.onPrimaryContainer,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                  const SizedBox(width: NoveltySpace.l),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Novelty-local',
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
            _buildQuickActions(settingsAsync),
            _buildFeaturesSection(),
            _buildSettingsSection(),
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

  Widget _buildFeaturesSection() {
    return SettingsGroup(
      title: '機能',
      children: [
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
                'https://github.com/SYSTEMA556/Novelty-local/blob/feat/local-text-file/docs/novelty-local/README.md';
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
