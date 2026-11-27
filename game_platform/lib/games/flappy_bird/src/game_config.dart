/// 게임 밸런스 상수 모음.
///
/// 모든 값은 높이 800짜리 "가상 월드" 기준 단위입니다.
/// 실제 화면 크기와 상관없이 같은 난이도가 나오도록
/// 그릴 때만 화면 높이에 맞춰 확대/축소합니다.
class GameConfig {
  GameConfig._();

  /// 가상 월드의 높이 (폭은 화면 비율에 맞춰 계산)
  static const double worldHeight = 800;

  // --- 새(플레이어) ---
  static const double birdRadius = 18;
  static const double gravity = 1800; // 아래로 당기는 가속도 (단위/초²)
  static const double flapVelocity = -560; // 탭 했을 때 위로 튀는 속도
  static const double maxFallSpeed = 900; // 낙하 속도 상한

  // --- 기둥(장애물) ---
  static const double pillarWidth = 72;
  static const double gapHeight = 190; // 위/아래 기둥 사이 통로 높이
  static const double pillarSpacing = 270; // 기둥 사이 가로 간격
  static const double gapMargin = 70; // 통로가 천장/바닥에 너무 붙지 않게
  static const double scrollSpeed = 180; // 화면이 흘러가는 속도 (단위/초)

  // --- 지형 ---
  static const double groundHeight = 96;

  /// 게임오버 후 바로 재시작되지 않도록 막는 시간(초)
  static const double restartDelay = 0.6;
}
