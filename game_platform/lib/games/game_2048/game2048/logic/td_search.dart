import 'board_ai.dart';
import 'board_evaluator.dart';
import 'game_engine.dart' show Direction;

/// TD 평가 함수를 쓰는 expectimax 탐색.
///
/// 한 수의 가치 Q = (이번 이동으로 얻는 점수) + (이동 직후 보드의 가치).
/// 이동 직후 보드의 가치는 [ply] 가 1 이면 네트워크 값 그대로이고, 2 이상이면
/// "새 타일이 나올 모든 경우의 평균"에 그다음 수의 최선 Q 를 쓴다 (expectimax).
///
/// 값의 단위는 "앞으로 얻을 기대 점수"라서 휴리스틱 평가([BoardAi.evaluate])와 직접 비교할 수 없다.
class TdSearch {
  TdSearch(this.network, {BoardAi? ai}) : _ai = ai ?? BoardAi.instance;

  final BoardEvaluator network;
  final BoardAi _ai;

  /// 마지막 탐색에서 평가한 네트워크 호출 수 (성능 확인용)
  int lastEvaluations = 0;
  int _evaluations = 0;

  /// 각 방향의 가치 Q. 움직일 수 없는 방향은 null. 인덱스는 [Direction.index].
  List<double?> valuesOf(int board, {int ply = 1}) {
    _evaluations = 0;
    final result = <double?>[];
    for (final d in Direction.values) {
      final after = _ai.moveScored(board, d);
      if (after == board) {
        result.add(null);
        continue;
      }
      final reward = _ai.lastReward;
      result.add(reward + _afterstateValue(after, ply));
    }
    lastEvaluations = _evaluations;
    return result;
  }

  double _afterstateValue(int after, int ply) {
    if (ply <= 1) {
      _evaluations++;
      return network.evaluate(after);
    }
    var empties = 0;
    var total = 0.0;
    for (var i = 0; i < 16; i++) {
      if (((after >>> (4 * i)) & 0xF) != 0) continue;
      empties++;
      total +=
          0.9 * _bestQ(after | (1 << (4 * i)), ply - 1) +
          0.1 * _bestQ(after | (2 << (4 * i)), ply - 1);
    }
    if (empties == 0) {
      _evaluations++;
      return network.evaluate(after);
    }
    return total / empties;
  }

  /// 내 차례의 최선 Q. 움직일 곳이 없으면(판이 끝남) 0.
  double _bestQ(int board, int ply) {
    var best = 0.0;
    var any = false;
    for (final d in Direction.values) {
      final after = _ai.moveScored(board, d);
      if (after == board) continue;
      final reward = _ai.lastReward;
      final q = reward + _afterstateValue(after, ply);
      if (!any || q > best) {
        best = q;
        any = true;
      }
    }
    return any ? best : 0.0;
  }
}
