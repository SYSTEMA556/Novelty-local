import 'dart:convert';

import 'package:novelty/read_aloud/speech_document.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 作品別の配役。名前が明示されたときだけ声を切り替える。
class VoiceCast {
  VoiceCast._();

  static const _key = 'reader.cast.v1';
  static final _works = <String, Map<String, String>>{};

  /// その作品の登録済み配役。
  static Map<String, String> forWork(String scope) =>
      Map.unmodifiable(_works[scope] ?? const <String, String>{});

  /// 起動時に保存済みの配役を復元する。
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    for (final entry in data.entries) {
      _works[entry.key] = Map<String, String>.from(entry.value as Map);
    }
  }

  /// 声を登録する。null の場合は解除する。
  static Future<void> assign(String scope, String name, String? voice) async {
    final prefs = await SharedPreferences.getInstance();
    final cast = _works.putIfAbsent(scope, () => {});
    if (voice == null) {
      cast.remove(name);
    } else {
      cast[name] = voice;
    }
    await prefs.setString(_key, jsonEncode(_works));
  }

  /// 「名前＋台詞」と「台詞＋と名前が」の両方を認識する。
  static String? resolve(
    List<SpeechSegment> lines,
    int index,
    Map<String, String> cast,
  ) {
    if (cast.isEmpty || index < 0 || index >= lines.length) return null;
    final before = index == 0 ? '' : lines[index - 1].text.trim();
    final after = index + 1 == lines.length ? '' : lines[index + 1].text.trim();
    for (final entry in cast.entries) {
      final name = entry.key;
      if (name.isEmpty) continue;
      if (before == name || before == '$name：' || before == '$name:' ||
          after.startsWith('と$nameが') || after.startsWith('と$nameは')) {
        return entry.value;
      }
    }
    return null;
  }

  /// 本文の位置を変えずに配役を引く。
  static String? lookup(String? scope, SpeechDocument document, int index) {
    final cast = _works[scope];
    return cast == null ? null : resolve(document.segments, index, cast);
  }
}
