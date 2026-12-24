/// 声を先に作っておく（フォークで追加）。
///
/// これから聴くところの声を、電源につないでいる間などにまとめて作り、
/// 「作った声の保存」に入れておく。聴くときは、できている声を鳴らすだけなので、
/// 待ち時間も熱も電池の減りも小さくなる。
/// たとえるなら、夜のうちにお弁当を作っておく係。
///
/// - Android：作業の一覧だけを渡し、実際に作るのは Kotlin 側
///   （PresynthJob.kt）。画面を消しても、通知を出して続けられる。
/// - Windows：アプリを開いている間、Dart 側で1つずつ作る。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_native.dart';

/// 声づくりの状態。
enum PresynthState {
  /// 何もしていない。
  idle('', active: false),

  /// 作っている。
  working('作っています'),

  /// 電源につながるのを待っている。
  waitingCharge('充電を始めると、作り始めます'),

  /// 読み上げが終わるのを待っている。
  waitingPlayback('読み上げが止まるのを待っています'),

  /// 端末が熱いので休んでいる。
  cooling('端末が熱いので、冷めるまで休んでいます'),

  /// 全部できた。
  done('できました', active: false),

  /// 保存の上限に届いたので終わった。
  limit('保存の上限に届いたので、ここまでで終わりました', active: false),

  /// 端末の空きが少ないので終わった。
  space('端末の空き容量が少ないので、ここまでで終わりました', active: false),

  /// 続けて失敗したので終わった。
  error('声を作れなかったので止めました', active: false),

  /// 自分で止めた。
  stopped('止めました（できた分は残っています）', active: false);

  const PresynthState(this.label, {this.active = true});

  /// 画面に出す文。
  final String label;

  /// まだ続いているか。
  final bool active;
}

/// 声づくりの進み具合。
@immutable
class PresynthStatus {
  /// コンストラクタ。
  const PresynthStatus({
    this.state = PresynthState.idle,
    this.title = '',
    this.done = 0,
    this.total = 0,
  });

  /// 状態。
  final PresynthState state;

  /// 作品名。
  final String title;

  /// できた文の数。
  final int done;

  /// 全部の文の数。
  final int total;
}

/// これから作る声の一覧。
@immutable
class PresynthPlan {
  /// コンストラクタ。
  const PresynthPlan({
    required this.requests,
    required this.seconds,
    this.interrupted = false,
  });

  /// 作る声（同じものは1つにまとめてある）。
  final List<VoicevoxRequest> requests;

  /// 聴ける長さの見積もり（秒）。
  final double seconds;

  /// 続きの話を読み込めず、途中までになったか。
  final bool interrupted;

  /// [speeches] を、聴く長さが [seconds] 秒になるまで集める。
  static Future<PresynthPlan> collect(
    Stream<PlannedSpeech> speeches, {
    required double seconds,
  }) async {
    final requests = <String, VoicevoxRequest>{};
    var total = 0.0;
    var interrupted = false;
    // 入っている声の種類で選ぶ声が変わるので、読むときと同じく先に調べておく
    await VoicevoxModels.refresh();
    try {
      await for (final speech in speeches) {
        if (total >= seconds) break;
        total += speech.seconds;
        for (final request in await VoicevoxEngine.requestsOf(speech)) {
          requests.putIfAbsent(request.toMap().toString(), () => request);
        }
      }
    } on Object catch (e) {
      debugPrint('続きの本文を集められませんでした: $e');
      interrupted = true;
    }
    return PresynthPlan(
      requests: requests.values.toList(),
      seconds: total,
      interrupted: interrupted,
    );
  }
}

/// 声づくりの受付（アプリ全体で1つ。作るのは一度に1作品）。
abstract final class Presynth {
  /// 今の進み具合。
  static final ValueNotifier<PresynthStatus> status = ValueNotifier(
    const PresynthStatus(),
  );

  /// Android の常駐サービスに任せるか（テストで差し替える）。
  @visibleForTesting
  static bool useService = Platform.isAndroid;

  /// 上限のうち、先に作る声に使ってよい割合。
  ///
  /// 上限いっぱいまで作ると、作ったそばから古いもの（＝次に聴くところ）が
  /// 消されてしまうので、少し残す。
  static const usableShare = 0.85;

  /// [minutes] 分ぶんの声のおよその大きさ（MB）。24kHz・16bit・モノラル。
  static int megabytesOf(int minutes) =>
      (minutes * 60 * 48000 / (1 << 20)).round();

  static Timer? _poll;
  static int _run = 0;

  /// [plan] の声を作り始める（前のものがあれば止めて入れ替える）。
  static Future<void> start(
    PresynthPlan plan, {
    required String title,
    required bool onlyCharging,
    required int limitMb,
  }) async {
    await stop();
    status.value = PresynthStatus(
      state: PresynthState.working,
      title: title,
      total: plan.requests.length,
    );
    if (!useService) {
      unawaited(_runHere(plan.requests, title, limitMb));
      return;
    }
    try {
      await voicevoxNative.call('presynthStart', {
        'title': title,
        'onlyCharging': onlyCharging,
        'items': [for (final r in plan.requests) r.toMap()],
      });
    } on Object {
      status.value = const PresynthStatus();
      rethrow;
    }
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(refresh()),
    );
    await refresh();
  }

  /// 止める（できた分は残る）。
  static Future<void> stop() async {
    _run++;
    if (!status.value.state.active) return;
    if (useService) {
      await voicevoxNative.call('presynthStop');
      await refresh();
    } else {
      _report(PresynthState.stopped, status.value.done);
    }
  }

  /// 常駐サービスの進み具合を取り直す。
  static Future<void> refresh() async {
    if (!useService) return;
    final Map<String, Object?>? map;
    try {
      map = await voicevoxCallMap('presynthStatus');
    } on Object catch (e) {
      debugPrint('声づくりの状態を取得できませんでした: $e');
      return;
    }
    final state = PresynthState.values
        .where((s) => s.name == map?['state'])
        .firstOrNull;
    status.value = PresynthStatus(
      state: state ?? PresynthState.idle,
      title: map?['title'] as String? ?? '',
      done: (map?['done'] as num?)?.toInt() ?? 0,
      total: (map?['total'] as num?)?.toInt() ?? 0,
    );
    if (!status.value.state.active) {
      _poll?.cancel();
      _poll = null;
    }
  }

  static void _report(PresynthState state, int done) {
    status.value = PresynthStatus(
      state: state,
      title: status.value.title,
      done: done,
      total: status.value.total,
    );
  }

  // Windows：アプリを開いている間、ここで1つずつ作る
  static Future<void> _runHere(
    List<VoicevoxRequest> requests,
    String title,
    int limitMb,
  ) async {
    final run = _run;
    final limit = limitMb * (1 << 20) * usableShare;
    var bytes = 0;
    var failures = 0;
    for (var i = 0; i < requests.length; i++) {
      String? path;
      try {
        while (path == null) {
          // 今聴いているものを待たせない
          while (run == _run && ReadAloudController.isAnyPlaying) {
            _report(PresynthState.waitingPlayback, i);
            await Future<void>.delayed(const Duration(seconds: 5));
          }
          if (run != _run) return;
          _report(PresynthState.working, i);
          // 移動・停止で取り消されると null が返るので、作り直す
          path = await VoicevoxBridge.synthesize(requests[i]);
          if (path == null) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
        }
        failures = 0;
        final file = File(path);
        if (file.existsSync()) bytes += file.lengthSync();
      } on Object catch (e) {
        // 読めない文が1つあっても先へ進む。続けて失敗したら止める
        debugPrint('声を先に作れませんでした: $e');
        if (++failures >= 5) {
          if (run == _run) _report(PresynthState.error, i);
          return;
        }
      }
      if (run != _run) return;
      if (bytes >= limit) {
        _report(PresynthState.limit, i + 1);
        return;
      }
    }
    _report(PresynthState.done, requests.length);
  }
}
