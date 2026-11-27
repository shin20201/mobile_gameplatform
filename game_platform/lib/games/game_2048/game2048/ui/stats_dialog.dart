import 'package:flutter/material.dart';

import '../game_controller.dart';
import '../models/game_stats.dart';
import 'tile_palette.dart';

/// 일반판과 아이템 사용판(되돌리기, 타일 브레이커를 쓴 판)의 통계를 나란히 보여준다.
Future<void> showStatsDialog(
  BuildContext context, {
  required GameController controller,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => StatsDialog(
      normal: controller.statsFor(itemUsed: false),
      item: controller.statsFor(itemUsed: true),
    ),
  );
}

class StatsDialog extends StatelessWidget {
  const StatsDialog({super.key, required this.normal, required this.item});

  final GameStats normal;
  final GameStats item;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: TilePalette.background,
      title: const Text(
        '통계',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          color: TilePalette.darkText,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Table(
              columnWidths: const {
                0: FlexColumnWidth(1.3),
                1: FlexColumnWidth(),
                2: FlexColumnWidth(),
              },
              children: [
                _row('', '일반판', '아이템 사용판', header: true),
                _row('판 수', '${normal.games}', '${item.games}'),
                _row('최고 점수', '${normal.bestScore}', '${item.bestScore}'),
                _row('평균 점수', '${normal.averageScore}', '${item.averageScore}'),
                _row('최고 타일', '${normal.bestTile}', '${item.bestTile}'),
                _row(
                  '2048 달성',
                  '${normal.reached2048}판',
                  '${item.reached2048}판',
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              '되돌리기나 타일 브레이커를 쓴 판은 \'아이템 사용판\'으로 자동 집계돼요. '
              '최고 점수와 서버 기록도 일반판과 따로 관리돼요. 지금 하는 판도 포함돼요.',
              style: TextStyle(fontSize: 12, color: TilePalette.darkText),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('닫기'),
        ),
      ],
    );
  }

  TableRow _row(String label, String a, String b, {bool header = false}) {
    final style = TextStyle(
      fontSize: header ? 13 : 14,
      fontWeight: header ? FontWeight.w800 : FontWeight.w600,
      color: TilePalette.darkText,
    );
    Widget cell(String text, TextAlign align) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(text, textAlign: align, style: style),
    );
    return TableRow(
      children: [
        cell(label, TextAlign.start),
        cell(a, TextAlign.end),
        cell(b, TextAlign.end),
      ],
    );
  }
}
