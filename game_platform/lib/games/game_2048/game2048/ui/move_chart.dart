import 'dart:math';

import 'package:flutter/material.dart';

import '../logic/game_analyzer.dart';
import 'grade_style.dart';
import 'tile_palette.dart';

/// 수마다 손해(100 - 정확도)를 막대로 보여주는 차트. 막대가 높을수록 아쉬운 수다.
///
/// - 축은 하나뿐이다: 가로는 수의 순서, 세로는 손해(%).
/// - 막대 색은 등급 색이고, 등급은 아래 범례/목록에서 아이콘과 라벨로도 확인할 수 있다.
/// - 차트 전체가 터치 영역이라 막대가 얇아도 탭하거나 끌어서 수를 고를 수 있다.
class MoveChart extends StatelessWidget {
  const MoveChart({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  final List<MoveAnalysis> items;
  final int selected;
  final ValueChanged<int> onSelect;

  static const _leftPad = 30.0;
  static const _bottomPad = 20.0;
  static const _topPad = 8.0;

  int _indexAt(double dx, double width) {
    final plotWidth = width - _leftPad - 4;
    final i = ((dx - _leftPad) / plotWidth * items.length).floor();
    return i.clamp(0, items.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => onSelect(_indexAt(d.localPosition.dx, width)),
          onHorizontalDragUpdate: (d) =>
              onSelect(_indexAt(d.localPosition.dx, width)),
          child: SizedBox(
            height: 130,
            width: double.infinity,
            child: CustomPaint(
              painter: _MoveChartPainter(items: items, selected: selected),
            ),
          ),
        );
      },
    );
  }
}

class _MoveChartPainter extends CustomPainter {
  _MoveChartPainter({required this.items, required this.selected});

  final List<MoveAnalysis> items;
  final int selected;

  static const _grid = Color(0x22776E65);
  static const _axis = Color(0x66776E65);

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      MoveChart._leftPad,
      MoveChart._topPad,
      size.width - 4,
      size.height - MoveChart._bottomPad,
    );
    final n = items.length;
    if (n == 0) return;

    // 가로 보조선(50%)과 기준선. 격자는 데이터보다 눈에 띄지 않게 흐리게 둔다.
    final gridPaint = Paint()
      ..color = _grid
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(plot.left, plot.center.dy),
      Offset(plot.right, plot.center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      Paint()
        ..color = _axis
        ..strokeWidth = 1.2,
    );
    _text(canvas, '0', Offset(plot.left - 6, plot.bottom), alignRight: true);
    _text(
      canvas,
      '50',
      Offset(plot.left - 6, plot.center.dy),
      alignRight: true,
    );
    _text(
      canvas,
      '100%',
      Offset(plot.left - 6, plot.top + 4),
      alignRight: true,
    );

    final slot = plot.width / n;
    final barWidth = max(1.2, min(slot * 0.7, 8.0));

    // 선택한 수의 세로 띠
    final sx = plot.left + (selected + 0.5) * slot;
    canvas.drawRect(
      Rect.fromLTRB(
        sx - max(slot / 2, 3),
        plot.top,
        sx + max(slot / 2, 3),
        plot.bottom,
      ),
      Paint()..color = TilePalette.accent.withValues(alpha: 0.18),
    );

    for (var i = 0; i < n; i++) {
      final a = items[i];
      final loss = (100 - a.accuracy).clamp(0.0, 100.0);
      // 거의 손해가 없는 수도 기준선 위에 작은 점으로 남겨 "수가 있었음"을 보여준다.
      final h = max(loss / 100 * plot.height, 2.0);
      final x = plot.left + (i + 0.5) * slot;
      final color = a.grade.isError
          ? a.grade.color
          : a.grade.color.withValues(alpha: 0.55);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x - barWidth / 2, plot.bottom - h, barWidth, h),
          topLeft: Radius.circular(min(barWidth / 2, 3)),
          topRight: Radius.circular(min(barWidth / 2, 3)),
        ),
        Paint()..color = color,
      );
    }

    // 선택한 막대의 머리에 표시
    final sel = items[selected];
    final selH = max(
      (100 - sel.accuracy).clamp(0.0, 100.0) / 100 * plot.height,
      2.0,
    );
    canvas.drawCircle(
      Offset(sx, plot.bottom - selH),
      4,
      Paint()..color = sel.grade.color,
    );
    canvas.drawCircle(
      Offset(sx, plot.bottom - selH),
      4,
      Paint()
        ..color = TilePalette.background
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // 가로축 눈금: 처음 / 중간 / 끝 수 번호만
    final ticks = {0, n ~/ 2, n - 1};
    for (final i in ticks) {
      _text(
        canvas,
        '${i + 1}',
        Offset(plot.left + (i + 0.5) * slot, plot.bottom + 3),
        centerX: true,
        below: true,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    Offset anchor, {
    bool alignRight = false,
    bool centerX = false,
    bool below = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 10, color: TilePalette.darkText),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = anchor.dx;
    if (alignRight) dx -= tp.width;
    if (centerX) dx -= tp.width / 2;
    final dy = below ? anchor.dy : anchor.dy - tp.height / 2;
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(_MoveChartPainter old) =>
      old.items != items || old.selected != selected;
}
