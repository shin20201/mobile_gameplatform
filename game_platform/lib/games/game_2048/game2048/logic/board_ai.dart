import 'dart:math';
import 'dart:typed_data';

import 'game_engine.dart' show Direction;

/// 2048 용 expectimax 탐색기.
///
/// 보드를 64비트 정수 하나(칸당 4비트, 2의 지수)로 표현하고, 한 줄(16비트) 단위의
/// 이동/평가 결과를 미리 표로 만들어 두어 빠르게 계산한다 (65536 가지 줄 × 표 조회).
///
/// 이동 뒤에는 새 타일이 랜덤으로 나오므로 "가능한 모든 새 타일의 기댓값"으로 수를 평가한다.
/// 이 평가는 휴리스틱이라 절대적인 정답이 아니라 "엔진의 의견"이다.
class BoardAi {
  BoardAi._() {
    _buildTables();
  }

  static final BoardAi instance = BoardAi._();

  static const _lost = 200000.0;
  static const _monoPower = 4.0;
  static const _monoWeight = 47.0;
  static const _sumPower = 3.5;
  static const _sumWeight = 11.0;
  static const _mergesWeight = 700.0;
  static const _emptyWeight = 270.0;

  final Uint16List _left = Uint16List(65536);
  final Uint16List _right = Uint16List(65536);
  final Float64List _heuristic = Float64List(65536);

  /// 한 줄을 밀 때 합쳐서 얻는 점수 (왼쪽/오른쪽 공통)
  final Int32List _rowScore = Int32List(65536);

  /// [moveScored] 가 마지막으로 계산한 이동의 보상(합쳐서 얻은 점수)
  int lastReward = 0;

  // ------------------------------------------------------------------ 표 만들기

  void _buildTables() {
    for (var row = 0; row < 65536; row++) {
      final line = [
        row & 0xF,
        (row >> 4) & 0xF,
        (row >> 8) & 0xF,
        (row >> 12) & 0xF,
      ];
      _left[row] = _pack(_slide(line));
      _right[row] = _pack(_slide(line.reversed.toList()).reversed.toList());
      _heuristic[row] = _lineHeuristic(line);
      _rowScore[row] = _mergeScore(line);
    }
  }

  /// 한 줄을 한쪽으로 밀 때 합쳐서 얻는 점수. 합쳐진 타일 값(2의 거듭제곱)의 합이다.
  static int _mergeScore(List<int> line) {
    final values = line.where((v) => v != 0).toList();
    var score = 0;
    for (var i = 0; i < values.length; i++) {
      if (i + 1 < values.length && values[i] == values[i + 1]) {
        score += 1 << min(values[i] + 1, 15);
        i++;
      }
    }
    return score;
  }

  static int _pack(List<int> line) =>
      line[0] | (line[1] << 4) | (line[2] << 8) | (line[3] << 12);

  /// 한 줄을 인덱스 0 쪽으로 밀고 같은 값을 한 번씩만 합친다.
  static List<int> _slide(List<int> line) {
    final values = line.where((v) => v != 0).toList();
    final out = <int>[];
    for (var i = 0; i < values.length; i++) {
      if (i + 1 < values.length && values[i] == values[i + 1]) {
        out.add(min(values[i] + 1, 15));
        i++;
      } else {
        out.add(values[i]);
      }
    }
    while (out.length < 4) {
      out.add(0);
    }
    return out;
  }

  /// 한 줄의 좋고 나쁨. 빈 칸이 많고, 합칠 수 있는 쌍이 많고,
  /// 한쪽으로 단조롭게 정렬되어 있고(큰 타일이 한쪽에 몰림), 값의 합이 작을수록 높다.
  static double _lineHeuristic(List<int> line) {
    var sum = 0.0;
    var empty = 0;
    var merges = 0;
    var prev = 0;
    var counter = 0;
    for (var i = 0; i < 4; i++) {
      final rank = line[i];
      sum += pow(rank, _sumPower);
      if (rank == 0) {
        empty++;
      } else {
        if (prev == rank) {
          counter++;
        } else if (counter > 0) {
          merges += 1 + counter;
          counter = 0;
        }
        prev = rank;
      }
    }
    if (counter > 0) merges += 1 + counter;

    var monoLeft = 0.0;
    var monoRight = 0.0;
    for (var i = 1; i < 4; i++) {
      if (line[i - 1] > line[i]) {
        monoLeft += pow(line[i - 1], _monoPower) - pow(line[i], _monoPower);
      } else {
        monoRight += pow(line[i], _monoPower) - pow(line[i - 1], _monoPower);
      }
    }
    return _lost +
        _emptyWeight * empty +
        _mergesWeight * merges -
        _monoWeight * min(monoLeft, monoRight) -
        _sumWeight * sum;
  }

  // ------------------------------------------------------------------ 보드 표현

  /// 16칸(행 우선, 2의 지수) → 64비트 정수
  static int encode(List<int> cells) {
    var board = 0;
    for (var i = 0; i < 16; i++) {
      board |= cells[i] << (4 * i);
    }
    return board;
  }

  static List<int> decode(int board) => [
    for (var i = 0; i < 16; i++) (board >>> (4 * i)) & 0xF,
  ];

  int _row(int b, int r) => (b >>> (16 * r)) & 0xFFFF;

  int _column(int b, int c) =>
      ((b >>> (4 * c)) & 0xF) |
      (((b >>> (16 + 4 * c)) & 0xF) << 4) |
      (((b >>> (32 + 4 * c)) & 0xF) << 8) |
      (((b >>> (48 + 4 * c)) & 0xF) << 12);

  /// [direction] 으로 이동한 보드. 새 타일은 아직 추가하지 않는다.
  int move(int board, Direction direction) {
    var result = 0;
    switch (direction) {
      case Direction.left:
        for (var r = 0; r < 4; r++) {
          result |= _left[_row(board, r)] << (16 * r);
        }
      case Direction.right:
        for (var r = 0; r < 4; r++) {
          result |= _right[_row(board, r)] << (16 * r);
        }
      case Direction.up:
        for (var c = 0; c < 4; c++) {
          final column = _left[_column(board, c)];
          for (var r = 0; r < 4; r++) {
            result |= ((column >> (4 * r)) & 0xF) << (16 * r + 4 * c);
          }
        }
      case Direction.down:
        for (var c = 0; c < 4; c++) {
          final column = _right[_column(board, c)];
          for (var r = 0; r < 4; r++) {
            result |= ((column >> (4 * r)) & 0xF) << (16 * r + 4 * c);
          }
        }
    }
    return result;
  }

  /// [move] 와 같지만 이동으로 얻는 점수를 [lastReward] 에 남긴다.
  /// TD 평가 함수는 "이번 이동의 보상 + 이동 직후 보드의 가치"로 수를 평가한다.
  int moveScored(int board, Direction direction) {
    var result = 0;
    var reward = 0;
    switch (direction) {
      case Direction.left:
        for (var r = 0; r < 4; r++) {
          final row = _row(board, r);
          result |= _left[row] << (16 * r);
          reward += _rowScore[row];
        }
      case Direction.right:
        for (var r = 0; r < 4; r++) {
          final row = _row(board, r);
          result |= _right[row] << (16 * r);
          reward += _rowScore[row];
        }
      case Direction.up:
        for (var c = 0; c < 4; c++) {
          final column = _column(board, c);
          final moved = _left[column];
          reward += _rowScore[column];
          for (var r = 0; r < 4; r++) {
            result |= ((moved >> (4 * r)) & 0xF) << (16 * r + 4 * c);
          }
        }
      case Direction.down:
        for (var c = 0; c < 4; c++) {
          final column = _column(board, c);
          final moved = _right[column];
          reward += _rowScore[column];
          for (var r = 0; r < 4; r++) {
            result |= ((moved >> (4 * r)) & 0xF) << (16 * r + 4 * c);
          }
        }
    }
    lastReward = reward;
    return result;
  }

  /// 보드의 휴리스틱 점수 (가로 4줄 + 세로 4줄)
  double evaluate(int board) {
    var score = 0.0;
    for (var i = 0; i < 4; i++) {
      score += _heuristic[_row(board, i)] + _heuristic[_column(board, i)];
    }
    return score;
  }

  // ------------------------------------------------------------------ 탐색

  /// [board] 에서 [direction] 으로 움직였을 때의 기댓값.
  ///
  /// [depth] 는 그 뒤로 더 내다볼 "내 차례"의 수다. 0 이면 이동 직후 보드만 평가한다.
  /// 움직일 수 없는 방향이면 음의 무한대.
  double valueOfMove(int board, Direction direction, int depth) {
    final next = move(board, direction);
    if (next == board) return double.negativeInfinity;
    return _chance(next, depth);
  }

  /// 새 타일이 나올 수 있는 모든 경우의 가중 평균 (2 가 90%, 4 가 10%)
  double _chance(int board, int depth) {
    if (depth <= 0) return evaluate(board);
    var empties = 0;
    var total = 0.0;
    for (var i = 0; i < 16; i++) {
      if (((board >>> (4 * i)) & 0xF) != 0) continue;
      empties++;
      total +=
          0.9 * _player(board | (1 << (4 * i)), depth - 1) +
          0.1 * _player(board | (2 << (4 * i)), depth - 1);
    }
    return empties == 0 ? evaluate(board) : total / empties;
  }

  /// 내 차례: 가장 좋은 이동을 고른다. 움직일 곳이 없으면(패배) 0.
  double _player(int board, int depth) {
    var best = 0.0;
    for (final d in Direction.values) {
      final next = move(board, d);
      if (next == board) continue;
      final v = _chance(next, depth);
      if (v > best) best = v;
    }
    return best;
  }

  /// 각 방향의 가치. 움직일 수 없는 방향은 null. 인덱스는 [Direction.index].
  List<double?> valuesOf(int board, int depth) => [
    for (final d in Direction.values)
      () {
        final v = valueOfMove(board, d, depth);
        return v == double.negativeInfinity ? null : v;
      }(),
  ];
}
