/// 続けて通信するとき、前の通信から一定の間をあける（フォークで追加）。
///
/// 一括ダウンロードで、サイトへ切れ目なく取りに行かないために使う。
class RequestPacer {
  /// コンストラクタ。
  RequestPacer(this.interval);

  /// 通信を始めてから、次の通信を始めるまでの最短の間隔。
  final Duration interval;

  // 端末の時計を変えても狂わないよう、経過時間だけを測る
  final Stopwatch _sinceLast = Stopwatch();

  /// 前回から [interval] たつまで待つ。最初の1回は待たない。
  Future<void> wait() async {
    if (_sinceLast.isRunning) {
      final rest = interval - _sinceLast.elapsed;
      if (rest > Duration.zero) await Future<void>.delayed(rest);
    }
    _sinceLast
      ..reset()
      ..start();
  }
}
