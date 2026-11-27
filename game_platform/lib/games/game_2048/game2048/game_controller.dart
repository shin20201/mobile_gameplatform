import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'logic/game_engine.dart';
import 'models/game_record.dart';
import 'models/game_stats.dart';
import 'models/game_state.dart';
import 'models/tile.dart';
import 'services/dice_service.dart';
import 'services/game_storage.dart';
import 'services/score_repository.dart';
import 'ui/tile_view.dart';

/// 되돌리기를 위해 행동 직전에 찍어 두는 스냅샷.
class _UndoSnapshot {
  const _UndoSnapshot({
    required this.state,
    required this.historyLength,
    required this.showWin,
    required this.usedBreaker,
  });

  final GameState state;
  final int historyLength;
  final bool showWin;

  /// 타일 브레이커를 쓴 행동이었는지. 되돌리면 아이템 하나를 돌려준다.
  /// (아이템 개수 자체를 찍어 두면 그 사이 주사위로 얻은 아이템이 사라지므로 이렇게 센다.)
  final bool usedBreaker;
}

/// 화면과 엔진 사이를 잇는다: 입력 처리, 자동 저장, 점수 제출.
class GameController extends ChangeNotifier {
  GameController({
    required this.userId,
    required this.scoreRepository,
    this.storage = const GameStorage(),
    GameEngine? engine,
    DiceService? dice,
    DateTime Function()? now,
  }) : _engine = engine ?? GameEngine(),
       _dice = dice ?? DiceService(),
       _now = now ?? DateTime.now;

  final String userId;
  final ScoreRepository scoreRepository;
  final GameStorage storage;
  final GameEngine _engine;
  final DiceService _dice;
  final DateTime Function() _now;

  GameState state = const GameState(tiles: []);

  /// 일반판의 최고 점수
  int best = 0;

  /// 아이템 사용판의 최고 점수 (일반판과 따로 센다)
  int itemBest = 0;

  /// 지금 판의 종류에 맞는 최고 점수: 일반판이면 [best], 아이템 사용판이면 [itemBest]
  int get displayBest => itemUsed ? itemBest : best;
  bool isLoaded = false;

  /// 보유한 타일 브레이커 개수 (판이 바뀌어도 유지)
  int tileBreakers = 0;

  /// 타일 브레이커를 쓰려고 부술 타일을 고르는 중인지
  bool breakerMode = false;

  String? _lastRollDate;

  /// 오늘 아직 주사위를 굴리지 않았는지
  bool get canRollToday => _lastRollDate != DiceService.dateKey(_now());

  /// 이번 판의 이동 기록. 게임이 끝난 뒤 분석에 쓴다.
  List<MoveRecord> history = [];

  /// 2048 달성 안내를 보여줘야 하는지
  bool showWin = false;

  /// 이번 판에서 아이템(되돌리기, 타일 브레이커)을 한 번이라도 썼는지.
  ///
  /// 쓰면 그 판은 묻지 않고 자동으로 "아이템 사용판"이 된다(되돌릴 수 없다).
  /// 통계, 최고 점수, 서버 기록이 모두 일반판과 따로 집계된다.
  /// 새 게임을 시작하면 다시 일반판으로 시작한다.
  bool itemUsed = false;

  /// 행동들의 스냅샷 (횟수 제한 없음). 앱을 닫으면 사라진다.
  final List<_UndoSnapshot> _undoStack = [];

  /// 지금 되돌릴 수 있는지
  bool get canUndo => isLoaded && _undoStack.isNotEmpty;

  /// 되돌릴 수 있는 행동 수
  int get undoDepth => _undoStack.length;

  /// 끝난(또는 그만둔) 판들의 결과. 지금 하는 판은 들어 있지 않다.
  List<GameResult> results = [];

  /// 저장하는 결과 수의 상한 (오래된 것부터 버린다)
  static const maxStoredResults = 1000;

  /// 이번 판이 통계에 셀 만한 판인지 (움직였거나 점수가 있는 판)
  bool get _currentCounts => history.isNotEmpty || state.score > 0;

  GameResult get _currentResult => GameResult(
    score: state.score,
    maxTile: state.maxTile,
    itemUsed: itemUsed,
  );

  /// 일반판([itemUsed] 가 false) 또는 아이템 사용판의 통계. 지금 하는 판도 포함한다.
  GameStats statsFor({required bool itemUsed}) => GameStats.of([
    ...results.where((r) => r.itemUsed == itemUsed),
    if (_currentCounts && this.itemUsed == itemUsed) _currentResult,
  ]);

  /// 갈래별로 이미 서버에 올린 점수 (일반, 아이템 사용)
  int _submittedNormal = 0;
  int _submittedItem = 0;
  Timer? _ghostTimer;
  bool _disposed = false;

  /// 저장된 판과 최고점을 불러온다. 저장된 판이 없으면 새 게임을 시작한다.
  Future<void> init() async {
    final saved = await storage.loadState(userId);
    final localBest = await storage.loadBest(userId);
    final localItemBest = await storage.loadItemBest(userId);
    final breakers = await storage.loadBreakers(userId);
    final lastRoll = await storage.loadLastRoll(userId);
    final savedHistory = await storage.loadHistory(userId);
    final savedItemUsed = await storage.loadItemUsed(userId);
    final savedResults = await storage.loadResults(userId);
    var remoteBest = 0;
    var remoteItemBest = 0;
    try {
      remoteBest = await scoreRepository.fetchBestScore(userId);
      remoteItemBest = await scoreRepository.fetchBestScore(
        userId,
        itemUsed: true,
      );
    } catch (_) {
      // 오프라인이어도 게임은 할 수 있어야 한다.
    }
    if (_disposed) return;
    tileBreakers = breakers;
    _lastRollDate = lastRoll;
    history = saved == null ? [] : savedHistory;
    state = saved?.withoutGhosts() ?? _engine.newGame();
    results = savedResults;
    // 저장된 판이 없으면 일반판으로 새로 시작한다.
    itemUsed = saved != null && savedItemUsed;
    // 판의 종류에 맞는 쪽 최고 점수에만 지금 점수를 반영한다.
    best = max(max(localBest, remoteBest), itemUsed ? 0 : state.score);
    itemBest = max(
      max(localItemBest, remoteItemBest),
      itemUsed ? state.score : 0,
    );
    isLoaded = true;
    notifyListeners();
  }

  void move(Direction direction) {
    if (!isLoaded || state.isOver) return;
    final next = _engine.move(state, direction);
    if (next == null) return;
    _recordUndo(usedBreaker: false);

    // 이동 직전의 보드를 기록해 둔다 (게임이 끝난 뒤 수마다 평가하기 위해).
    history.add(
      MoveRecord(
        board: GameRecord.exponentsOf(state),
        direction: direction,
        score: state.score,
      ),
    );

    if (!state.hasWon && next.hasWon) showWin = true;
    state = next;
    if (itemUsed) {
      if (state.score > itemBest) {
        itemBest = state.score;
        storage.saveItemBest(userId, itemBest);
      }
    } else if (state.score > best) {
      best = state.score;
      storage.saveBest(userId, best);
    }
    storage.saveState(userId, state);
    storage.saveHistory(userId, history);

    // 병합된 타일의 슬라이드 애니메이션이 끝나면 고스트를 치운다.
    _ghostTimer?.cancel();
    _ghostTimer = Timer(BoardAnimation.total, () {
      state = state.withoutGhosts();
      notifyListeners();
    });

    if (state.isOver) {
      submitScore();
      _archiveRecord(finished: true);
    }
    notifyListeners();
  }

  /// 지금까지의 판을 분석용 기록으로 만든다. 이동이 없으면 null.
  GameRecord? get currentRecord => history.isEmpty
      ? null
      : GameRecord(
          moves: List.of(history),
          finalBoard: GameRecord.exponentsOf(state),
          finalScore: state.score,
          finished: state.isOver,
        );

  /// 분석 화면에서 볼 기록: 이번 판에 이동이 있으면 이번 판, 없으면 직전 판.
  Future<GameRecord?> recordForReview() async =>
      currentRecord ?? await storage.loadLastRecord(userId);

  void _archiveRecord({required bool finished}) {
    final record = currentRecord;
    if (record == null) return;
    storage.saveLastRecord(
      userId,
      GameRecord(
        moves: record.moves,
        finalBoard: record.finalBoard,
        finalScore: record.finalScore,
        finished: finished,
      ),
    );
  }

  /// 하루 한 번 주사위를 굴린다. 오늘 이미 굴렸으면 null.
  ///
  /// 굴린 즉시 오늘 기록을 남기므로 창을 닫았다 열어도 다시 굴릴 수 없다.
  /// 타일 브레이커 면(20)이 나오면 아이템이 1개 늘어난다.
  Future<int?> rollDice() async {
    if (!canRollToday) return null;
    _lastRollDate = DiceService.dateKey(_now());
    final face = _dice.roll();
    if (DiceService.isBreaker(face)) tileBreakers++;
    notifyListeners();
    await storage.saveLastRoll(userId, _lastRollDate!);
    await storage.saveBreakers(userId, tileBreakers);
    return face;
  }

  /// 디버그 전용: 오늘 주사위를 굴린 기록을 지워서 다시 굴릴 수 있게 한다.
  /// 화면에서는 디버그 빌드일 때만 이 기능의 버튼이 보인다.
  Future<void> debugResetDailyRoll() async {
    _lastRollDate = null;
    notifyListeners();
    await storage.clearLastRoll(userId);
  }

  /// 타일 브레이커 선택 모드를 켜고 끈다. 아이템이 없으면 켜지지 않는다.
  void toggleBreakerMode() {
    if (breakerMode) {
      breakerMode = false;
    } else if (tileBreakers > 0) {
      breakerMode = true;
    }
    notifyListeners();
  }

  /// 선택한 타일을 부수고 아이템을 하나 소모한다.
  void breakTile(Tile tile) {
    if (!breakerMode || tileBreakers <= 0) return;
    final next = _engine.breakTile(state, tile.id);
    if (next == null) return;
    _recordUndo(usedBreaker: true);
    state = next;
    tileBreakers--;
    breakerMode = false;
    _markItemUsed();
    storage.saveBreakers(userId, tileBreakers);
    storage.saveState(userId, state);

    _ghostTimer?.cancel();
    _ghostTimer = Timer(BoardAnimation.total, () {
      state = state.withoutGhosts();
      notifyListeners();
    });
    notifyListeners();
  }

  void _recordUndo({required bool usedBreaker}) {
    _undoStack.add(
      _UndoSnapshot(
        state: state.withoutGhosts(),
        historyLength: history.length,
        showWin: showWin,
        usedBreaker: usedBreaker,
      ),
    );
  }

  /// 이 판을 아이템 사용판으로 표시한다 (한 번 표시하면 판이 끝날 때까지 유지).
  void _markItemUsed() {
    if (itemUsed) return;
    itemUsed = true;
    storage.saveItemUsed(userId, true);
  }

  /// 마지막 행동(이동 또는 타일 브레이커)을 되돌린다. 횟수 제한은 없다.
  ///
  /// 쓰는 순간 이 판은 "아이템 사용판"이 된다. 판이 끝난 뒤에도 되돌릴 수 있다.
  void undo() {
    if (!canUndo) return;
    final snapshot = _undoStack.removeLast();
    state = snapshot.state;
    if (history.length > snapshot.historyLength) {
      history.removeRange(snapshot.historyLength, history.length);
    }
    showWin = snapshot.showWin;
    if (snapshot.usedBreaker) tileBreakers++;
    breakerMode = false;
    _markItemUsed();
    _ghostTimer?.cancel();
    storage.saveState(userId, state);
    storage.saveHistory(userId, history);
    storage.saveBreakers(userId, tileBreakers);
    notifyListeners();
  }

  void dismissWin() {
    showWin = false;
    notifyListeners();
  }

  Future<void> restart() async {
    await submitScore();
    _archiveRecord(finished: state.isOver); // 중간에 그만둔 판도 분석할 수 있게 남긴다.
    if (_currentCounts) {
      results = [...results, _currentResult];
      if (results.length > maxStoredResults) {
        results = results.sublist(results.length - maxStoredResults);
      }
      storage.saveResults(userId, results);
    }
    history = [];
    storage.saveHistory(userId, history);
    _ghostTimer?.cancel();
    _submittedNormal = 0;
    _submittedItem = 0;
    showWin = false;
    breakerMode = false;
    itemUsed = false;
    _undoStack.clear();
    storage.saveItemUsed(userId, false);
    state = _engine.newGame();
    storage.saveState(userId, state);
    notifyListeners();
  }

  /// 현재 점수를 서버에 올린다. 같은 갈래에서 이미 올린 점수 이하이면 건너뛴다.
  ///
  /// 게임오버가 되었을 때와 새 게임을 시작할 때(그만둔 판)만 불린다. 화면을 나갈 때는 안 올린다.
  ///
  /// 일반판과 아이템 사용판은 서버에 따로 올라간다 (사용 전에 올린 일반 점수는 그대로 남는다).
  Future<void> submitScore() async {
    final score = state.score;
    final item = itemUsed;
    final submitted = item ? _submittedItem : _submittedNormal;
    if (score == 0 || score <= submitted) return;
    void remember(int value) {
      if (item) {
        _submittedItem = value;
      } else {
        _submittedNormal = value;
      }
    }

    remember(score);
    try {
      await scoreRepository.submitScore(
        userId: userId,
        score: score,
        itemUsed: item,
      );
    } catch (_) {
      remember(submitted);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ghostTimer?.cancel();
    // 화면을 나갈 때는 제출하지 않는다. 판은 저장되어 이어서 할 수 있고,
    // 서버 기록은 게임오버(move)와 새 게임(restart)에서만 올린다.
    super.dispose();
  }
}
