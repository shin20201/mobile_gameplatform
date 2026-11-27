import 'dart:ui';

import 'game_config.dart';

/// 위/아래 한 쌍의 기둥. 둘 사이의 빈 공간(gap)을 새가 통과해야 합니다.
class PillarPair {
  PillarPair({required this.x, required this.gapCenterY});

  /// 기둥 왼쪽 끝의 x 좌표
  double x;
  final double gapCenterY;

  /// 점수를 이미 줬는지 (한 쌍당 1점만)
  bool passed = false;

  double get width => GameConfig.pillarWidth;
  double get gapTop => gapCenterY - GameConfig.gapHeight / 2;
  double get gapBottom => gapCenterY + GameConfig.gapHeight / 2;

  Rect get topRect => Rect.fromLTRB(x, 0, x + width, gapTop);
  Rect bottomRect(double groundY) => Rect.fromLTRB(x, gapBottom, x + width, groundY);

  bool get isOffScreen => x + width < 0;
}
