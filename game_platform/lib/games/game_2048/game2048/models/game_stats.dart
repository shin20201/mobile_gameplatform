import 'dart:math';

/// 끝난(또는 그만둔) 한 판의 결과. 통계를 내는 데 쓴다.
class GameResult {
  const GameResult({
    required this.score,
    required this.maxTile,
    required this.itemUsed,
  });

  final int score;
  final int maxTile;

  /// 되돌리기나 타일 브레이커를 쓴 판인지
  final bool itemUsed;

  List<int> toJson() => [score, maxTile, itemUsed ? 1 : 0];

  factory GameResult.fromJson(List<dynamic> json) => GameResult(
    score: json[0] as int,
    maxTile: json[1] as int,
    itemUsed: json[2] == 1,
  );
}

/// 판 모음의 통계. 일반판과 아이템 사용판을 따로 낸다.
class GameStats {
  const GameStats({
    required this.games,
    required this.bestScore,
    required this.totalScore,
    required this.bestTile,
    required this.reached2048,
  });

  static const empty = GameStats(
    games: 0,
    bestScore: 0,
    totalScore: 0,
    bestTile: 0,
    reached2048: 0,
  );

  factory GameStats.of(Iterable<GameResult> results) {
    var games = 0;
    var best = 0;
    var total = 0;
    var tile = 0;
    var reached = 0;
    for (final r in results) {
      games++;
      best = max(best, r.score);
      total += r.score;
      tile = max(tile, r.maxTile);
      if (r.maxTile >= 2048) reached++;
    }
    return GameStats(
      games: games,
      bestScore: best,
      totalScore: total,
      bestTile: tile,
      reached2048: reached,
    );
  }

  final int games;
  final int bestScore;
  final int totalScore;
  final int bestTile;

  /// 2048 타일을 만든 판 수
  final int reached2048;

  int get averageScore => games == 0 ? 0 : totalScore ~/ games;
}
