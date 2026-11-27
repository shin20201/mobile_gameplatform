import 'dart:collection';

import 'board_ai.dart';
import 'game_engine.dart' show Direction;

/// 적응형 깊이 expectimax.
///
/// 고정 깊이 탐색([BoardAi.valuesOf])은 판이 단순할 때도 복잡할 때도 같은 깊이만 본다.
/// 하지만 큰 타일이 여러 종류 쌓인 판은 한 번의 실수가 치명적이라 더 깊이 내다봐야 하고,
/// 초반의 단순한 판은 얕게 봐도 충분하다. 그래서 판에 있는 서로 다른 타일 종류 수로 깊이를 정한다.
///
/// 깊어질수록 계산량이 폭발하므로 두 가지로 줄인다.
/// 1. **확률 가지치기**: 그 상황이 일어날 확률이 [cprobThreshold] 보다 작은 가지는 더 파고들지 않는다.
/// 2. **전치표**: 같은 보드를 다시 만나면 앞서 계산한 값을 재사용한다
///    (더 얕은 깊이에서 계산한 값은 더 깊이 내다본 값이라 그대로 써도 된다).
///
/// 가지치기 강도와 깊이 상한이 속도와 강도를 가른다. 같은 시드 16판을 끝까지 둬서 잰 결과
/// (AOT, 한 판 평균 수 / 시간 / 최대 타일 분포):
///
/// | 설정 | 평균 수 | 판당 시간 | 결과 |
/// |---|---|---|---|
/// | 고정 3수 앞(기준선) | 2,931 | 1초 | 2048 44%, 4096 44%, 8192 13% |
/// | [AdaptiveSearch.fast] (2e-2, 상한 8) | 8,032 | 17초 | 8192 50%, 16384 31% |
/// | [AdaptiveSearch.strong] (5e-3, 상한 8) | 13,193 | 251초 | 16384 88%, 32768 6% |
/// | 1e-4, 상한 없음 | – | 수당 0.5초, 최악 19초 | 너무 느려서 완주 불가 |
class AdaptiveSearch {
  /// 기본값은 [strong] 프리셋과 같다.
  AdaptiveSearch(
    this.ai, {
    this.cprobThreshold = 0.005,
    this.cacheDepthLimit = 6,
    this.minDepth = 3,
    this.maxDepth = 8,
  });

  /// 빠른 프리셋: 판당 약 17초. 대부분 8192 이상을 만든다.
  AdaptiveSearch.fast(this.ai)
    : cprobThreshold = 0.02,
      cacheDepthLimit = 6,
      minDepth = 3,
      maxDepth = 8;

  /// 강한 프리셋: 판당 약 4분. 대부분 16384 이상을 만든다.
  AdaptiveSearch.strong(this.ai)
    : cprobThreshold = 0.005,
      cacheDepthLimit = 6,
      minDepth = 3,
      maxDepth = 8;

  final BoardAi ai;

  /// 이 확률 이하의 가지는 평가 함수로 대신한다.
  final double cprobThreshold;

  /// 이 깊이보다 얕은 노드만 전치표에 기록한다 (깊은 노드는 거의 재사용되지 않는다).
  final int cacheDepthLimit;

  /// 가장 단순한 판에서도 이 정도는 내다본다.
  final int minDepth;

  /// 아무리 복잡한 판이어도 이 깊이를 넘기지는 않는다 (계산 시간 상한).
  final int maxDepth;

  // 한 번의 탐색(= 한 수를 고르는 계산) 동안만 쓰는 상태
  int _limit = 0;
  int _depth = 0;
  final HashMap<int, double> _cachedValue = HashMap<int, double>();
  final HashMap<int, int> _cachedDepth = HashMap<int, int>();

  /// 마지막 탐색에서 실제로 사용한 깊이 한도
  int lastDepthLimit = 0;

  /// 마지막 탐색에서 평가한 노드 수 (성능 확인용)
  int lastNodes = 0;
  int _nodes = 0;

  /// 판에 있는 서로 다른 타일 종류 수 (빈 칸 제외)
  static int distinctTiles(int board) {
    var seen = 0; // 이미 본 타일 값의 비트 집합
    var count = 0;
    for (var i = 0; i < 16; i++) {
      final v = (board >>> (4 * i)) & 0xF;
      if (v != 0 && (seen & (1 << v)) == 0) {
        seen |= 1 << v;
        count++;
      }
    }
    return count;
  }

  /// 적응형 깊이: 서로 다른 타일 종류 − 2, 단 [minDepth] 이상 [maxDepth] 이하.
  int depthFor(int board) {
    final d = distinctTiles(board) - 2;
    if (d < minDepth) return minDepth;
    return d > maxDepth ? maxDepth : d;
  }

  /// 각 방향의 가치. 움직일 수 없는 방향은 null. 인덱스는 [Direction.index].
  /// [depthLimit] 을 주면 그 깊이로 고정하고, 없으면 [depthFor] 로 정한다.
  List<double?> valuesOf(int board, {int? depthLimit}) {
    _cachedValue.clear();
    _cachedDepth.clear();
    _nodes = 0;
    _limit = depthLimit ?? depthFor(board);
    lastDepthLimit = _limit;

    final result = <double?>[];
    for (final d in Direction.values) {
      final next = ai.move(board, d);
      if (next == board) {
        result.add(null);
      } else {
        _depth = 0;
        result.add(_chance(next, 1.0));
      }
    }
    lastNodes = _nodes;
    return result;
  }

  /// 새 타일이 나오는 노드: 빈 칸 하나하나에 2(90%) 또는 4(10%)가 나오는 경우의 평균.
  double _chance(int board, double cprob) {
    _nodes++;
    if (cprob < cprobThreshold || _depth >= _limit) return ai.evaluate(board);

    final cacheable = _depth < cacheDepthLimit;
    if (cacheable) {
      final cachedAt = _cachedDepth[board];
      if (cachedAt != null && cachedAt <= _depth) return _cachedValue[board]!;
    }

    var empties = 0;
    for (var i = 0; i < 16; i++) {
      if (((board >>> (4 * i)) & 0xF) == 0) empties++;
    }
    if (empties == 0) return ai.evaluate(board);

    final share = cprob / empties;
    var total = 0.0;
    for (var i = 0; i < 16; i++) {
      if (((board >>> (4 * i)) & 0xF) != 0) continue;
      total +=
          0.9 * _player(board | (1 << (4 * i)), share * 0.9) +
          0.1 * _player(board | (2 << (4 * i)), share * 0.1);
    }
    final value = total / empties;

    if (cacheable) {
      _cachedValue[board] = value;
      _cachedDepth[board] = _depth;
    }
    return value;
  }

  /// 내 차례: 가장 좋은 이동을 고른다. 움직일 곳이 없으면(패배) 0.
  double _player(int board, double cprob) {
    var best = 0.0;
    _depth++;
    for (final d in Direction.values) {
      final next = ai.move(board, d);
      if (next == board) continue;
      final v = _chance(next, cprob);
      if (v > best) best = v;
    }
    _depth--;
    return best;
  }
}
