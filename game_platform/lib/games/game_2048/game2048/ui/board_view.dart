import 'package:flutter/material.dart';

import '../models/game_state.dart';
import '../models/tile.dart';
import 'tile_palette.dart';
import 'tile_view.dart';

/// 4x4 보드. 타일은 id를 키로 사용하므로 이동 시 같은 위젯이 새 좌표로 미끄러진다.
class BoardView extends StatelessWidget {
  const BoardView({
    super.key,
    required this.state,
    this.size = 4,
    this.onTileTap,
  });

  final GameState state;
  final int size;

  /// 지정하면 타일이 탭 가능해지고 빨간 테두리로 강조된다 (타일 브레이커 선택용).
  final ValueChanged<Tile>? onTileTap;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth;
          final gap = side * 0.03;
          final cell = (side - gap * (size + 1)) / size;

          double offset(int index) => gap + index * (cell + gap);

          // 모드가 바뀌어도 TileView 가 다시 만들어지지 않도록 트리 구조는 항상 같게 유지한다.
          Widget tapTarget(Tile tile, bool ghost) {
            final onTap = ghost ? null : onTileTap;
            return GestureDetector(
              onTap: onTap == null ? null : () => onTap(tile),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: onTap == null
                      ? null
                      : Border.all(color: Colors.redAccent, width: 3),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: TileView(tile: tile, size: cell, isGhost: ghost),
              ),
            );
          }

          Widget positioned(Tile tile, {required bool ghost}) {
            return AnimatedPositioned(
              key: ValueKey(tile.id),
              duration: BoardAnimation.slide,
              curve: Curves.easeOut,
              left: offset(tile.col),
              top: offset(tile.row),
              width: cell,
              height: cell,
              child: tapTarget(tile, ghost),
            );
          }

          return DecoratedBox(
            decoration: BoxDecoration(
              color: TilePalette.board,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              children: [
                for (var i = 0; i < size * size; i++)
                  Positioned(
                    left: offset(i % size),
                    top: offset(i ~/ size),
                    width: cell,
                    height: cell,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: TilePalette.emptyCell,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                // 사라지는 타일을 먼저 그려서 병합된 타일이 위에 오도록 한다.
                for (final t in state.ghosts) positioned(t, ghost: true),
                for (final t in state.tiles) positioned(t, ghost: false),
              ],
            ),
          );
        },
      ),
    );
  }
}
