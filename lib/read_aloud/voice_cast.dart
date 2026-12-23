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
    // 「花」と「花子」のように重なる名前は、長いほうを先に見る
    final names = cast.keys.where((n) => n.isNotEmpty).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    // 台本の形（花子「……」）と「……」と花子が、を先に見る（いちばん確か）
    for (final name in names) {
      if (before == name || before == '$name：' || before == '$name:') {
        return cast[name];
      }
    }
    for (final name in names) {
      if (_isSaidBy(after, name, needsVerb: !after.startsWith('と'))) {
        return cast[name];
      }
    }
    // 「花子は言った。」のすぐ後の台詞。
    // ただし前の台詞の話し手を説明している文なら、改行のあとの台詞は返事なので
    // （「行くよ」↵花子は言った。↵「うん」）、花子の声にはしない
    final explainsPrevious =
        start >= 2 &&
        closes(start - 2) &&
        lines[start].start - lines[start - 1].end > 0;
    if (explainsPrevious) return null;
    for (final name in names) {
      if (_isSaidBy(before, name, needsVerb: true)) return cast[name];
    }
    return null;
  }

  // 話したことを表す言葉
  static final _saying = RegExp(
    '言(?!葉)|云|話し|答え|叫|尋ね|訊|問(?!題)|呟|つぶや|囁|怒鳴',
  );

  // 名前の後ろに付く呼び方
  static const _honorifics = ['', 'さん', 'ちゃん', 'くん', '君', '様', 'さま'];

  /// 地の文 [text] が「（と、）花子が（は・も）……言った」の形か。
  static bool _isSaidBy(String text, String name, {required bool needsVerb}) {
    var rest = text;
    if (rest.startsWith('と')) rest = rest.substring(1);
    if (rest.startsWith('、')) rest = rest.substring(1);
    if (!rest.startsWith(name)) return false;
    rest = rest.substring(name.length);
    final named = _honorifics.any(
      (h) => ['が', 'は', 'も'].any((p) => rest.startsWith('$h$p')),
    );
    return named && (!needsVerb || _saying.hasMatch(rest));
  }

  static final _speakerBefore = RegExp(r'^([^\s、。！？…「」『』（）]{1,8})[：:]?$');
  static final _speakerAfter = RegExp(
    '^と、?([一-龠々ァ-ヶー]{1,8})(?:さん|ちゃん|くん|君|様)?[がは]',
  );

  /// 本文から、話し手らしい名前を多い順に拾う（配役を決めるときの候補）。
  ///
  /// 2回以上出たものだけ。機械的に拾うので、名前でないものも混ざる。
  static List<String> candidates(SpeechDocument document, {int limit = 12}) {
    final counts = <String, int>{};
    final lines = document.segments;
    void add(String? name) {
      if (name != null) counts[name] = (counts[name] ?? 0) + 1;
    }

    for (var i = 0; i < lines.length; i++) {
      if (i + 1 < lines.length &&
          _opening.hasMatch(lines[i + 1].text) &&
          lines[i + 1].start - lines[i].end <= 1) {
        add(_speakerBefore.firstMatch(lines[i].text.trim())?.group(1));
      }
      if (i > 0 && _closing.hasMatch(lines[i - 1].text)) {
        add(_speakerAfter.firstMatch(lines[i].text.trim())?.group(1));
      }
    }
    final names = counts.keys.where((n) => counts[n]! >= 2).toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return names.take(limit).toList();
  }

  /// 本文の位置を変えずに配役を引く。
  static String? lookup(String? scope, SpeechDocument document, int index) {
    final cast = _works[scope];
    return cast == null ? null : resolve(document.segments, index, cast);
  }
}
