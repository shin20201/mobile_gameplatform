import 'package:flutter/material.dart';

import '../models/tile.dart';
import 'tile_palette.dart';

/// 보드 애니메이션 타이밍. 슬라이드가 끝난 뒤에 등장/병합 효과가 시작된다.
abstract final class BoardAnimation {
  static const slide = Duration(milliseconds: 110);
  static const total = Duration(milliseconds: 270);
  static const slideFraction = 110 / 270;
}

/// 타일 하나를 그리고, 등장/병합/소멸 애니메이션을 직접 제어한다.
///
/// - 새 타일: 0 → 1 로 커지며 등장 (easeOutBack)
/// - 병합된 타일: 0 → 1.2 → 1 로 튀어오름
/// - 병합으로 사라지는 타일(고스트): 목적지에 도착하면 투명해짐
class TileView extends StatefulWidget {
  const TileView({
    super.key,
    required this.tile,
    required this.size,
    this.isGhost = false,
  });

  final Tile tile;
  final double size;
  final bool isGhost;

  @override
  State<TileView> createState() => _TileViewState();
}

class _TileViewState extends State<TileView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double> _scale = const AlwaysStoppedAnimation(1);
  Animation<double> _opacity = const AlwaysStoppedAnimation(1);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: BoardAnimation.total,
    );
    _setUpAnimation();
  }

  @override
  void didUpdateWidget(TileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 같은 위젯이 다음 이동에서 병합 대상이 되어 고스트로 바뀐 경우
    if (!oldWidget.isGhost && widget.isGhost) _setUpAnimation();
  }

  void _setUpAnimation() {
    const start = BoardAnimation.slideFraction;
    final tile = widget.tile;

    if (widget.isGhost) {
      _scale = const AlwaysStoppedAnimation(1);
      _opacity = Tween<double>(begin: 1, end: 0).animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(start, start + 0.1),
        ),
      );
      _controller.forward(from: 0);
    } else if (tile.isMerged) {
      _scale =
          TweenSequence<double>([
            TweenSequenceItem(
              tween: Tween(
                begin: 0.0,
                end: 1.2,
              ).chain(CurveTween(curve: Curves.easeOut)),
              weight: 60,
            ),
            TweenSequenceItem(
              tween: Tween(
                begin: 1.2,
                end: 1.0,
              ).chain(CurveTween(curve: Curves.easeIn)),
              weight: 40,
            ),
          ]).animate(
            CurvedAnimation(
              parent: _controller,
              curve: const Interval(start, 1),
            ),
          );
      _controller.forward(from: 0);
    } else if (tile.isNew) {
      _scale = Tween<double>(begin: 0, end: 1).animate(
        CurvedAnimation(
          parent: _controller,
          curve: const Interval(start, 1, curve: Curves.easeOutBack),
        ),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.tile.value;
    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: TilePalette.tile(value),
            borderRadius: BorderRadius.circular(6),
          ),
          child: FittedBox(
            child: Text(
              '$value',
              style: TextStyle(
                fontSize: widget.size * 0.45,
                fontWeight: FontWeight.w800,
                color: TilePalette.text(value),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
