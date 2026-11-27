import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/ai_worker.dart';
import '../logic/board_ai.dart';
import '../logic/game_engine.dart';
import '../models/game_record.dart';
import '../models/game_state.dart';
import '../services/td_model_loader.dart';
import '../ui/tile_view.dart';

/// 데모 재생 속도: 한 수를 둔 뒤 다음 수까지 기다리는 시간.
enum DemoSpeed {
  slow('느리게', Duration(milliseconds: 600)),
  normal('보통', Duration(milliseconds: 250)),
  fast('빠르게', Duration(milliseconds: 80)),
  max('최고속', Duration(milliseconds: 8));

  const DemoSpeed(this.label, this.delay);
  final String label;
  final Duration delay;
}

/// expectimax AI 가 스스로 한 판을 끝까지 두는 데모.
///
/// 사용자의 저장된 판, 최고 점수, 점수 서버와 **전혀 연결되어 있지 않다**.
/// (저장소나 ScoreRepository 를 받지 않으므로 데모가 사용자 기록을 건드릴 수 없다.)
class DemoController extends ChangeNotifier {
  DemoController({
    GameEngine? engine,
    this.speed = DemoSpeed.normal,
    this.modelLoader = loadBundledModel,
  }) : _engine = engine ?? GameEngine() {
    state = _engine.newGame();
  }

  final GameEngine _engine;

  /// 데모 AI의 이름. 강도는 하나뿐이다.
  static const aiLabel = 'Guei 3수 앞';

  /// 데모 AI의 설명. 수치는 같은 모델·탐색으로 잰 값이다 (360판).
  static const aiDescription =
      'Guei(낙관적 TD+TC) 방식으로 학습한 8패턴 모델에 3수 앞 탐색을 더했어요. '
      '평균 약 44만 점, 94%가 16384 이상, 41%가 32768 이상 (360판 측정).';

  /// 모델 파일(TDQ3, gzip 가능)을 읽어 오는 함수.
  final Future<Uint8List> Function() modelLoader;

  /// 앱 번들에서 모델을 읽는다.
  static Future<Uint8List> loadBundledModel() => TdModelLoader.loadGuei();

  /// 마지막으로 발생한 오류 (예: 모델 파일을 읽지 못함). 있으면 자동 진행을 멈춘다.
  String? error;
  DemoSpeed speed;

  late GameState state;
  int moves = 0;
  bool running = false;

  /// 2048 타일을 처음 만든 순간 (안내를 한 번만 보여주기 위함)
  bool reached2048 = false;

  /// 마지막 수에서 AI 가 본 방향별 가치와 선택. 인덱스는 [Direction.index].
  List<double?>? lastValues;
  Direction? lastChoice;

  /// 마지막 수에서 실제로 내다본 깊이 (적응형일 때는 판에 따라 달라진다)
  int lastDepth = 0;

  /// 한 수를 고르는 데 걸린 시간(ms)의 이동 평균
  double thinkMs = 0;

  bool get isOver => state.isOver;

  Timer? _ghostTimer;
  bool _looping = false;

  /// 탐색을 맡는 작업자 Isolate. 처음 필요할 때 모델을 읽어 한 번만 띄운다.
  Future<AiWorker>? _workerFuture;

  /// 재시작할 때마다 올린다. 진행 중이던 계산이 새 판에 적용되지 않도록 구분한다.
  int _generation = 0;
  bool _disposed = false;

  /// 자동 진행을 시작/재개한다.
  void start() {
    if (isOver || running) return;
    error = null;
    running = true;
    notifyListeners();
    _loop();
  }

  void pause() {
    if (!running) return;
    running = false;
    notifyListeners();
  }

  void toggle() => running ? pause() : start();

  /// 멈춰 있을 때 한 수만 진행한다.
  Future<void> step() async {
    if (running || _looping || isOver) return;
    _looping = true;
    await _playOne();
    _looping = false;
  }

  void restart() {
    _generation++;
    _ghostTimer?.cancel();
    running = false;
    state = _engine.newGame();
    moves = 0;
    reached2048 = false;
    lastValues = null;
    lastChoice = null;
    lastDepth = 0;
    thinkMs = 0;
    notifyListeners();
  }

  void setSpeed(DemoSpeed value) {
    speed = value;
    notifyListeners();
  }

  Future<void> _loop() async {
    if (_looping) return;
    _looping = true;
    while (running && !_disposed && !isOver) {
      await _playOne();
      if (_disposed) break;
      await Future<void>.delayed(speed.delay);
    }
    _looping = false;
    if (!_disposed && isOver && running) {
      running = false;
      notifyListeners();
    }
  }

  /// AI 가 한 수를 고르고 둔다.
  Future<void> _playOne() async {
    final generation = _generation;
    final board = BoardAi.encode(GameRecord.exponentsOf(state));
    final watch = Stopwatch()..start();
    final AiEvaluation evaluation;
    try {
      // 3수 앞 탐색은 한 수에 수 ms 에서 수십 ms 가 걸릴 수 있어 작업자 Isolate 에 맡겨
      // 화면이 끊기지 않게 한다.
      final worker = await _worker();
      evaluation = await worker.evaluate(board, AiWorker.gueiMode(3));
    } on AiWorkerClosedException {
      return; // 계산 도중 화면이 닫혀 작업자가 종료된 경우
    } on Object catch (e) {
      // 모델 파일이 없거나 깨진 경우 등: 멈추고 이유를 보여준다.
      error = '$aiLabel 를 쓸 수 없어요: $e';
      running = false;
      if (!_disposed) notifyListeners();
      return;
    }
    watch.stop();
    if (_disposed || generation != _generation) return;
    final values = evaluation.values;

    Direction? choice;
    var best = double.negativeInfinity;
    for (final d in Direction.values) {
      final v = values[d.index];
      if (v != null && v > best) {
        best = v;
        choice = d;
      }
    }
    final ms = watch.elapsedMicroseconds / 1000;
    thinkMs = moves == 0 ? ms : thinkMs * 0.9 + ms * 0.1;
    lastValues = values;
    lastChoice = choice;
    lastDepth = evaluation.depth;

    final next = choice == null ? null : _engine.move(state, choice);
    if (next == null) {
      // 더 둘 곳이 없다.
      state = state.copyWith(isOver: true);
      notifyListeners();
      return;
    }
    state = next;
    moves++;
    if (!reached2048 && state.hasWon) reached2048 = true;
    // 판이 끝나면 곧바로 자동 진행을 멈춘다 (재생 버튼도 즉시 비활성화된다).
    if (state.isOver) running = false;

    // 병합되어 사라지는 타일의 슬라이드가 끝나면 고스트를 치운다.
    _ghostTimer?.cancel();
    _ghostTimer = Timer(BoardAnimation.total, () {
      if (_disposed) return;
      state = state.withoutGhosts();
      notifyListeners();
    });
    notifyListeners();
  }

  /// 모델을 읽어 작업자를 띄운다 (한 번만). 읽기에 실패하면 다음에 다시 시도할 수 있게 비운다.
  Future<AiWorker> _worker() async {
    final existing = _workerFuture;
    if (existing != null) return existing;
    final started = () async {
      final model = await modelLoader();
      return AiWorker.start(gueiModel: model);
    }();
    _workerFuture = started;
    try {
      return await started;
    } on Object {
      if (identical(_workerFuture, started)) _workerFuture = null;
      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    running = false;
    _ghostTimer?.cancel();
    _workerFuture?.then((w) => w.dispose(), onError: (_) {});
    super.dispose();
  }
}
