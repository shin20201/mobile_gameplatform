import 'package:flutter/material.dart';

import 'tile_palette.dart';

/// 애니메이션 없이 보드의 한 순간을 그린다 (분석 화면에서 지난 수의 보드를 보여줄 때 사용).
///
/// [cells] 는 행 우선 16칸이며 각 칸은 2의 지수(0 이면 빈 칸)다.
class StaticBoardView extends StatelessWidget {
  const StaticBoardView({super.key, required this.cells, this.size = 4});

  final List<int> cells;
  final int size;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth;
          final gap = side * 0.03;
          final cell = (side - gap * (size + 1)) / size;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: TilePalette.board,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              children: [
                for (var i = 0; i < size * size; i++)
                  Positioned(
                    left: gap + (i % size) * (cell + gap),
                    top: gap + (i ~/ size) * (cell + gap),
                    width: cell,
                    height: cell,
                    child: _Cell(exponent: cells[i], size: cell),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.exponent, required this.size});

  final int exponent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final value = exponent == 0 ? 0 : 1 << exponent;
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: value == 0 ? TilePalette.emptyCell : TilePalette.tile(value),
        borderRadius: BorderRadius.circular(5),
      ),
      child: value == 0
          ? null
          : FittedBox(
              child: Text(
                '$value',
                style: TextStyle(
                  fontSize: size * 0.45,
                  fontWeight: FontWeight.w800,
                  color: TilePalette.text(value),
                ),
              ),
            ),
    );
  }
}
