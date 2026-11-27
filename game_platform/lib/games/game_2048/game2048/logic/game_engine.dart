import 'dart:math';

import '../models/game_state.dart';
import '../models/tile.dart';

enum Direction { up, down, left, right }

/// 2048 규칙을 담은 순수 다트 로직. 플러터에 의존하지 않아 단위 테스트가 쉽다.
class GameEngine {
  GameEngine({Random? random, this.size = 4, this.spawnAfterMove = true})
    : _random = random ?? Random();

  final int size;

  /// false 이면 이동 후 새 타일을 만들지 않는다 (테스트용).
  final bool spawnAfterMove;
  final Random _random;

  GameState newGame() => _spawn(_spawn(const GameState(tiles: [])));

  /// [dir] 방향으로 이동한다. 아무것도 움직이지 않으면 null.
  GameState? move(GameState state, Direction dir) {
    final grid = {for (final t in state.tiles) t.row * size + t.col: t};
    final tiles = <Tile>[];
    final ghosts = <Tile>[];
    var gained = 0;
    var changed = false;
    var nextId = state.nextId;

    for (var line = 0; line < size; line++) {
      final cells = _lineCells(dir, line);
      final out = <Tile>[];
      var lastMerged = false;

      for (final (row, col) in cells) {
        final tile = grid[row * size + col];
        if (tile == null) continue;

        if (out.isNotEmpty && !lastMerged && out.last.value == tile.value) {
          // 앞 타일과 합치기: 두 타일은 목적지로 이동한 뒤 사라지고 새 타일이 생긴다.
          final (tr, tc) = cells[out.length - 1];
          final first = out.removeLast();
          ghosts
            ..add(first.movedTo(tr, tc))
            ..add(tile.movedTo(tr, tc));
          final merged = Tile(
            id: nextId++,
            value: tile.value * 2,
            row: tr,
            col: tc,
            isMerged: true,
          );
          out.add(merged);
          gained += merged.value;
          lastMerged = true;
          changed = true;
        } else {
          final (tr, tc) = cells[out.length];
          if (tr != tile.row || tc != tile.col) changed = true;
          out.add(tile.movedTo(tr, tc));
          lastMerged = false;
        }
      }
      tiles.addAll(out);
    }

    if (!changed) return null;

    var next = state.copyWith(
      tiles: tiles,
      ghosts: ghosts,
      score: state.score + gained,
      nextId: nextId,
    );
    if (spawnAfterMove) next = _spawn(next);
    return next.copyWith(
      hasWon: state.hasWon || next.maxTile >= 2048,
      isOver: _isStuck(next.tiles),
    );
  }

  /// 타일 브레이커: [tileId] 타일 하나를 부순다. 없는 타일이면 null.
  ///
  /// 칸이 비므로 꽉 차서 끝난 판도 다시 이어갈 수 있다. 점수는 변하지 않는다.
  GameState? breakTile(GameState state, int tileId) {
    final index = state.tiles.indexWhere((t) => t.id == tileId);
    if (index < 0) return null;
    final target = state.tiles[index];
    final tiles = [...state.tiles]..removeAt(index);
    return state.copyWith(
      tiles: tiles,
      // 사라지는 연출을 위해 고스트로 잠시 남긴다.
      ghosts: [target.movedTo(target.row, target.col)],
      isOver: _isStuck(tiles),
    );
  }

  /// 이동 방향의 "앞쪽 칸"부터 "뒤쪽 칸" 순서로 한 줄의 좌표를 돌려준다.
  List<(int, int)> _lineCells(Direction dir, int line) => switch (dir) {
    Direction.left => [for (var c = 0; c < size; c++) (line, c)],
    Direction.right => [for (var c = size - 1; c >= 0; c--) (line, c)],
    Direction.up => [for (var r = 0; r < size; r++) (r, line)],
    Direction.down => [for (var r = size - 1; r >= 0; r--) (r, line)],
  };

  GameState _spawn(GameState state) {
    final occupied = {for (final t in state.tiles) t.row * size + t.col};
    final empty = [
      for (var i = 0; i < size * size; i++)
        if (!occupied.contains(i)) i,
    ];
    if (empty.isEmpty) return state;
    final cell = empty[_random.nextInt(empty.length)];
    final tile = Tile(
      id: state.nextId,
      value: _random.nextInt(10) == 0 ? 4 : 2,
      row: cell ~/ size,
      col: cell % size,
      isNew: true,
    );
    return state.copyWith(
      tiles: [...state.tiles, tile],
      nextId: state.nextId + 1,
    );
  }

  /// 빈 칸이 없고 이웃한 같은 값도 없으면 더 이상 움직일 수 없다.
  bool _isStuck(List<Tile> tiles) {
    if (tiles.length < size * size) return false;
    final values = {for (final t in tiles) t.row * size + t.col: t.value};
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final v = values[r * size + c];
        if (c + 1 < size && values[r * size + c + 1] == v) return false;
        if (r + 1 < size && values[(r + 1) * size + c] == v) return false;
      }
    }
    return true;
  }
}
