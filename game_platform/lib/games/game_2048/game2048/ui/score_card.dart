import 'package:flutter/material.dart';

import '../models/game_state.dart';
import 'tile_palette.dart';

/// 공유용 점수 카드. 애니메이션 없는 정적인 위젯이며 이미지로 캡처된다.
class ScoreCard extends StatelessWidget {
  const ScoreCard({
    super.key,
    required this.state,
    required this.best,
    required this.date,
    this.playerName,
    this.size = 4,
    this.itemUsed = false,
  });

  final GameState state;
  final int best;
  final DateTime date;
  final String? playerName;
  final int size;

  /// 아이템(되돌리기, 타일 브레이커)을 쓴 판이면 카드에 표시한다.
  final bool itemUsed;

  @override
  Widget build(BuildContext context) {
    final dateText =
        '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
    return Container(
      width: 320,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFAF8EF), Color(0xFFF2E4C9)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '2048',
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w900,
              color: TilePalette.darkText,
            ),
          ),
          if (playerName != null)
            Text(
              playerName!,
              style: const TextStyle(fontSize: 14, color: TilePalette.accent),
            ),
          const SizedBox(height: 12),
          Text(
            '${state.score}',
            style: const TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.w800,
              color: TilePalette.darkText,
            ),
          ),
          const Text('점수', style: TextStyle(color: TilePalette.accent)),
          if (itemUsed) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                '아이템 사용판',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.redAccent,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _MiniBoard(state: state, size: size),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _Stat(label: '최고 타일', value: '${state.maxTile}'),
              _Stat(label: '최고 점수', value: '$best'),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            dateText,
            style: const TextStyle(fontSize: 12, color: TilePalette.accent),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: TilePalette.darkText,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: TilePalette.accent),
        ),
      ],
    );
  }
}

class _MiniBoard extends StatelessWidget {
  const _MiniBoard({required this.state, required this.size});

  final GameState state;
  final int size;

  @override
  Widget build(BuildContext context) {
    final values = {for (final t in state.tiles) t.row * size + t.col: t.value};
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: TilePalette.board,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < size; r++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var c = 0; c < size; c++)
                  _MiniCell(value: values[r * size + c]),
              ],
            ),
        ],
      ),
    );
  }
}

class _MiniCell extends StatelessWidget {
  const _MiniCell({required this.value});

  final int? value;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return Container(
      width: 56,
      height: 56,
      margin: const EdgeInsets.all(2.5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: v == null ? TilePalette.emptyCell : TilePalette.tile(v),
        borderRadius: BorderRadius.circular(5),
      ),
      child: v == null
          ? null
          : FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  '$v',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: TilePalette.text(v),
                  ),
                ),
              ),
            ),
    );
  }
}
