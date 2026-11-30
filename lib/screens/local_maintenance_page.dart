/// 「取り込みと整理」の画面（フォークで追加）。
///
/// ローカル本棚の ⋮ メニューに平らに並んでいた、取り込み・読み込み方・
/// 作者の読み取りに関する操作を、説明つきで1か所にまとめる。
/// 重い操作（全作品の作者の再判定）は最後に、色を変えて置く。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/local_library/local_library_providers.dart';
import 'package:novelty/screens/local_import.dart';
import 'package:novelty/screens/local_meta_rules_page.dart';
import 'package:novelty/screens/local_text_options_sheet.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 取り込みと整理の画面。
class LocalMaintenancePage extends ConsumerWidget {
  /// コンストラクタ。
  const LocalMaintenancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(localWorksProvider).value?.length;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('取り込みと整理')),
      body: ListView(
        padding: const EdgeInsets.all(NoveltySpace.m),
        children: [
          _Section(
            title: '取り込む',
            children: [
              _ActionTile(
                icon: Icons.add_circle_outline,
                title: '作品を取り込む',
                subtitle: 'フォルダ・ファイルから .txt と .epub を本棚に入れます',
                onTap: () => unawaited(showLocalImportSheet(context, ref)),
              ),
              _ActionTile(
                icon: Icons.sync,
                title: '取り込んだフォルダを再スキャン',
                subtitle: '増えたファイルを足し、書き換わったものを取り込み直します',
                onTap: () => unawaited(showRescanSheet(context, ref)),
              ),
            ],
          ),
          _Section(
            title: '読み込み方',
            children: [
              _ActionTile(
                icon: Icons.text_snippet_outlined,
                title: 'テキストの読み込み設定',
                subtitle: '文字コードの変換・注記の掃除・全角半角・ルビの乱れの除去',
                onTap: () =>
                    unawaited(showLocalTextOptionsSheet(context, ref)),
              ),
              _ActionTile(
                icon: Icons.rule,
                title: '作者の読み取りルール',
                subtitle: 'ファイル名から作者と作品名を読み取る決まりを編集します',
                onTap: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LocalMetaRulesPage(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          _Section(
            title: 'まとめて直す',
            children: [
              _ActionTile(
                icon: Icons.manage_search,
                color: scheme.error,
                title: '全作品の作者を再判定',
                subtitle: [
                  if (count != null) '$count 件すべてが対象です。',
                  '今のルールで作者・作品名を読み取り直します。',
                  '件数が多いと数十秒かかります（確認してから始めます）。',
                ].join(),
                onTap: () => unawaited(runRedetectAll(context, ref)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: NoveltySpace.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              NoveltySpace.s,
              0,
              0,
              NoveltySpace.s,
            ),
            child: Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = color ?? scheme.primary;
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(NoveltySpace.s),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(NoveltyRadius.s),
        ),
        child: Icon(icon, color: tint),
      ),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
