import 'dart:async';
import 'dart:math';
import 'dart:ui' show VoidCallback;

import 'package:sensors_plus/sensors_plus.dart';

/// 가속도 센서로 "휴대폰을 흔드는 동작"을 감지한다.
///
/// 중력을 제외한 가속도([userAccelerometerEventStream])의 크기가
/// [threshold] (m/s²) 를 넘으면 흔들림으로 본다. 연속 감지를 막기 위해
/// [cooldown] 동안은 다시 반응하지 않는다.
class ShakeDetector {
  ShakeDetector({
    this.magnitudes,
    this.threshold = 15,
    this.cooldown = const Duration(seconds: 1),
  });

  /// 흔들림으로 판단하는 가속도 크기 (m/s²). 가만히 들고 있을 때는 거의 0이다.
  final double threshold;
  final Duration cooldown;

  /// 테스트용으로 주입하는 가속도 크기 스트림. 없으면 실제 센서를 쓴다.
  final Stream<double>? magnitudes;

  StreamSubscription<double>? _subscription;
  DateTime? _lastShake;

  /// 감지를 시작한다. 센서가 없는 기기이면 아무 일도 일어나지 않는다.
  void start(VoidCallback onShake) {
    stop();
    final source =
        magnitudes ??
        userAccelerometerEventStream().map(
          (e) => sqrt(e.x * e.x + e.y * e.y + e.z * e.z),
        );
    _subscription = source.listen((magnitude) {
      if (magnitude < threshold) return;
      final now = DateTime.now();
      final last = _lastShake;
      if (last != null && now.difference(last) < cooldown) return;
      _lastShake = now;
      onShake();
    }, onError: (_) {});
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
  }
}
