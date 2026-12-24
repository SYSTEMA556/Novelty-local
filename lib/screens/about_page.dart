import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

/// "アプリについて"ページのウィジェット。
class AboutPage extends StatefulWidget {
  /// コンストラクタ。
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch $url')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('アプリについて'),
      ),
      body: ListView(
        children: [
          const SizedBox(height: 32),
          Center(
            child: SvgPicture.asset(
              'assets/app_icon/base.svg',
              width: 100,
              height: 100,
              colorFilter: ColorFilter.mode(
                Theme.of(context).colorScheme.primary,
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(height: 32),
          ListTile(
            title: const Text('更新情報'),
            onTap: () => _launchUrl(
              'https://github.com/SYSTEMA556/Novelty-local/releases/tag/apk-latest',
            ),
          ),
          ListTile(
            title: const Text('ソースコード'),
            onTap: () =>
                _launchUrl('https://github.com/SYSTEMA556/Novelty-local'),
          ),
          ListTile(
            title: const Text('元のアプリ Novelty（L4Ph 氏）'),
            subtitle: const Text('このアプリは、これに機能を足した非公式の改造版です'),
            onTap: () => _launchUrl('https://github.com/L4Ph/Novelty'),
          ),
          ListTile(
            title: const Text('読み上げの声・同梱物の表記'),
            subtitle: const Text('VOICEVOX ほか'),
            onTap: () => _launchUrl(
              'https://github.com/SYSTEMA556/Novelty-local/blob/feat/local-text-file/THIRD_PARTY_NOTICES.md',
            ),
          ),
          ListTile(
            title: const Text('ライセンス'),
            onTap: () =>
                _launchUrl('https://github.com/L4Ph/Novelty/blob/main/LICENSE'),
          ),
          ListTile(
            title: const Text('オープンソースライセンス'),
            onTap: () {
              showLicensePage(
                context: context,
                applicationName: 'Novelty',
                applicationLegalese: '© ${DateTime.now().year} L4Ph',
              );
            },
          ),
          ListTile(
            title: const Text('プライバシーポリシー'),
            onTap: () => _launchUrl(
              'https://github.com/SYSTEMA556/Novelty-local/blob/feat/local-text-file/PRIVACY_POLICY.md',
            ),
          ),
        ],
      ),
    );
  }
}
