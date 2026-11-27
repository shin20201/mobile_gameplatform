import 'dart:math';
import 'dart:ui';

import 'game_config.dart';

/// 플레이어 캐릭터. 가로 위치는 고정이고 세로로만 움직입니다.
class Bird {
  Bird({required this.x, required this.y});

  final double x;
  double y;

  /// 세로 속도. 음수 = 위로, 양수 = 아래로.
  double velocity = 0;

  double get radius => GameConfig.birdRadius;
  Offset get center => Offset(x, y);

  /// 속도에 따라 머리를 숙이거나 드는 각도 (라디안)
  double get rotation => (velocity / 600).clamp(-0.45, 1.3);

  /// 탭: 현재 속도를 무시하고 위로 튀어 오르는 속도로 덮어씀
  void flap() => velocity = GameConfig.flapVelocity;

  /// 매 프레임 호출. 중력 → 속도 → 위치 순서로 적분.
  void update(double dt) {
    velocity = min(velocity + GameConfig.gravity * dt, GameConfig.maxFallSpeed);
    y += velocity * dt;
  }
}
