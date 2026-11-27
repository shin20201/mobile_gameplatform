import 'dart:math';

import '../logic/game_engine.dart' show Direction;
import 'game_state.dart';

/// 한 번의 이동 기록: 이동 직전의 보드, 선택한 방향, 그때까지의 점수.
///
/// 보드는 칸마다 "2의 지수"(빈 칸 0, 2 → 1, 4 → 2 ...)를 행 우선으로 16개 나열한 것이다.
/// 엔진은 상태만 있으면 다시 계산할 수 있으므로 이것만 저장하면 분석에 충분하다.
class MoveRecord {
  const MoveRecord({
    required this.board,
    required this.direction,
    required this.score,
  });

  final List<int> board;
  final Direction direction;
  final int score;

  /// [dir, score, 칸 16개] 로 압축해서 저장한다.
  List<int> toJson() => [direction.index, score, ...board];

  factory MoveRecord.fromJson(List<dynamic> json) {
    final list = json.cast<int>();
    return MoveRecord(
      direction: Direction.values[list[0]],
      score: list[1],
      board: list.sublist(2, 18),
    );
  }
}

/// 한 판의 전체 기록. 게임이 끝나면 분석 화면에서 이 기록을 되짚어 본다.
class GameRecord {
  const GameRecord({
    required this.moves,
    required this.finalBoard,
    required this.finalScore,
    required this.finished,
  });

  final List<MoveRecord> moves;

  /// 마지막 이동 후(새 타일 포함) 보드
  final List<int> finalBoard;
  final int finalScore;

  /// 게임오버로 끝난 판인지 (false 면 진행 중이거나 중간에 그만둔 판)
  final bool finished;

  bool get isEmpty => moves.isEmpty;

  Map<String, dynamic> toJson() => {
    'moves': moves.map((m) => m.toJson()).toList(),
    'final': finalBoard,
    'score': finalScore,
    'finished': finished,
  };

  factory GameRecord.fromJson(Map<String, dynamic> json) => GameRecord(
    moves: (json['moves'] as List)
        .map((m) => MoveRecord.fromJson(m as List<dynamic>))
        .toList(),
    finalBoard: (json['final'] as List).cast<int>(),
    finalScore: json['score'] as int,
    finished: json['finished'] as bool,
  );

  /// 게임 상태의 타일들을 2의 지수 16칸 배열로 바꾼다.
  static List<int> exponentsOf(GameState state, {int size = 4}) {
    final board = List<int>.filled(size * size, 0);
    for (final t in state.tiles) {
      board[t.row * size + t.col] = (log(t.value) / ln2).round();
    }
    return board;
  }
}
