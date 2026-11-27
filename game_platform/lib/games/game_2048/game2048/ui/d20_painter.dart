import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../logic/d20_geometry.dart';
import '../services/dice_service.dart';

/// 바닥(탁자) 위의 정20면체를 진짜 3D 로 그린다 (외부 3D 엔진 없이 직접 계산).
///
/// 월드 좌표는 y 가 위이고 바닥은 y=0 평면이다.
/// 1. 주사위는 가장 낮은 꼭짓점이 바닥에 정확히 닿는 높이에 놓인다 ([D20Geometry.heightAboveFloor]).
/// 2. 바닥 매트와 그림자도 같은 평면 위의 도형으로 투영해서, 카메라가 올라가면 함께 변한다.
/// 3. 카메라는 x 축으로 [pitch] 만큼 기울어 원근 투영한다.
/// 4. 카메라를 등진 면은 그리지 않고(볼록 다면체), 광원 각도로 명암을 준다.
/// 5. 숫자는 면의 평면 위에 놓이도록 아핀 변환해서 기울어진 채로 그린다.
class D20Painter extends CustomPainter {
  const D20Painter({
    required this.rotation,
    this.pitch = 0,
    this.zoom = 1,
    this.dx = 0,
    this.lift = 0,
    this.glow = false,
  });

  /// 월드 좌표(y 가 위)에서의 주사위 회전
  final Rot3 rotation;

  /// 카메라 고도각(라디안). 0 이면 수평으로, π/2 이면 바로 위에서 내려다본다.
  final double pitch;

  /// 확대 배율
  final double zoom;

  /// 바닥을 따라 움직인 거리(px)와, 바닥에서 떠오른 높이(px)
  final double dx;
  final double lift;

  /// 타일 브레이커가 나왔을 때의 황금빛 후광
  final bool glow;

  static const _cameraDistance = 3.4;
  static final _light = const V3(-0.35, 0.6, 0.72).normalized();

  static const _normalDark = Color(0xFF4A3C30);
  static const _normalLight = Color(0xFFCDB89E);
  static const _goldDark = Color(0xFF8A6508);
  static const _goldLight = Color(0xFFFFE27A);

  static const _felt = Color(0xFF4F6F52);
  static const _feltEdge = Color(0xFF3A5440);

  /// 바닥 매트(월드 좌표, 반지름 단위)의 반폭/반깊이와 모서리 둥글기
  static const _matHalfWidth = 1.3;
  static const _matHalfDepth = 1.05;
  static const _matCorner = 0.4;

  /// 둥근 사각형 매트의 윤곽을 바닥 평면(y=0) 위의 점으로 만든 것
  static final List<V3> _matOutline = () {
    const arcSteps = 6;
    final points = <V3>[];
    // 각 모서리의 호 중심과 시작 각도
    const corners = [
      (1.0, 1.0, 0.0),
      (-1.0, 1.0, pi / 2),
      (-1.0, -1.0, pi),
      (1.0, -1.0, 3 * pi / 2),
    ];
    for (final (sx, sz, start) in corners) {
      final cx = sx * (_matHalfWidth - _matCorner);
      final cz = sz * (_matHalfDepth - _matCorner);
      for (var i = 0; i <= arcSteps; i++) {
        final a = start + (pi / 2) * i / arcSteps;
        points.add(V3(cx + _matCorner * cos(a), 0, cz + _matCorner * sin(a)));
      }
    }
    return points;
  }();

  /// 숫자 글자 레이아웃은 매 프레임 다시 만들지 않도록 캐시한다.
  static final _labels = <int, TextPainter>{};

  static TextPainter _label(int number) => _labels.putIfAbsent(number, () {
    final isSpecial = number == DiceService.breakerFace;
    return TextPainter(
      text: TextSpan(
        text: '$number',
        style: TextStyle(
          fontSize: _labelUnit,
          fontWeight: FontWeight.w900,
          color: isSpecial ? const Color(0xFF3A2A00) : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  });

  /// 글자 좌표계에서 이 크기(px)가 3D 에서 [_labelSpan] 길이에 해당한다.
  static const _labelUnit = 40.0;
  static const _labelSpan = 0.36;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
    );

    final unit = size.height * 0.222; // 확대 전 반지름(px)
    final radius = unit * zoom;
    final view = Rot3.axisAngle(const V3(1, 0, 0), pitch);

    // 바닥 원점의 화면 위치: 옆에서 볼 땐 아래쪽, 탑뷰에서는 정중앙
    final origin = Offset(
      size.width / 2,
      size.height * (0.78 - 0.28 * sin(pitch)),
    );

    Offset projectView(V3 v) {
      final s = _cameraDistance / (_cameraDistance - v.z);
      return Offset(origin.dx + v.x * s * radius, origin.dy - v.y * s * radius);
    }

    Offset projectWorld(V3 w) => projectView(view.apply(w));

    // 1) 바닥 매트. 카메라가 올라갈수록 깊이 방향으로 넓어져 탑뷰에서도 주사위를 충분히 받친다.
    final depthScale = 1 + 0.55 * sin(pitch);
    final widthScale = 1 + 0.35 * sin(pitch);
    final mat = Path()
      ..addPolygon([
        for (final p in _matOutline)
          projectWorld(V3(p.x * widthScale, 0, p.z * depthScale)),
      ], true);
    canvas.drawPath(mat, Paint()..color = _felt);
    canvas.drawPath(
      mat,
      Paint()
        ..color = _feltEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round,
    );

    // 2) 주사위 위치: 가장 낮은 점이 바닥에 닿고, lift 만큼 떠 있다.
    final geo = D20Geometry.instance;
    final dxUnits = dx / unit;
    final liftUnits = lift / unit;
    final base = V3(dxUnits, geo.heightAboveFloor(rotation) + liftUnits, 0);

    // 3) 바닥에 투영된 그림자 — 닿아 있을수록 진하고 작고, 떠 있을수록 옅고 퍼진다.
    _paintShadow(canvas, projectWorld, dxUnits, liftUnits);

    if (glow) {
      final c = projectWorld(base);
      canvas.drawCircle(
        c,
        radius * 1.5,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD54A).withValues(alpha: 0.55),
              const Color(0xFFFFD54A).withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: radius * 1.5)),
      );
    }

    // 4) 주사위 본체
    V3 toView(V3 modelPoint) => view.apply(base + rotation.apply(modelPoint));
    final r = view * rotation; // 모델 → 화면 방향(법선, 글자 방향용)

    final projected = [for (final v in geo.vertices) projectView(toView(v))];
    const camera = V3(0, 0, _cameraDistance);
    final edge = Paint()
      ..color = Colors.white.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round;

    for (final face in geo.faces) {
      final n = r.apply(face.normal);
      final c = toView(face.center);
      if (n.dot(camera - c) <= 0) continue; // 뒷면

      final isSpecial = face.number == DiceService.breakerFace;
      final brightness = 0.3 + 0.7 * max(0.0, n.dot(_light));
      final color = Color.lerp(
        isSpecial ? _goldDark : _normalDark,
        isSpecial ? _goldLight : _normalLight,
        brightness,
      )!;

      final path = Path()
        ..addPolygon([for (final i in face.indices) projected[i]], true);
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, edge);

      // 비스듬한 면의 숫자는 너무 찌그러지므로 생략
      if (n.z > 0.18) _paintNumber(canvas, face, c, projectView, r);
    }
  }

  void _paintNumber(
    Canvas canvas,
    D20Face face,
    V3 viewCenter,
    Offset Function(V3) projectView,
    Rot3 r,
  ) {
    final origin = projectView(viewCenter);
    final right = r.apply(face.right) * _labelSpan;
    final up = r.apply(face.up) * _labelSpan;
    // 글자 좌표의 x(오른쪽), y(아래쪽)가 면 평면의 right, -up 에 대응한다.
    final a = projectView(viewCenter + right) - origin;
    final b = projectView(viewCenter + up) - origin;
    const k = 1 / _labelUnit;

    final label = _label(face.number);
    canvas.save();
    canvas.transform(
      Float64List.fromList([
        a.dx * k, a.dy * k, 0, 0, //
        -b.dx * k, -b.dy * k, 0, 0,
        0, 0, 1, 0,
        origin.dx, origin.dy, 0, 1,
      ]),
    );
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    canvas.restore();
  }

  void _paintShadow(
    Canvas canvas,
    Offset Function(V3) projectWorld,
    double dxUnits,
    double liftUnits,
  ) {
    // 바닥 평면 위의 원을 투영하므로 카메라 각도에 따라 자연스럽게 타원이 된다.
    Path disc(double radiusUnits) => Path()
      ..addPolygon([
        for (var i = 0; i < 32; i++)
          projectWorld(
            V3(
              dxUnits + radiusUnits * cos(2 * pi * i / 32),
              0,
              radiusUnits * sin(2 * pi * i / 32),
            ),
          ),
      ], true);

    final height = liftUnits.clamp(0.0, 1.5);
    final fade = 1 / (1 + 2.2 * height);

    // 넓게 퍼지는 부드러운 그림자
    canvas.drawPath(
      disc(1.0 + 0.55 * height),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.30 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    // 닿은 부분 바로 아래의 진하고 작은 접촉 그림자
    canvas.drawPath(
      disc(0.72 + 0.2 * height),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5 * fade * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(D20Painter old) =>
      old.rotation != rotation ||
      old.pitch != pitch ||
      old.zoom != zoom ||
      old.dx != dx ||
      old.lift != lift ||
      old.glow != glow;
}
