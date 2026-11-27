import 'dart:isolate';
import 'dart:math';

import '../models/game_record.dart';
import 'ai_worker.dart';
import 'board_ai.dart';
import 'game_engine.dart' show Direction;

/// 수를 평가하는 엔진.
///
/// 앱의 분석은 **[guei] 하나뿐**이다: Guei(낙관적 TD+TC) 방식으로 학습한 8패턴 모델의 expectimax.
/// [heuristic] 은 화면에서는 쓰지 않는 기준선이다. 모델 파일 없이 빠르게 돌아서 등급 계산과
/// 요약 같은 로직을 테스트할 때 쓴다.
enum AnalysisEngine {
  guei('Guei'),
  heuristic('휴리스틱');

  const AnalysisEngine(this.label);
  final String label;
}

/// 한 수의 평가 등급. 체스닷컴의 "최고의 수 / 실수 / 블런더" 와 같은 개념이다.
enum MoveGrade {
  best('최선'),
  good('좋은 수'),
  okay('무난한 수'),
  inaccuracy('아쉬운 수'),
  mistake('실수'),
  blunder('블런더');

  const MoveGrade(this.label);
  final String label;

  /// 아쉬운 수 이상(= 되짚어 볼 가치가 있는 수)인지
  bool get isError => index >= MoveGrade.inaccuracy.index;
}

/// 한 수의 분석 결과.
class MoveAnalysis {
  const MoveAnalysis({
    required this.index,
    required this.record,
    required this.values,
    required this.best,
    required this.lossRatio,
    required this.grade,
    required this.accuracy,
    required this.isForced,
    this.engine = AnalysisEngine.guei,
  });

  /// 이 수를 평가한 엔진
  final AnalysisEngine engine;

  /// 판 안에서 몇 번째 수인지 (0부터)
  final int index;
  final MoveRecord record;

  /// 방향별 기댓값 ([Direction.index] 순서). 움직일 수 없는 방향은 null.
  final List<double?> values;

  /// 엔진이 추천하는 방향
  final Direction best;

  /// 최선 대비 손해 비율 (0 = 최선, 1 = 곧바로 패배)
  final double lossRatio;
  final MoveGrade grade;

  /// 이 수의 정확도 0~100
  final double accuracy;

  /// 움직일 수 있는 방향이 하나뿐이었던 수 (선택의 여지가 없음)
  final bool isForced;

  Direction get played => record.direction;
  bool get playedBest => played == best;
}

/// 한 판 전체의 요약.
class GameSummary {
  const GameSummary({
    required this.accuracy,
    required this.counts,
    required this.analysedMoves,
  });

  /// 전체 정확도 0~100 (선택의 여지가 없던 수는 제외)
  final double accuracy;
  final Map<MoveGrade, int> counts;
  final int analysedMoves;
}

/// 기록된 수들을 expectimax 로 다시 평가한다.
///
/// 각 수에서 "내가 둔 방향"의 기댓값을 "최선 방향"의 기댓값과 비교한다.
/// 결과가 아니라 기댓값으로 비교하므로, 좋은 수를 두고 운이 나빠 진 것은 실수로 치지 않는다.
abstract final class GameAnalyzer {
  /// 등급 경계(휴리스틱): 최선 대비 손해 비율. 자체 대국 데이터에서 임의로 둔 수의
  /// 손해율 분포(중앙값 1.2%, 상위 10% 는 10% 이상)를 보고 정했다.
  static const goodMax = 0.004;
  static const okayMax = 0.015;
  static const inaccuracyMax = 0.05;
  static const mistakeMax = 0.15;

  /// 정확도 곡선의 기울기: 손해율이 이 값만큼이면 정확도가 1/e(≈37%)로 떨어진다.
  /// 임의로 둔 수의 손해율 중앙값(1.2%)이 대략 60% 정확도가 되도록 맞췄다.
  static const _accuracyScale = 0.025;

  /// 등급 경계(Guei): 손해율 = (최선 Q − 내 수 Q) / (지금까지 점수 + 최선 Q),
  /// 즉 "예상 최종 점수 중 몇 %를 잃었나". 자체 대국 위치 1.2만 개에서 임의로 고른 수의
  /// 손해율 분포를 보고 정했다 (2수 앞 평가: 30%는 정확히 최선, p65 0.5%, p75 8.9%, p90 21.9%).
  /// 좋은 수와 무난한 수의 경계는 모델 오차 수준(0.1%)과 p65 근처(1%)에 뒀다.
  /// 측정은 `tools/td/guei_calibrate.dart` 로 다시 할 수 있다.
  static const gueiGoodMax = 0.001;
  static const gueiOkayMax = 0.01;
  static const gueiInaccuracyMax = 0.09;
  static const gueiMistakeMax = 0.2;

  /// 정확도 곡선의 기울기 (Guei): 임의로 둔 수의 평균 정확도가 약 72%가 된다.
  static const _gueiAccuracyScale = 0.06;

  static MoveGrade gradeOf(
    double lossRatio, {
    AnalysisEngine engine = AnalysisEngine.guei,
  }) {
    final guei = engine == AnalysisEngine.guei;
    if (lossRatio <= 0) return MoveGrade.best;
    if (lossRatio <= (guei ? gueiGoodMax : goodMax)) return MoveGrade.good;
    if (lossRatio <= (guei ? gueiOkayMax : okayMax)) return MoveGrade.okay;
    if (lossRatio <= (guei ? gueiInaccuracyMax : inaccuracyMax)) {
      return MoveGrade.inaccuracy;
    }
    if (lossRatio <= (guei ? gueiMistakeMax : mistakeMax)) {
      return MoveGrade.mistake;
    }
    return MoveGrade.blunder;
  }

  /// 방향별 가치([values])로 한 수를 분석한다. 엔진마다 값의 단위가 달라 손해율 계산이 다르다.
  static MoveAnalysis fromValues(
    int index,
    MoveRecord record,
    List<double?> values, {
    required AnalysisEngine engine,
  }) {
    var best = record.direction;
    var bestValue = double.negativeInfinity;
    var legal = 0;
    for (final d in Direction.values) {
      final v = values[d.index];
      if (v == null) continue;
      legal++;
      if (v > bestValue) {
        bestValue = v;
        best = d;
      }
    }

    final playedValue = values[record.direction.index];
    final guei = engine == AnalysisEngine.guei;
    // 휴리스틱: 최선 값 대비 비율. Guei: 값이 "앞으로 얻을 점수"이므로 예상 최종 점수 대비 비율.
    final denominator = guei ? record.score + bestValue : bestValue;
    final double loss;
    if (legal == 0 || bestValue <= 0 || denominator <= 0) {
      loss = 0;
    } else if (playedValue == null) {
      loss = 1;
    } else {
      loss = ((bestValue - playedValue) / denominator).clamp(0.0, 1.0);
    }

    return MoveAnalysis(
      index: index,
      record: record,
      values: values,
      // 같은 값이면(오차 포함) 내가 둔 수를 최선으로 본다.
      best: loss == 0 ? record.direction : best,
      lossRatio: loss,
      grade: gradeOf(loss, engine: engine),
      accuracy: 100 * exp(-loss / (guei ? _gueiAccuracyScale : _accuracyScale)),
      isForced: legal <= 1,
      engine: engine,
    );
  }

  /// [moves] 의 [start, end) 구간을 분석한다. depth 는 그 뒤로 더 내다볼 수.
  static List<MoveAnalysis> analyzeRange(
    List<MoveRecord> moves,
    int start,
    int end, {
    int depth = 2,
  }) {
    final ai = BoardAi.instance;
    final result = <MoveAnalysis>[];
    for (var i = start; i < min(end, moves.length); i++) {
      final record = moves[i];
      final values = ai.valuesOf(BoardAi.encode(record.board), depth);
      result.add(
        fromValues(i, record, values, engine: AnalysisEngine.heuristic),
      );
    }
    return result;
  }

  static List<MoveAnalysis> analyze(List<MoveRecord> moves, {int depth = 2}) =>
      analyzeRange(moves, 0, moves.length, depth: depth);

  /// Guei 모델로 분석한다. 모델을 가진 [worker] 에 수마다 평가를 맡기며 진행률(0~1)을 알린다.
  /// [ply] 는 내다보는 수 (2 = 빠름, 3 = 정밀).
  static Future<List<MoveAnalysis>> analyzeWithGuei(
    List<MoveRecord> moves,
    AiWorker worker, {
    int ply = 2,
    void Function(double progress)? onProgress,
  }) async {
    final out = <MoveAnalysis>[];
    for (var i = 0; i < moves.length; i++) {
      final evaluation = await worker.evaluate(
        BoardAi.encode(moves[i].board),
        AiWorker.gueiMode(ply),
      );
      out.add(
        fromValues(i, moves[i], evaluation.values, engine: AnalysisEngine.guei),
      );
      if (i % 20 == 19 || i == moves.length - 1) {
        onProgress?.call((i + 1) / moves.length);
      }
    }
    return out;
  }

  /// 백그라운드 Isolate 에서 나눠서 분석하며 진행률(0~1)을 알린다.
  /// 탐색이 깊을수록 한 수가 오래 걸려서 구간을 더 잘게 나눈다.
  static Future<List<MoveAnalysis>> analyzeInBackground(
    List<MoveRecord> moves, {
    int depth = 2,
    void Function(double progress)? onProgress,
  }) async {
    final chunk = depth >= 3 ? 8 : 80;
    final out = <MoveAnalysis>[];
    for (var start = 0; start < moves.length; start += chunk) {
      final end = min(start + chunk, moves.length);
      out.addAll(
        await Isolate.run(() => analyzeRange(moves, start, end, depth: depth)),
      );
      onProgress?.call(end / moves.length);
    }
    return out;
  }

  static GameSummary summarize(List<MoveAnalysis> analyses) {
    final counts = {for (final g in MoveGrade.values) g: 0};
    var sum = 0.0;
    var n = 0;
    for (final a in analyses) {
      counts[a.grade] = counts[a.grade]! + 1;
      if (a.isForced) continue; // 선택의 여지가 없던 수는 정확도에서 제외
      sum += a.accuracy;
      n++;
    }
    return GameSummary(
      accuracy: n == 0 ? 100 : sum / n,
      counts: counts,
      analysedMoves: analyses.length,
    );
  }

  // ------------------------------------------------------------------ 설명

  /// 내가 둔 수가 왜 아쉬웠는지 규칙 기반으로 설명한다. (최대 2개)
  static List<String> explain(MoveAnalysis a) {
    if (a.isForced) return const ['움직일 수 있는 방향이 하나뿐이었어요.'];
    if (a.grade == MoveGrade.best) return const ['엔진이 추천하는 최선의 수예요.'];
    if (a.grade == MoveGrade.good) {
      return const ['최선과 거의 차이가 없는 좋은 수예요.'];
    }

    final ai = BoardAi.instance;
    final before = BoardAi.encode(a.record.board);
    final playedBoard = ai.move(before, a.played);
    final bestBoard = ai.move(before, a.best);
    final reasons = <String>[];

    final playedStats = _Stats.of(playedBoard, ai);
    final bestStats = _Stats.of(bestBoard, ai);
    final beforeStats = _Stats.of(before, ai);

    if (a.grade == MoveGrade.blunder) {
      reasons.add('이 수 뒤로 판이 끝날 위험이 크게 높아졌어요.');
    }
    if (beforeStats.maxInCorner &&
        !playedStats.maxInCorner &&
        bestStats.maxInCorner) {
      reasons.add('가장 큰 타일(${1 << beforeStats.maxExp})이 모서리를 벗어났어요.');
    }
    if (bestStats.empties > playedStats.empties) {
      reasons.add(
        '추천 수는 빈 칸을 ${bestStats.empties - playedStats.empties}칸 더 확보해요 '
        '(${bestStats.empties}칸 vs ${playedStats.empties}칸).',
      );
    }
    if (bestStats.tiles < beforeStats.tiles &&
        playedStats.tiles >= beforeStats.tiles) {
      reasons.add('합칠 수 있는 타일을 합치지 못했어요.');
    }
    if (bestStats.legalMoves - playedStats.legalMoves >= 2) {
      reasons.add('이후에 움직일 수 있는 방향이 줄어들어요.');
    }
    if (reasons.isEmpty) {
      reasons.add('추천 수가 더 안정적인 배치를 만들어요.');
    }
    return reasons.take(2).toList();
  }
}

/// 설명에 쓰는 보드 특징.
class _Stats {
  const _Stats({
    required this.empties,
    required this.tiles,
    required this.legalMoves,
    required this.maxExp,
    required this.maxInCorner,
  });

  final int empties;
  final int tiles;
  final int legalMoves;
  final int maxExp;
  final bool maxInCorner;

  static _Stats of(int board, BoardAi ai) {
    final cells = BoardAi.decode(board);
    final maxExp = cells.reduce(max);
    var legal = 0;
    for (final d in Direction.values) {
      if (ai.move(board, d) != board) legal++;
    }
    const corners = [0, 3, 12, 15];
    return _Stats(
      empties: cells.where((c) => c == 0).length,
      tiles: cells.where((c) => c != 0).length,
      legalMoves: legal,
      maxExp: maxExp,
      maxInCorner: maxExp > 0 && corners.any((i) => cells[i] == maxExp),
    );
  }
}
