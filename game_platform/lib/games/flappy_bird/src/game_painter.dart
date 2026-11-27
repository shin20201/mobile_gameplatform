import 'dart:math';

import 'package:flutter/material.dart';

import 'game_config.dart';
import 'game_world.dart';

/// GameWorld 상태를 캔버스에 그리는 역할만 담당.
/// 이미지 에셋 없이 도형으로 모두 그립니다.
class GamePainter extends CustomPainter {
  GamePainter(this.world, {required Listenable repaint}) : super(repaint: repaint);

  final GameWorld world;

  @override
  void paint(Canvas canvas, Size size) {
    // 가상 월드(높이 800) → 실제 화면 크기로 확대/축소
    final scale = size.height / GameConfig.worldHeight;
    canvas.save();
    canvas.scale(scale);

    _drawSky(canvas);
    _drawClouds(canvas);
    _drawHills(canvas);
    _drawPillars(canvas);
    _drawGround(canvas);
    _drawBird(canvas);

    canvas.restore();
  }

  void _drawSky(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, world.width, world.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B3A67), Color(0xFF7B5FA8), Color(0xFFF2A65A)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );
  }

  /// 구름은 기둥보다 느리게 움직여 원근감(패럴랙스)을 줌
  void _drawClouds(Canvas canvas) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.35);
    const spacing = 220.0;
    final offset = (world.distance * 0.2) % spacing;
    for (var i = -1; i < world.width / spacing + 2; i++) {
      final x = i * spacing - offset;
      final y = 120.0 + (i % 3) * 70;
      canvas.drawCircle(Offset(x, y), 26, paint);
      canvas.drawCircle(Offset(x + 28, y - 10), 32, paint);
      canvas.drawCircle(Offset(x + 60, y), 24, paint);
    }
  }

  void _drawHills(Canvas canvas) {
    final paint = Paint()..color = const Color(0xFF4E3B6E).withValues(alpha: 0.6);
    final base = world.groundY;
    final offset = (world.distance * 0.4) % 300;
    final path = Path()..moveTo(-offset - 300, base);
    for (var x = -offset - 300; x < world.width + 300; x += 300) {
      path.quadraticBezierTo(x + 150, base - 140, x + 300, base);
    }
    path
      ..lineTo(world.width + 300, base)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawPillars(Canvas canvas) {
    final body = Paint()..color = const Color(0xFF3FA796);
    final shade = Paint()..color = const Color(0xFF2E7D70);
    final cap = Paint()..color = const Color(0xFF5CC8B4);
    const capHeight = 26.0;
    const capOverhang = 6.0;

    for (final p in world.pillars) {
      for (final rect in [p.topRect, p.bottomRect(world.groundY)]) {
        canvas.drawRect(rect, body);
        // 오른쪽에 어두운 면을 넣어 입체감
        canvas.drawRect(Rect.fromLTRB(rect.right - 14, rect.top, rect.right, rect.bottom), shade);
      }
      // 통로 쪽 끝에 넓은 머리 장식
      final topCap = Rect.fromLTRB(p.x - capOverhang, p.gapTop - capHeight, p.x + p.width + capOverhang, p.gapTop);
      final bottomCap = Rect.fromLTRB(
        p.x - capOverhang,
        p.gapBottom,
        p.x + p.width + capOverhang,
        p.gapBottom + capHeight,
      );
      for (final c in [topCap, bottomCap]) {
        canvas.drawRRect(RRect.fromRectAndRadius(c, const Radius.circular(6)), cap);
      }
    }
  }

  void _drawGround(Canvas canvas) {
    final top = world.groundY;
    canvas.drawRect(Rect.fromLTRB(0, top, world.width, world.height), Paint()..color = const Color(0xFF6B4F3A));
    canvas.drawRect(Rect.fromLTRB(0, top, world.width, top + 16), Paint()..color = const Color(0xFF8BC34A));

    // 바닥 줄무늬가 기둥과 같은 속도로 흘러가 "이동하는 느낌"을 줌
    final stripe = Paint()..color = const Color(0xFF7CB342);
    const w = 24.0;
    final offset = world.distance % (w * 2);
    for (var x = -offset; x < world.width; x += w * 2) {
      canvas.drawRect(Rect.fromLTWH(x, top, w, 16), stripe);
    }
  }

  void _drawBird(Canvas canvas) {
    final b = world.bird;
    final r = b.radius;
    canvas.save();
    canvas.translate(b.x, b.y);
    canvas.rotate(world.phase == GamePhase.ready ? 0 : b.rotation);

    // 몸통
    canvas.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFFFB74D));
    canvas.drawCircle(const Offset(-2, 5), r * 0.6, Paint()..color = const Color(0xFFFFE0B2));

    // 날개: 시간에 따라 위아래로 퍼덕임 (게임오버 시 멈춤)
    final flap = world.phase == GamePhase.gameOver ? 0.0 : sin(world.time * 22) * 6;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(-r * 0.35, 2 + flap), width: r * 1.1, height: r * 0.7),
      Paint()..color = const Color(0xFFF57C00),
    );

    // 눈
    canvas.drawCircle(Offset(r * 0.4, -r * 0.3), r * 0.32, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(r * 0.5, -r * 0.3), r * 0.15, Paint()..color = Colors.black);

    // 부리
    final beak = Path()
      ..moveTo(r * 0.75, -2)
      ..lineTo(r * 1.35, 3)
      ..lineTo(r * 0.75, 8)
      ..close();
    canvas.drawPath(beak, Paint()..color = const Color(0xFFE53935));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant GamePainter oldDelegate) => oldDelegate.world != world;
}
