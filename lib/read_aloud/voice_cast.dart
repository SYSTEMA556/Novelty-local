import 'dart:convert';

import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_character.dart';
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
    if (raw != null) _replace(raw);
  }

  /// 保存中の全作品の配役。
  static String snapshot() => jsonEncode(_works);

  static void _replace(String raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final parsed = {
      for (final entry in data.entries)
        entry.key: Map<String, String>.from(entry.value as Map),
    };
    _works
      ..clear()
      ..addAll(parsed);
  }

  /// 旧形式のバックアップには配役がないので現状を維持する。
  static Future<void> restore(String? raw) async {
    if (raw == null) return;
    final prefs = await SharedPreferences.getInstance();
    final previous = snapshot();
    _replace(raw);
    try {
      if (!await prefs.setString(_key, raw)) {
        throw StateError('配役を保存できませんでした');
      }
    } on Object {
      _replace(previous);
      rethrow;
    }
  }

  /// 削除済みの声を飛ばし、台詞用、地の文の順に戻す。
  static String? available(
    String? cast,
    String? dialogue,
    String? narration,
    Set<String>? installed,
  ) {
    for (final voice in [cast, dialogue]) {
      if (voice == null) continue;
      if (!voice.startsWith(voicevoxVoicePrefix)) return voice;
      final character = voicevoxCharacterOf(voice);
      if (character != null &&
          (installed == null || installed.contains(character.model))) {
        return voice;
      }
    }
    return narration;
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

  // 台詞の始まり・終わり（毎回作らないよう、ここで1回だけ作る）
  static final _opening = RegExp('^[「『]');
  static final _closing = RegExp(r'[」』]$');

  /// 「名前＋台詞」と「台詞＋と名前が」の両方を認識する。
  static String? resolve(
    List<SpeechSegment> lines,
    int index,
    Map<String, String> cast,
  ) {
    if (cast.isEmpty || index < 0 || index >= lines.length) return null;
    var start = index;
    var end = index;
    bool opens(int i) => _opening.hasMatch(lines[i].text);
    bool closes(int i) => _closing.hasMatch(lines[i].text);
    while (start > 0 && !opens(start) && !closes(start - 1)) {
      if (lines[start].start - lines[start - 1].end > 1) break;
      start--;
    }
    if (!opens(start)) return null;
    while (end + 1 < lines.length && !closes(end) && !opens(end + 1)) {
      if (lines[end + 1].start - lines[end].end > 1) break;
      end++;
    }
    final before = start == 0 ? '' : lines[start - 1].text.trim();
    final after = end + 1 == lines.length ? '' : lines[end + 1].text.trim();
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
