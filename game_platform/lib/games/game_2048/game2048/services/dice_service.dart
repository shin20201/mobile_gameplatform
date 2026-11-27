import 'dart:math';

/// 하루 한 번 굴리는 정20면체 주사위의 규칙.
///
/// 20면 중 [breakerFace] 한 면만 타일 브레이커이고 나머지 19면은 꽝이다 (확률 1/20).
class DiceService {
  DiceService({Random? random}) : _random = random ?? Random();

  static const faces = 20;
  static const breakerFace = 20;

  final Random _random;

  /// 1 ~ 20 사이의 면이 나온다.
  int roll() => _random.nextInt(faces) + 1;

  static bool isBreaker(int face) => face == breakerFace;

  /// "오늘" 을 구분하기 위한 기기 로컬 날짜 키 (예: 2026-10-13)
  static String dateKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
