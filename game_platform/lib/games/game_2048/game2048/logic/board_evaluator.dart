/// 이동 직후 보드의 가치를 돌려주는 평가 함수.
///
/// [TdSearch] 가 어떤 학습 모델이든 같은 방식으로 쓰도록 만든 공통 인터페이스다.
/// 값은 "이 보드에서 앞으로 얻을 기대 점수"다.
abstract interface class BoardEvaluator {
  /// [board] (이동 직후 보드, 칸당 4비트)의 가치.
  double evaluate(int board);
}
