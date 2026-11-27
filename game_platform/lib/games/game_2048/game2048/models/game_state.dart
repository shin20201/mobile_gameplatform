import 'dart:math';

import 'tile.dart';

/// 게임 한 판의 상태. 불변 객체이며 엔진이 새 상태를 만들어 돌려준다.
class GameState {
  const GameState({
    required this.tiles,
    this.ghosts = const [],
    this.score = 0,
    this.nextId = 1,
    this.hasWon = false,
    this.isOver = false,
  });

  final List<Tile> tiles;

  /// 병합되어 사라지는 타일. 목적지까지 미끄러지는 애니메이션을 위해서만 존재하며 저장하지 않는다.
  final List<Tile> ghosts;
  final int score;
  final int nextId;
  final bool hasWon;
  final bool isOver;

  int get maxTile => tiles.fold(0, (best, t) => max(best, t.value));

  GameState copyWith({
    List<Tile>? tiles,
    List<Tile>? ghosts,
    int? score,
    int? nextId,
    bool? hasWon,
    bool? isOver,
  }) => GameState(
    tiles: tiles ?? this.tiles,
    ghosts: ghosts ?? this.ghosts,
    score: score ?? this.score,
    nextId: nextId ?? this.nextId,
    hasWon: hasWon ?? this.hasWon,
    isOver: isOver ?? this.isOver,
  );

  GameState withoutGhosts() =>
      ghosts.isEmpty ? this : copyWith(ghosts: const []);

  Map<String, dynamic> toJson() => {
    'tiles': tiles.map((t) => t.toJson()).toList(),
    'score': score,
    'nextId': nextId,
    'won': hasWon,
    'over': isOver,
  };

  factory GameState.fromJson(Map<String, dynamic> json) => GameState(
    tiles: (json['tiles'] as List)
        .map((e) => Tile.fromJson(e as Map<String, dynamic>))
        .toList(),
    score: json['score'] as int,
    nextId: json['nextId'] as int,
    hasWon: json['won'] as bool,
    isOver: json['over'] as bool,
  );
}
