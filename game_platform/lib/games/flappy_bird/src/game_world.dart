import 'dart:math';
import 'dart:ui';

import 'bird.dart';
import 'game_config.dart';
import 'pillar.dart';

enum GamePhase { ready, playing, gameOver }

/// 게임의 모든 상태와 규칙. Flutter 위젯과 분리된 순수 로직이라
/// 화면 없이도 테스트할 수 있습니다.
class GameWorld {
  GameWorld({required this.width, Random? random}) : _random = random ?? Random() {
    reset();
  }

  /// 가상 월드 폭 (화면 비율에 따라 달라짐)
  double width;
  double get height => GameConfig.worldHeight;
  double get groundY => height - GameConfig.groundHeight;

  final Random _random;
  late Bird bird;
  final List<PillarPair> pillars = [];

  GamePhase phase = GamePhase.ready;
  int score = 0;

  /// 누적 시간 / 이동 거리 (배경 애니메이션용)
  double time = 0;
  double distance = 0;

  /// 게임오버가 된 뒤 흐른 시간
  double _gameOverElapsed = 0;
  bool get canRestart => phase == GamePhase.gameOver && _gameOverElapsed >= GameConfig.restartDelay;

  /// 게임오버 순간 1회 호출 (최고 점수 저장 등에 사용)
  void Function(int score)? onGameOver;

  void reset() {
    bird = Bird(x: width * 0.3, y: height * 0.45);
    pillars.clear();
    score = 0;
    phase = GamePhase.ready;
    _gameOverElapsed = 0;
  }

  /// 화면 탭 처리
  void tap() {
    switch (phase) {
      case GamePhase.ready:
        phase = GamePhase.playing;
        bird.flap();
      case GamePhase.playing:
        bird.flap();
      case GamePhase.gameOver:
        if (canRestart) reset();
    }
  }

  /// 매 프레임 호출되는 메인 업데이트. dt = 지난 프레임 이후 시간(초)
  void update(double dt) {
    time += dt;
    if (phase != GamePhase.gameOver) distance += GameConfig.scrollSpeed * dt;

    switch (phase) {
      case GamePhase.ready:
        // 시작 전엔 제자리에서 둥실둥실
        bird.y = height * 0.45 + sin(time * 5) * 8;
      case GamePhase.playing:
        bird.update(dt);
        _updatePillars(dt);
        _checkCollisions();
      case GamePhase.gameOver:
        _gameOverElapsed += dt;
        // 부딪힌 뒤 바닥까지 떨어지는 연출
        if (bird.y < groundY - bird.radius) {
          bird.update(dt);
          bird.y = min(bird.y, groundY - bird.radius);
        }
    }
  }

  void _updatePillars(double dt) {
    for (final p in pillars) {
      p.x -= GameConfig.scrollSpeed * dt;
    }
    pillars.removeWhere((p) => p.isOffScreen);

    // 오른쪽 화면 밖에 항상 다음 기둥이 대기하도록 생성
    while (pillars.isEmpty || pillars.last.x < width) {
      final x = pillars.isEmpty ? width + 80 : pillars.last.x + GameConfig.pillarSpacing;
      pillars.add(PillarPair(x: x, gapCenterY: _randomGapCenter()));
    }

    // 새가 기둥 오른쪽 끝을 지나가면 점수 +1
    for (final p in pillars) {
      if (!p.passed && p.x + p.width < bird.x - bird.radius) {
        p.passed = true;
        score++;
      }
    }
  }

  double _randomGapCenter() {
    final minY = GameConfig.gapHeight / 2 + GameConfig.gapMargin;
    final maxY = groundY - GameConfig.gapHeight / 2 - GameConfig.gapMargin;
    return minY + _random.nextDouble() * (maxY - minY);
  }

  void _checkCollisions() {
    // 천장: 죽지 않고 막히기만 함
    if (bird.y - bird.radius < 0) {
      bird.y = bird.radius;
      bird.velocity = 0;
    }

    // 바닥
    if (bird.y + bird.radius >= groundY) {
      bird.y = groundY - bird.radius;
      _endGame();
      return;
    }

    // 기둥: 원(새) vs 사각형(기둥) 충돌. 판정을 살짝 너그럽게(0.85배)
    final hitRadius = bird.radius * 0.85;
    for (final p in pillars) {
      if (_circleHitsRect(bird.center, hitRadius, p.topRect) ||
          _circleHitsRect(bird.center, hitRadius, p.bottomRect(groundY))) {
        _endGame();
        return;
      }
    }
  }

  /// 사각형 안에서 원의 중심과 가장 가까운 점을 찾아 거리 비교
  static bool _circleHitsRect(Offset c, double r, Rect rect) {
    final nearestX = c.dx.clamp(rect.left, rect.right);
    final nearestY = c.dy.clamp(rect.top, rect.bottom);
    final dx = c.dx - nearestX;
    final dy = c.dy - nearestY;
    return dx * dx + dy * dy <= r * r;
  }

  void _endGame() {
    phase = GamePhase.gameOver;
    _gameOverElapsed = 0;
    if (bird.velocity < 0) bird.velocity = 0;
    onGameOver?.call(score);
  }
}
