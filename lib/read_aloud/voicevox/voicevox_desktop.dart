/// Windows 版の VOICEVOX（フォークで追加）。
///
/// Android の VoicevoxBridge.kt と同じ頼みごと（prepare・synthesize・play など）を、
/// 公式の voicevox_core.dll（C API）を Dart の FFI で直接呼んでこなす。
///
/// 仕組み（たとえると、厨房と配膳係）:
/// - 声を作るのは別の isolate（厨房）。作るあいだは手が離せない（FFI の呼び出しは
///   終わるまで戻らない）ので、画面を動かす isolate とは分けてある。
///   注文は優先度順に作る（今読む文が先、先読みは後）。
/// - 鳴らすのも別の isolate（配膳係）で、Windows の PlaySound を使う。
///   止めるときは、画面側から PlaySound(NULL) を呼ぶと配膳係の再生も終わる。
///
/// 置き場所（CI が novelty.exe の隣に置く）:
/// - voicevox_core.dll・voicevox_onnxruntime.dll・kanalizer_jni.dll
/// - voicevox/open_jtalk_dic_utf_8-1.11/（辞書）と voicevox/*.vvm（同梱の声）
/// - 追加した声は、アプリのデータの場所の voicevox/extra/
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_native.dart';
import 'package:path_provider/path_provider.dart';

/// 辞書のフォルダ名（CI の Open JTalk 辞書と合わせる）。
const _dictName = 'open_jtalk_dic_utf_8-1.11';

/// 同時に読み込んでおく声のモデルの数（PC はメモリに余裕があるので多め。1つ数百MB）。
const _maxLoadedModels = 6;

/// 先読みする文の数。
const _prefetchDepth = 3;

/// 作った声を残しておく上限の既定（MB）。設定から変えられる。
const _defaultCacheMb = 300;

/// 作った声の保存場所のフォルダ名。
const _diskDirName = 'tts_cache';

/// 声の作り方が変わったら上げる（前の版で作った声を使わないように）。
const _diskVersion = 1;

/// Windows 版の VOICEVOX。
class VoicevoxDesktop implements VoicevoxNative {
  VoicevoxDesktop._();

  /// ひとつだけの入口。
  static final instance = VoicevoxDesktop._();

  /// novelty.exe のあるフォルダ。
  static String get appDir => File(Platform.resolvedExecutable).parent.path;

  static String get _voicevoxDir => '$appDir${Platform.pathSeparator}voicevox';

  _Worker? _worker;
  bool _ready = false;
  int _playToken = 0;

  @override
  Future<Object?> call(String method, [Map<String, Object?>? arguments]) {
    final args = arguments ?? const <String, Object?>{};
    return switch (method) {
      'status' => Future.value({'available': _available(), 'ready': _ready}),
      'prepare' => _prepare().then((_) => true),
      'models' => _models(),
      'extraDir' => _extraDir().then((d) => d.path),
      'installModel' => _installModel(args),
      'removeModel' => _removeModel(args['name']! as String),
      'kanalize' => _kanalize(
        (args['words'] as List? ?? const []).cast<String>(),
      ),
      'synthesize' => _synthesize(args),
      'prefetch' => _prefetch(args),
      'configure' => _configure(args),
      'play' => _play(args['path']! as String),
      'stop' => _stop(),
      'cancelPending' => _cancelPending(),
      'lastTiming' => _lastTiming(),
      'diskCache' => _diskInfo(),
      'clearDiskCache' => _clearDisk().then((_) => _diskInfo()),
      _ => Future.error(
        MissingPluginException('VOICEVOX（Windows）に $method はありません'),
      ),
    };
  }

  static bool _available() {
    final sep = Platform.pathSeparator;
    bool file(String name) => File('$appDir$sep$name').existsSync();
    if (!file('voicevox_core.dll') || !file('voicevox_onnxruntime.dll')) {
      return false;
    }
    if (!Directory('$_voicevoxDir$sep$_dictName').existsSync()) return false;
    return _bundledModels().isNotEmpty;
  }

  static List<String> _bundledModels() {
    final dir = Directory(_voicevoxDir);
    if (!dir.existsSync()) return const [];
    return [
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.vvm')) f.uri.pathSegments.last,
    ]..sort();
  }

  static Future<Directory> _extraDir() async {
    final base = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    return Directory('${base.path}${sep}voicevox${sep}extra')
      ..createSync(recursive: true);
  }

  static Future<List<String>> _extraModels() async {
    final dir = await _extraDir();
    return [
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.vvm')) f.uri.pathSegments.last,
    ]..sort();
  }

  Future<Map<String, Object?>> _models() async => {
    'bundled': _bundledModels(),
    'extra': await _extraModels(),
  };

  Future<_Worker> _workerReady() async => _worker ??= await _Worker.spawn();

  Future<void> _prepare() async {
    if (_ready) return;
    final sep = Platform.pathSeparator;
    final extra = await _extraDir();
    final worker = await _workerReady();
    await worker.request('prepare', {
      'core': '$appDir${sep}voicevox_core.dll',
      'ort': '$appDir${sep}voicevox_onnxruntime.dll',
      'dict': '$_voicevoxDir$sep$_dictName',
      'models': [
        for (final name in _bundledModels()) '$_voicevoxDir$sep$name',
        for (final name in await _extraModels()) '${extra.path}$sep$name',
      ],
      'cache': (await _diskDir()).path,
    }, priority: _Priority.setup);
    _ready = true;
    // 前の版は一時フォルダに置いていた。残っていれば片付ける
    unawaited(_removeOldTemp());
  }

  Future<void> _removeOldTemp() async {
    final sep = Platform.pathSeparator;
    try {
      await Directory(
        '${Directory.systemTemp.path}${sep}novelty_voicevox',
      ).delete(recursive: true);
    } on Object {
      // 無ければよい
    }
  }

  // ---- 作った声の保存場所（アプリを閉じても残る。Android と同じ考え方） ----

  Directory? _disk;
  int _limitBytes = _defaultCacheMb << 20;

  // 保存している声の合計（バイト）。null はまだ数えていない
  int? _diskBytes;

  Future<Directory> _diskDir() async {
    final known = _disk;
    if (known != null) return known;
    final base = await getApplicationCacheDirectory();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}$_diskDirName',
    );
    await dir.create(recursive: true);
    return _disk = dir;
  }

  Future<List<File>> _savedVoices() async {
    final dir = await _diskDir();
    return [
      await for (final e in dir.list())
        if (e is File && (e.path.endsWith('.wav') || e.path.endsWith('.part')))
          e,
    ];
  }

  Future<Map<String, Object?>> _configure(Map<String, Object?> args) async {
    final mb = args['cacheMb'] as int?;
    if (mb != null) {
      _limitBytes = mb.clamp(50, 16384) << 20;
      unawaited(_trimDisk());
    }
    return {'fullPower': true};
  }

  Future<Map<String, Object?>> _diskInfo() async {
    final files = await _savedVoices();
    var bytes = 0;
    for (final f in files) {
      bytes += await f.length();
    }
    _diskBytes = bytes;
    return {'bytes': bytes, 'files': files.length, 'limitBytes': _limitBytes};
  }

  Future<void> _clearDisk() async {
    for (final f in await _savedVoices()) {
      try {
        await f.delete();
      } on Object {
        // 鳴らしている途中で消せなくてもよい
      }
    }
    _diskBytes = null;
  }

  // 新しく作った声の大きさを足し、上限を超えたら古いものから9割まで減らす
  Future<void> _noteSaved(String path) async {
    try {
      final known = _diskBytes;
      if (known != null) _diskBytes = known + await File(path).length();
      await _trimDisk();
    } on Object catch (e) {
      debugPrint('VOICEVOX の保存場所を片付けられませんでした: $e');
    }
  }

  Future<void> _trimDisk() async {
    final total = _diskBytes ?? (await _diskInfo())['bytes']! as int;
    if (total <= _limitBytes) return;
    final files = await _savedVoices();
    final dated = [
      for (final f in files) (file: f, stat: await f.stat()),
    ]..sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
    var size = dated.fold<int>(0, (sum, e) => sum + e.stat.size);
    final target = _limitBytes ~/ 10 * 9;
    for (final e in dated) {
      if (size <= target) break;
      try {
        await e.file.delete();
        size -= e.stat.size;
      } on Object {
        // 鳴らしている途中のものは消せない。次の機会に消す
      }
    }
    _diskBytes = size;
  }

  Future<String?> _synthesize(Map<String, Object?> args) async {
    await _prepare();
    final worker = await _workerReady();
    final watch = Stopwatch()..start();
    final path = await worker.request('synthesize', {
      ...args,
      'fresh': args['fresh'] ?? false,
    }, priority: _Priority.now);
    worker.lastWaitMs = watch.elapsedMilliseconds;
    if (path is String) unawaited(_noteSaved(path));
    return path as String?;
  }

  Future<void> _prefetch(Map<String, Object?> args) async {
    final ahead = (args['ahead'] as int?) ?? 1;
    if (!_ready || ahead > _prefetchDepth) return;
    final worker = await _workerReady();
    // 待たない（失敗しても今読む文には関係ない）
    unawaited(
      worker
          .request('synthesize', args, priority: _Priority.now + ahead)
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  Future<void> _cancelPending() async {
    _worker?.cancelPending();
  }

  Future<Map<String, Object?>> _lastTiming() async {
    final worker = _worker;
    final mb = ProcessInfo.currentRss ~/ (1024 * 1024);
    return {
      'synthesisMs': worker?.lastSynthesisMs ?? 0,
      'waitMs': worker?.lastWaitMs ?? 0,
      'audioMs': worker?.lastAudioMs ?? 0,
      'nativeMb': mb,
      'peakNativeMb': ProcessInfo.maxRss ~/ (1024 * 1024),
      'javaMb': 0,
      'limitMb': 0,
      'refreshes': 0,
    };
  }

  // ---- 鳴らす ----

  Future<bool> _play(String path) async {
    await _stop();
    final token = ++_playToken;
    final completed = await _playInIsolate(path);
    return completed && token == _playToken;
  }

  Future<void> _stop() async {
    _playToken++;
    _stopWav();
  }

  // ---- 声のモデルの追加・削除 ----

  Future<Map<String, Object?>> _installModel(Map<String, Object?> args) async {
    final downloaded = File(args['path']! as String);
    final name = args['name']! as String;
    final sha256 = args['sha256'] as String?;
    try {
      if (!RegExp(r'^[0-9]+\.vvm$').hasMatch(name)) {
        throw PlatformException(code: 'voicevox', message: '名前が正しくありません');
      }
      if (sha256 != null) {
        final actual = await _sha256InIsolate(downloaded.path);
        if (actual.toLowerCase() != sha256.toLowerCase()) {
          throw PlatformException(
            code: 'voicevox',
            message: 'ダウンロードの確認',
            details: 'ダウンロードしたファイルが壊れています（もう一度お試しください）',
          );
        }
      }
      final target = File(
        '${(await _extraDir()).path}${Platform.pathSeparator}$name',
      );
      final worker = _worker;
      if (worker != null) {
        await worker.request('unload', {
          'path': target.path,
        }, priority: _Priority.setup);
      }
      if (target.existsSync()) target.deleteSync();
      downloaded.renameSync(target.path);
      if (_ready && worker != null) {
        try {
          await worker.request('register', {
            'path': target.path,
          }, priority: _Priority.setup);
        } on Object {
          target.deleteSync();
          rethrow;
        }
      }
      return _models();
    } finally {
      if (downloaded.existsSync()) downloaded.deleteSync();
    }
  }

  Future<Map<String, Object?>> _removeModel(String name) async {
    final target = File(
      '${(await _extraDir()).path}${Platform.pathSeparator}$name',
    );
    await _worker?.request('unload', {
      'path': target.path,
      'forget': true,
    }, priority: _Priority.setup);
    if (target.existsSync()) target.deleteSync();
    return _models();
  }

  // ---- 英単語の読み ----

  Future<List<String>> _kanalize(List<String> words) async {
    if (words.isEmpty) return const [];
    final dll = '$appDir${Platform.pathSeparator}kanalizer_jni.dll';
    if (!File(dll).existsSync()) return [for (final _ in words) ''];
    return _kanalizeInIsolate(dll, words);
  }
}

// Isolate.run には、インスタンスを抱え込まない（トップレベルの）関数から渡す
Future<bool> _playInIsolate(String path) =>
    Isolate.run(() => _playWavSync(path));

Future<String> _sha256InIsolate(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);

Future<List<String>> _kanalizeInIsolate(String dll, List<String> words) =>
    Isolate.run(() => _kanalizeSync(dll, words));

// ---- Windows の音（winmm.dll の PlaySoundW）----

typedef _PlaySoundDart = int Function(Pointer<Utf16>, Pointer<Void>, int);

const _sndSync = 0x0000;
const _sndNoDefault = 0x0002;
const _sndFilename = 0x00020000;

_PlaySoundDart _playSound() => DynamicLibrary.open(
  'winmm.dll',
).lookupFunction<
  Int32 Function(Pointer<Utf16>, Pointer<Void>, Uint32),
  _PlaySoundDart
>('PlaySoundW');

// 鳴り終わるまで戻らない（別の isolate で呼ぶ）。止められたら false
bool _playWavSync(String path) {
  final name = path.toNativeUtf16();
  try {
    final watch = Stopwatch()..start();
    final ok = _playSound()(
      name,
      nullptr,
      _sndSync | _sndNoDefault | _sndFilename,
    );
    // 止められたときも PlaySound は成功を返すので、鳴った長さで見分ける
    final expected = _wavMilliseconds(path);
    return ok != 0 && watch.elapsedMilliseconds + 200 >= expected;
  } finally {
    calloc.free(name);
  }
}

void _stopWav() {
  try {
    _playSound()(nullptr, nullptr, 0);
  } on Object {
    // Windows 以外では何もしない
  }
}

// 24kHz・16bit・モノラルの WAV（先頭 44 バイトはヘッダー）
int _wavMilliseconds(String path) {
  final bytes = File(path).lengthSync();
  return ((bytes - 44).clamp(0, 1 << 31)) ~/ 48;
}

// ---- kanalizer（kanalizer_jni.dll の C の入口）----

typedef _ConvertNative = Pointer<Utf8> Function(Pointer<Utf8>);

List<String> _kanalizeSync(String dll, List<String> words) {
  final lib = DynamicLibrary.open(dll);
  final convert = lib.lookupFunction<_ConvertNative, _ConvertNative>(
    'kanalizer_convert',
  );
  final free = lib
      .lookupFunction<
        Void Function(Pointer<Utf8>),
        void Function(Pointer<Utf8>)
      >('kanalizer_free');
  return [
    for (final word in words)
      () {
        final input = word.toNativeUtf8();
        try {
          final out = convert(input);
          if (out == nullptr) return '';
          try {
            return out.toDartString();
          } finally {
            free(out);
          }
        } finally {
          calloc.free(input);
        }
      }(),
  ];
}

// ---- 声を作る厨房（別の isolate）----

abstract final class _Priority {
  static const setup = 0;
  static const now = 10;
}

/// 画面側から見た厨房（注文を送り、できあがりを受け取る）。
class _Worker {
  _Worker._(this._send, this._replies);

  final SendPort _send;
  final ReceivePort _replies;
  final _waiting = <int, Completer<Object?>>{};
  var _nextId = 0;

  int lastSynthesisMs = 0;
  int lastWaitMs = 0;
  int lastAudioMs = 0;

  static Future<_Worker> spawn() async {
    final replies = ReceivePort();
    final first = Completer<SendPort>();
    late final _Worker worker;
    replies.listen((message) {
      if (message is SendPort) {
        first.complete(message);
        return;
      }
      worker._onReply(message as Map<Object?, Object?>);
    });
    await Isolate.spawn(_workerMain, replies.sendPort, debugName: 'voicevox');
    return worker = _Worker._(await first.future, replies);
  }

  Future<Object?> request(
    String method,
    Map<String, Object?> args, {
    required int priority,
  }) {
    final id = _nextId++;
    final completer = Completer<Object?>();
    _waiting[id] = completer;
    _send.send({
      'id': id,
      'method': method,
      'args': args,
      'priority': priority,
    });
    return completer.future;
  }

  void cancelPending() => _send.send({'cancel': true});

  void _onReply(Map<Object?, Object?> message) {
    final timing = message['timing'];
    if (timing is Map) {
      lastSynthesisMs = timing['synthesisMs'] as int? ?? lastSynthesisMs;
      lastAudioMs = timing['audioMs'] as int? ?? lastAudioMs;
    }
    final completer = _waiting.remove(message['id']);
    if (completer == null) return;
    final error = message['error'];
    if (error is Map) {
      completer.completeError(
        PlatformException(
          code: 'voicevox',
          message: error['step'] as String?,
          details: error['detail'] as String?,
        ),
      );
    } else if (message['cancelled'] == true) {
      completer.complete(null);
    } else {
      completer.complete(message['result']);
    }
  }

  // 使わないが、閉じるときのために持っておく
  void close() => _replies.close();
}

class _Job {
  _Job(this.ids, this.method, this.args, this.priority, this.order);

  final List<int> ids;
  final String method;
  final Map<Object?, Object?> args;
  int priority;
  final int order;
}

void _workerMain(SendPort replies) {
  final inbox = ReceivePort();
  replies.send(inbox.sendPort);
  final kitchen = _Kitchen(replies);
  inbox.listen((message) {
    kitchen.receive(message as Map<Object?, Object?>);
  });
}

class _StepError implements Exception {
  _StepError(this.step, this.detail);

  final String step;
  final String detail;
}

/// 厨房の中身（この isolate の中だけで使う）。
class _Kitchen {
  _Kitchen(this._replies);

  final SendPort _replies;
  final _queue = <_Job>[];
  var _order = 0;
  var _scheduled = false;

  _Core? _core;
  String _cacheDir = Directory.systemTemp.path;
  final _modelOfStyle = <int, String>{};
  // 読み込み中のモデル（使った順。先頭がいちばん古い）
  final _loaded = <String, Pointer<Uint8>>{};

  void receive(Map<Object?, Object?> message) {
    if (message['cancel'] == true) {
      // 並んでいるだけの先読みを取り消す
      final stale = _queue
          .where((j) => j.method == 'synthesize' && j.priority > _Priority.now)
          .toList();
      for (final job in stale) {
        _queue.remove(job);
        for (final id in job.ids) {
          _replies.send({'id': id, 'cancelled': true});
        }
      }
      return;
    }
    final id = message['id']! as int;
    final method = message['method']! as String;
    final args = message['args']! as Map<Object?, Object?>;
    final priority = message['priority']! as int;
    // 同じ文の注文が並んでいれば、まとめて早い方の順番にする
    if (method == 'synthesize' && args['fresh'] != true) {
      final key = _keyOf(args);
      for (final job in _queue) {
        if (job.method == 'synthesize' && _keyOf(job.args) == key) {
          job.ids.add(id);
          if (priority < job.priority) job.priority = priority;
          return;
        }
      }
    }
    _queue.add(_Job([id], method, args, priority, _order++));
    _schedule();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    // 次の注文を受け付けてから作る（優先度の高い注文が割り込めるように）
    Timer.run(_pump);
  }

  void _pump() {
    _scheduled = false;
    if (_queue.isEmpty) return;
    _queue.sort((a, b) {
      final p = a.priority.compareTo(b.priority);
      return p != 0 ? p : a.order.compareTo(b.order);
    });
    final job = _queue.removeAt(0);
    Map<String, Object?> reply;
    try {
      reply = {'result': _run(job)};
    } on _StepError catch (e) {
      reply = {
        'error': {'step': e.step, 'detail': e.detail},
      };
    } on Object catch (e) {
      reply = {
        'error': {'step': job.method, 'detail': e.toString()},
      };
    }
    if (job.method == 'synthesize') {
      reply['timing'] = {
        'synthesisMs': _lastSynthesisMs,
        'audioMs': _lastAudioMs,
      };
    }
    for (final id in job.ids) {
      _replies.send({'id': id, ...reply});
    }
    if (_queue.isNotEmpty) _schedule();
  }

  int _lastSynthesisMs = 0;
  int _lastAudioMs = 0;

  Object? _run(_Job job) {
    final args = job.args;
    switch (job.method) {
      case 'prepare':
        _prepare(args);
        return true;
      case 'synthesize':
        return _synthesize(args);
      case 'register':
        _register(args['path']! as String);
        return true;
      case 'unload':
        final path = args['path']! as String;
        _unload(path);
        if (args['forget'] == true) {
          _modelOfStyle.removeWhere((_, p) => p == path);
        }
        return true;
    }
    throw _StepError(job.method, '知らない注文です');
  }

  void _prepare(Map<Object?, Object?> args) {
    if (_core != null) return;
    _cacheDir = args['cache']! as String;
    Directory(_cacheDir).createSync(recursive: true);
    final core = _Core.open(
      core: args['core']! as String,
      ort: args['ort']! as String,
      dict: args['dict']! as String,
    );
    _core = core;
    for (final path in (args['models']! as List).cast<String>()) {
      try {
        _register(path);
      } on Object {
        // 壊れた追加モデルは飛ばす（同梱のものは CI で確かめてある）
      }
    }
  }

  void _register(String path) {
    final core = _core;
    if (core == null) return;
    for (final id in core.stylesOf(path)) {
      _modelOfStyle[id] = path;
    }
  }

  void _unload(String path) {
    final id = _loaded.remove(path);
    if (id == null) return;
    _core?.unload(id);
    calloc.free(id);
  }

  void _ensureModelFor(int styleId) {
    final path = _modelOfStyle[styleId];
    if (path == null) {
      throw _StepError('声の準備', '声の種類 $styleId が見つかりません');
    }
    final id = _loaded.remove(path);
    if (id != null) {
      _loaded[path] = id; // 最近使った方へ並べ直す
      return;
    }
    while (_loaded.length >= _maxLoadedModels) {
      _unload(_loaded.keys.first);
    }
    _loaded[path] = _core!.load(path);
  }

  static String _keyOf(Map<Object?, Object?> a) => [
    a['styleId'],
    a['speed'],
    a['pitch'],
    a['intonation'],
    a['volume'],
    a['text'],
  ].join('|');

  // 文・声・速さなどから決まるファイル名（同じ注文なら同じ名前）
  String _pathOf(String key) {
    final digest = sha256.convert(utf8.encode('$_diskVersion|$key'));
    return '$_cacheDir${Platform.pathSeparator}$digest.wav';
  }

  String _synthesize(Map<Object?, Object?> args) {
    final key = _keyOf(args);
    final fresh = args['fresh'] == true;
    // 前に作って保存してある声なら、そのまま使う（作り直さない）
    final path = _pathOf(key);
    final saved = File(path);
    if (!fresh && saved.existsSync() && saved.lengthSync() > 44) {
      try {
        // 使った印（上限を超えたとき、長く使っていないものから消すため）
        saved.setLastModifiedSync(DateTime.now());
      } on Object {
        // 印を付けられなくても使える
      }
      return path;
    }
    final core = _core;
    if (core == null) throw _StepError('声の準備', 'VOICEVOX の準備ができていません');
    final styleId = args['styleId']! as int;
    _ensureModelFor(styleId);
    final query =
        jsonDecode(core.audioQuery(args['text']! as String, styleId))
            as Map<String, Object?>
          ..['speedScale'] = args['speed']
          ..['pitchScale'] = args['pitch']
          ..['intonationScale'] = args['intonation']
          ..['volumeScale'] = args['volume']
          ..['prePhonemeLength'] = 0.05
          ..['postPhonemeLength'] = 0.05;
    final watch = Stopwatch()..start();
    final wav = core.synthesis(jsonEncode(query), styleId);
    _lastSynthesisMs = watch.elapsedMilliseconds;
    _lastAudioMs = (wav.length - 44).clamp(0, 1 << 31) ~/ 48;
    // 書きかけを読まないよう、別名で書いてから名前を変える
    final partial = File('$path.part')..writeAsBytesSync(wav);
    try {
      partial.renameSync(path);
      return path;
    } on Object {
      // 同じ名前の声を鳴らしている途中などで置き換えられないときは、別名のまま使う
      return partial.path;
    }
  }
}

// ---- voicevox_core.dll（C API）----

final class _LoadOrtOptions extends Struct {
  external Pointer<Utf8> filename;
}

final class _InitOptions extends Struct {
  @Int32()
  external int accelerationMode;

  @Uint16()
  external int cpuNumThreads;
}

final class _LoadModelOptions extends Struct {
  @Int32()
  external int onExisting;
}

final class _SynthesisOptions extends Struct {
  @Bool()
  external bool enableInterrogativeUpspeak;
}

typedef _Ptr = Pointer<Void>;

/// voicevox_core.dll の関数たち（厨房の isolate の中だけで使う）。
class _Core {
  factory _Core.open({
    required String core,
    required String ort,
    required String dict,
  }) {
    final DynamicLibrary lib;
    try {
      lib = DynamicLibrary.open(core);
    } on Object catch (e) {
      throw _StepError('VOICEVOX の読み込み', e.toString());
    }
    final c = _Core._(lib);
    using((arena) {
      final out = arena<_Ptr>();
      // ONNX Runtime（推論の部品）
      final options = arena<_LoadOrtOptions>()
        ..ref.filename = ort.toNativeUtf8(allocator: arena);
      final loadOrt = lib
          .lookupFunction<
            Int32 Function(_LoadOrtOptions, Pointer<_Ptr>),
            int Function(_LoadOrtOptions, Pointer<_Ptr>)
          >('voicevox_onnxruntime_load_once');
      c._check('ONNX Runtime の読み込み', loadOrt(options.ref, out));
      final onnxruntime = out.value;
      // 辞書
      final openJtalk = lib
          .lookupFunction<
            Int32 Function(Pointer<Utf8>, Pointer<_Ptr>),
            int Function(Pointer<Utf8>, Pointer<_Ptr>)
          >('voicevox_open_jtalk_rc_new');
      c._check(
        '辞書の読み込み（$dict）',
        openJtalk(dict.toNativeUtf8(allocator: arena), out),
      );
      final ojt = out.value;
      // 合成器（CPU で、スレッド数は自動）
      final initOptions = arena<_InitOptions>()
        ..ref.accelerationMode = 1
        ..ref.cpuNumThreads = 0;
      final newSynth = lib
          .lookupFunction<
            Int32 Function(_Ptr, _Ptr, _InitOptions, Pointer<_Ptr>),
            int Function(_Ptr, _Ptr, _InitOptions, Pointer<_Ptr>)
          >('voicevox_synthesizer_new');
      c
        .._check('合成器の準備', newSynth(onnxruntime, ojt, initOptions.ref, out))
        .._synth = out.value;
    });
    return c;
  }

  _Core._(this._lib);

  final DynamicLibrary _lib;
  late final _ToMessage _message = _lib
      .lookupFunction<Pointer<Utf8> Function(Int32), _ToMessage>(
        'voicevox_error_result_to_message',
      );
  late final _JsonFree _jsonFree = _lib
      .lookupFunction<Void Function(Pointer<Utf8>), _JsonFree>(
        'voicevox_json_free',
      );
  _Ptr _synth = nullptr;


  void _check(String step, int code) {
    if (code == 0) return;
    final message = _message(code);
    throw _StepError(
      step,
      message == nullptr ? 'エラー $code' : '${message.toDartString()}（$code）',
    );
  }

  _Ptr _openModel(String path, Arena arena) {
    final out = arena<_Ptr>();
    final open = _lib
        .lookupFunction<
          Int32 Function(Pointer<Utf8>, Pointer<_Ptr>),
          int Function(Pointer<Utf8>, Pointer<_Ptr>)
        >('voicevox_voice_model_file_open');
    _check('声のモデルを開く（$path）', open(path.toNativeUtf8(allocator: arena), out));
    return out.value;
  }

  late final void Function(_Ptr) _closeModel = _lib
      .lookupFunction<Void Function(_Ptr), void Function(_Ptr)>(
        'voicevox_voice_model_file_delete',
      );

  /// モデルに入っている声の種類の番号。
  List<int> stylesOf(String path) => using((arena) {
    final model = _openModel(path, arena);
    try {
      final metas = _lib
          .lookupFunction<
            Pointer<Utf8> Function(_Ptr),
            Pointer<Utf8> Function(_Ptr)
          >('voicevox_voice_model_file_create_metas_json')(model);
      try {
        final characters = jsonDecode(metas.toDartString()) as List;
        return [
          for (final c in characters.cast<Map<String, Object?>>())
            for (final s in (c['styles']! as List).cast<Map<String, Object?>>())
              s['id']! as int,
        ];
      } finally {
        _jsonFree(metas);
      }
    } finally {
      _closeModel(model);
    }
  });

  /// モデルを読み込み、外すときに使う ID（16 バイト。呼んだ側が free する）を返す。
  Pointer<Uint8> load(String path) => using((arena) {
    final model = _openModel(path, arena);
    try {
      final id = calloc<Uint8>(16);
      _lib.lookupFunction<
        Void Function(_Ptr, Pointer<Uint8>),
        void Function(_Ptr, Pointer<Uint8>)
      >('voicevox_voice_model_file_id')(model, id);
      // 読み込み済みなら何もしない（SKIP）
      final options = arena<_LoadModelOptions>()..ref.onExisting = 2;
      final loadModel = _lib
          .lookupFunction<
            Int32 Function(_Ptr, _Ptr, _LoadModelOptions),
            int Function(_Ptr, _Ptr, _LoadModelOptions)
          >('voicevox_synthesizer_load_voice_model');
      final code = loadModel(_synth, model, options.ref);
      if (code != 0) calloc.free(id);
      _check('声のモデルの読み込み（$path）', code);
      return id;
    } finally {
      _closeModel(model);
    }
  });

  /// 読み込んだモデルを外す。
  void unload(Pointer<Uint8> id) {
    _lib.lookupFunction<
      Int32 Function(_Ptr, Pointer<Uint8>),
      int Function(_Ptr, Pointer<Uint8>)
    >('voicevox_synthesizer_unload_voice_model')(_synth, id);
  }

  /// 文から読み・アクセントの情報（JSON）を作る。
  String audioQuery(String text, int styleId) => using((arena) {
    final out = arena<Pointer<Utf8>>();
    final create = _lib
        .lookupFunction<
          Int32 Function(_Ptr, Pointer<Utf8>, Uint32, Pointer<Pointer<Utf8>>),
          int Function(_Ptr, Pointer<Utf8>, int, Pointer<Pointer<Utf8>>)
        >('voicevox_synthesizer_create_audio_query');
    _check(
      '読みの解析',
      create(_synth, text.toNativeUtf8(allocator: arena), styleId, out),
    );
    try {
      return out.value.toDartString();
    } finally {
      _jsonFree(out.value);
    }
  });

  /// 読みの情報から声（WAV）を作る。
  Uint8List synthesis(String queryJson, int styleId) => using((arena) {
    final length = arena<UintPtr>();
    final out = arena<Pointer<Uint8>>();
    // 疑問文の語尾を上げる（既定と同じ）
    final options = arena<_SynthesisOptions>()
      ..ref.enableInterrogativeUpspeak = true;
    final synth = _lib
        .lookupFunction<
          Int32 Function(
            _Ptr,
            Pointer<Utf8>,
            Uint32,
            _SynthesisOptions,
            Pointer<UintPtr>,
            Pointer<Pointer<Uint8>>,
          ),
          int Function(
            _Ptr,
            Pointer<Utf8>,
            int,
            _SynthesisOptions,
            Pointer<UintPtr>,
            Pointer<Pointer<Uint8>>,
          )
        >('voicevox_synthesizer_synthesis');
    _check(
      '声の合成',
      synth(
        _synth,
        queryJson.toNativeUtf8(allocator: arena),
        styleId,
        options.ref,
        length,
        out,
      ),
    );
    try {
      return Uint8List.fromList(out.value.asTypedList(length.value));
    } finally {
      _lib.lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('voicevox_wav_free')(out.value);
    }
  });
}

typedef _ToMessage = Pointer<Utf8> Function(int);
typedef _JsonFree = void Function(Pointer<Utf8>);
