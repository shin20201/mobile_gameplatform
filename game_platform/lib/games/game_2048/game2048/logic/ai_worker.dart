import 'dart:async';
import 'dart:io' show gzip;
import 'dart:isolate';
import 'dart:typed_data';

import 'adaptive_search.dart';
import 'board_ai.dart';
import 'guei_network.dart';
import 'td_search.dart';

/// 작업자가 이미 종료되었을 때(또는 요청 도중 종료될 때) 나는 오류.
/// 화면이 닫히는 중의 정상적인 상황이라 호출한 쪽이 조용히 무시해도 된다.
class AiWorkerClosedException extends StateError {
  AiWorkerClosedException() : super('AiWorker is closed');
}

/// 한 번의 평가 결과.
class AiEvaluation {
  const AiEvaluation({required this.values, required this.depth});

  /// 방향별 가치 ([Direction.index] 순서, 움직일 수 없으면 null)
  final List<double?> values;

  /// 실제로 내다본 깊이
  final int depth;
}

/// 무거운 탐색을 별도 Isolate 에서 계속 처리하는 작업자.
///
/// 수마다 Isolate 를 새로 띄우면 평가 표(65536 줄)를 매번 다시 만들어야 해서 느리다.
/// 한 번 띄워 두고 보드를 보내면 값만 돌려받는 방식이라 화면이 끊기지 않는다.
class AiWorker {
  AiWorker._(this._isolate, this._commands, this._receive, this._subscription);

  final Isolate _isolate;
  final SendPort _commands;
  final ReceivePort _receive;
  final StreamSubscription<dynamic> _subscription;

  final _pending = <int, Completer<AiEvaluation>>{};
  int _nextId = 0;
  bool _closed = false;

  /// 작업자를 띄운다. [gueiModel] (TDQ3 파일, gzip 이어도 된다)을 주면 Guei 모드([gueiMode])도
  /// 쓸 수 있다. 모델은 Isolate 안에서 해석하므로 호출한 쪽은 기다리지 않는다.
  static Future<AiWorker> start({Uint8List? gueiModel}) async {
    final receive = ReceivePort();
    final isolate = await Isolate.spawn(_entry, [
      receive.sendPort,
      gueiModel == null ? null : TransferableTypedData.fromList([gueiModel]),
    ]);
    final ready = Completer<SendPort>();
    late final AiWorker worker;
    final subscription = receive.listen((message) {
      if (!ready.isCompleted) {
        ready.complete(message as SendPort);
        return;
      }
      final list = message as List<dynamic>;
      final completer = worker._pending.remove(list[0] as int);
      if (list[1] == null) {
        // 이 작업자는 요청한 모드를 처리할 수 없다 (예: 모델 없이 TD 모드)
        completer?.completeError(UnsupportedError(list[3] as String));
        return;
      }
      completer?.complete(
        AiEvaluation(
          values: (list[1] as List<dynamic>).cast<double?>(),
          depth: list[2] as int,
        ),
      );
    });
    final commands = await ready.future;
    worker = AiWorker._(isolate, commands, receive, subscription);
    return worker;
  }

  /// 적응형 탐색의 프리셋을 가리키는 모드 값 ([evaluate] 의 `mode`)
  static const adaptiveFast = 0;
  static const adaptiveStrong = -1;

  /// Guei 모드: Guei(OTD+TC) 8패턴 모델의 [ply] 수 앞 expectimax.
  /// [gueiModel] 을 넘겨서 띄운 작업자에서만 쓸 수 있다.
  static int gueiMode(int ply) => _gueiBase + ply;
  static const _gueiBase = 300;

  /// [board] 를 평가한다. [mode] 가 1 이상이면 그 깊이로 고정한 탐색,
  /// [adaptiveFast]/[adaptiveStrong] 이면 해당 프리셋의 적응형 탐색이다.
  Future<AiEvaluation> evaluate(int board, int mode) {
    if (_closed) return Future.error(AiWorkerClosedException());
    final id = _nextId++;
    final completer = Completer<AiEvaluation>();
    _pending[id] = completer;
    _commands.send([id, board, mode]);
    return completer.future;
  }

  /// Isolate 를 종료한다. 기다리던 요청은 오류로 끝난다.
  void dispose() {
    if (_closed) return;
    _closed = true;
    _isolate.kill(priority: Isolate.immediate);
    _subscription.cancel();
    _receive.close();
    for (final c in _pending.values) {
      c.completeError(AiWorkerClosedException());
    }
    _pending.clear();
  }

  /// Isolate 안에서 실행되는 진입점.
  static void _entry(List<dynamic> args) {
    final toMain = args[0] as SendPort;
    final port = ReceivePort();
    toMain.send(port.sendPort);
    final ai = BoardAi.instance; // 표는 이 Isolate 에서 한 번만 만든다.

    Uint8List? modelBytes(Object? sent) {
      if (sent == null) return null;
      var bytes = (sent as TransferableTypedData).materialize().asUint8List();
      if (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
        bytes = Uint8List.fromList(gzip.decode(bytes));
      }
      return bytes;
    }

    TdSearch? guei;
    String? gueiError;
    try {
      final bytes = modelBytes(args.length > 1 ? args[1] : null);
      if (bytes != null) guei = TdSearch(GueiNetwork.fromTdq3(bytes));
    } on Object catch (e) {
      gueiError = 'Guei 모델을 읽지 못했어요: $e';
    }
    final fast = AdaptiveSearch.fast(ai);
    final strong = AdaptiveSearch.strong(ai);
    port.listen((message) {
      final request = message as List<dynamic>;
      final id = request[0] as int;
      final board = request[1] as int;
      final mode = request[2] as int;
      if (mode > _gueiBase) {
        if (guei == null) {
          toMain.send([id, null, 0, gueiError ?? 'Guei 모델 없이 시작한 작업자예요.']);
        } else {
          final ply = mode - _gueiBase;
          toMain.send([id, guei.valuesOf(board, ply: ply), ply]);
        }
      } else if (mode >= 1) {
        toMain.send([id, ai.valuesOf(board, mode), mode]);
      } else {
        final search = mode == adaptiveStrong ? strong : fast;
        final values = search.valuesOf(board);
        toMain.send([id, values, search.lastDepthLimit]);
      }
    });
  }
}
