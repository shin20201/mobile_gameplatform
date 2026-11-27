import 'dart:math';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game_controller.dart';
import '../logic/d20_geometry.dart';
import '../services/dice_service.dart';
import '../services/shake_detector.dart';
import 'd20_painter.dart';
import 'tile_palette.dart';

/// 하루 한 번 휴대폰을 흔들어 정20면체 주사위를 굴리는 다이얼로그.
Future<void> showDiceDialog(
  BuildContext context, {
  required GameController controller,
  ShakeDetector? shakeDetector,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => DiceDialog(
      controller: controller,
      shakeDetector: shakeDetector ?? ShakeDetector(),
    ),
  );
}

enum _Phase { ready, rolling, settling, done, alreadyRolled }

/// 한 번 굴릴 때의 물리 연출 계획. 결과(눈)는 미리 정해져 있고,
/// 회전이 감속하면서 정확히 그 면이 위를 향해 바닥에 눕도록 끝난다.
class _RollPlan {
  _RollPlan(this.number, Random random)
    : finalRotation = D20Geometry.instance.restingOrientation(number),
      axisA = _randomAxis(random),
      axisB = _randomAxis(random),
      totalA = (5 + random.nextDouble() * 2) * pi,
      totalB = (3 + random.nextDouble() * 2) * pi;

  static const bounces = 3;

  final int number;
  final Rot3 finalRotation;
  final V3 axisA;
  final V3 axisB;
  final double totalA;
  final double totalB;

  static V3 _randomAxis(Random r) => V3(
    r.nextDouble() - 0.5,
    r.nextDouble() - 0.5,
    r.nextDouble() - 0.5 + 0.1,
  ).normalized();

  /// 남은 회전량 비율. 일정하게 감속하다가 t=1 에서 0 이 된다.
  static double _remaining(double t) => (1 - t) * (1 - t);

  /// t(0~1) 시점의 회전. 두 축으로 동시에 굴러서 불규칙하게 구른다.
  Rot3 rotationAt(double t) {
    final r = _remaining(t);
    return Rot3.axisAngle(axisA, totalA * r) *
        Rot3.axisAngle(axisB, totalB * r) *
        finalRotation;
  }

  /// 던진 방향으로 미끄러져 오며 감속한다 (px)
  double dxAt(double t) => -30 * _remaining(t);

  /// 바닥에서 튀어 오르는 높이. 튈 때마다 낮아진다 (px)
  double liftAt(double t) => 36 * _remaining(t) * sin(bounces * pi * t).abs();
}

class DiceDialog extends StatefulWidget {
  const DiceDialog({
    super.key,
    required this.controller,
    required this.shakeDetector,
  });

  final GameController controller;
  final ShakeDetector shakeDetector;

  @override
  State<DiceDialog> createState() => _DiceDialogState();
}

class _DiceDialogState extends State<DiceDialog> with TickerProviderStateMixin {
  static const _rollDuration = Duration(milliseconds: 2400);
  static const _cameraDuration = Duration(milliseconds: 1200);

  /// 굴러가는 동안의 카메라 고도각 (약간 위에서 비스듬히 내려다봄)
  static const _sidePitch = 0.55;

  /// 정지 후 카메라가 올라가 도달하는 탑뷰 (바로 위에서 내려다봄)
  static const _topPitch = pi / 2;

  /// 굴리기 전/후에 천천히 돌며 3D 임을 보여주는 대기 회전
  late final AnimationController _idle;

  /// 한 번 굴리는 동안의 진행도 0 → 1
  late final AnimationController _roll;

  /// 멈춘 뒤 카메라가 탑뷰로 올라가는 진행도 0 → 1
  late final AnimationController _camera;

  final _random = Random();
  _RollPlan? _plan;
  late _Phase _phase;
  int? _result;
  int _lastBounce = 0;

  @override
  void initState() {
    super.initState();
    _idle = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();
    _roll = AnimationController(vsync: this, duration: _rollDuration)
      ..addListener(_onRollTick)
      ..addStatusListener(_onRollStatus);
    _camera = AnimationController(vsync: this, duration: _cameraDuration)
      ..addStatusListener(_onCameraStatus);

    _phase = widget.controller.canRollToday
        ? _Phase.ready
        : _Phase.alreadyRolled;
    if (_phase == _Phase.ready) widget.shakeDetector.start(_startRoll);
  }

  Future<void> _startRoll() async {
    if (_phase != _Phase.ready) return;
    // 한 번 굴리기 시작하면 흔들림 감지는 더 필요 없다.
    widget.shakeDetector.stop();
    setState(() => _phase = _Phase.rolling);
    HapticFeedback.mediumImpact();

    final face = await widget.controller.rollDice();
    if (!mounted) return;
    if (face == null) {
      setState(() => _phase = _Phase.alreadyRolled);
      return;
    }
    _plan = _RollPlan(face, _random);
    _result = face;
    _lastBounce = 0;
    _idle.stop();
    _roll.forward(from: 0);
  }

  /// 바닥에 닿을 때마다 가볍게 진동한다.
  void _onRollTick() {
    final bounce = (_roll.value * _RollPlan.bounces).floor();
    if (bounce != _lastBounce) {
      _lastBounce = bounce;
      HapticFeedback.lightImpact();
    }
  }

  /// 바닥에 멈추면 잠깐 뜸을 들인 뒤 카메라가 탑뷰로 올라간다.
  void _onRollStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    HapticFeedback.heavyImpact();
    setState(() => _phase = _Phase.settling);
    _camera.forward(from: 0);
  }

  void _onCameraStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    setState(() => _phase = _Phase.done);
  }

  /// 디버그 전용: 오늘 굴린 기록을 지우고 처음 상태로 되돌린다.
  Future<void> _debugReset() async {
    await widget.controller.debugResetDailyRoll();
    if (!mounted) return;
    _roll.reset();
    _camera.reset();
    _idle.repeat();
    setState(() {
      _plan = null;
      _result = null;
      _phase = _Phase.ready;
    });
    widget.shakeDetector.start(_startRoll);
  }

  @override
  void dispose() {
    widget.shakeDetector.stop();
    _idle.dispose();
    _roll.dispose();
    _camera.dispose();
    super.dispose();
  }

  String get _message => switch (_phase) {
    _Phase.ready => '휴대폰을 흔들어 주사위를 굴리세요!',
    _Phase.rolling || _Phase.settling => '굴러가는 중...',
    _Phase.alreadyRolled => '오늘은 이미 굴렸어요.\n내일 다시 도전하세요!',
    _Phase.done =>
      DiceService.isBreaker(_result!)
          ? '${_result!} 이 나왔어요!\n타일 브레이커 획득!'
          : '${_result!} 이 나왔어요.\n꽝! 내일 다시 도전하세요.',
  };

  /// 현재 시점의 주사위 모양을 계산해서 그린다.
  Widget _buildDice() {
    return AnimatedBuilder(
      animation: Listenable.merge([_idle, _roll, _camera]),
      builder: (context, _) {
        final plan = _plan;
        final D20Painter painter;
        if (plan != null && _phase == _Phase.rolling) {
          final t = _roll.value;
          painter = D20Painter(
            rotation: plan.rotationAt(t),
            pitch: _sidePitch,
            dx: plan.dxAt(t),
            lift: plan.liftAt(t),
          );
        } else if (plan != null &&
            (_phase == _Phase.settling || _phase == _Phase.done)) {
          // 바닥에 놓인 채로 카메라만 옆 → 위로 이동하며 살짝 다가간다.
          final k = Curves.easeInOutCubic.transform(
            _phase == _Phase.done ? 1 : _camera.value,
          );
          painter = D20Painter(
            rotation: plan.finalRotation,
            pitch: _sidePitch + (_topPitch - _sidePitch) * k,
            zoom: 1 + 0.12 * k,
            glow: _phase == _Phase.done && DiceService.isBreaker(plan.number),
          );
        } else {
          // 대기 중: 황금색 20번 면이 위를 향한 채 바닥 위에서 천천히 자전
          painter = D20Painter(
            rotation:
                Rot3.axisAngle(const V3(0, 1, 0), _idle.value * 2 * pi) *
                D20Geometry.instance.restingOrientation(
                  DiceService.breakerFace,
                ),
            pitch: _sidePitch,
          );
        }
        return SizedBox(
          width: double.infinity,
          height: 270,
          child: CustomPaint(painter: painter),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWin = _result != null && DiceService.isBreaker(_result!);
    return AlertDialog(
      backgroundColor: TilePalette.background,
      title: const Text(
        '오늘의 주사위',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: TilePalette.darkText,
          fontWeight: FontWeight.w800,
        ),
      ),
      // 화면이 낮아도(가로 모드 등) 넘치지 않도록 스크롤 가능하게 한다.
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDice(),
            const SizedBox(height: 8),
            Text(
              _message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: _phase == _Phase.done && isWin
                    ? FontWeight.w800
                    : FontWeight.w500,
                color: TilePalette.darkText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '황금색 면(20) 단 하나가 타일 브레이커',
              style: TextStyle(
                fontSize: 12,
                color: TilePalette.darkText.withValues(alpha: 0.7),
              ),
            ),
            if (kDebugMode &&
                _phase != _Phase.rolling &&
                _phase != _Phase.settling)
              TextButton.icon(
                onPressed: _debugReset,
                icon: const Icon(Icons.bug_report, size: 18),
                label: const Text('디버그: 오늘 기록 초기화'),
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              ),
            if (_phase == _Phase.ready) ...[
              const SizedBox(height: 8),
              // 센서가 없거나 흔들기 어려운 환경을 위한 대체 수단
              TextButton(
                onPressed: _startRoll,
                child: const Text('흔들 수 없나요? 눌러서 굴리기'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _phase == _Phase.rolling || _phase == _Phase.settling
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('닫기'),
        ),
      ],
    );
  }
}
