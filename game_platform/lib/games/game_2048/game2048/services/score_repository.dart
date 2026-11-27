/// 점수를 서버(Firebase 등)에 올리고 내려받는 통로.
///
/// 게임은 Firebase를 직접 알지 못한다. 메인 앱(로그인/랭킹 담당)이 이 인터페이스를
/// 구현해서 [Game2048Screen]에 넘겨주면 된다.
///
/// ```dart
/// class FirebaseScoreRepository implements ScoreRepository {
///   @override
///   Future<void> submitScore({
///     required String userId,
///     required int score,
///     bool itemUsed = false,
///   }) async {
///     // itemUsed 가 false 면 일반 기록, true 면 아이템 사용 기록으로 따로 저장
///   }
///   @override
///   Future<int> fetchBestScore(String userId, {bool itemUsed = false}) async =>
///       /* Firestore 조회 */ 0;
/// }
/// ```
abstract class ScoreRepository {
  /// 한 판에서 얻은 점수를 제출한다. 최고점 갱신 여부는 구현체가 판단한다.
  ///
  /// 게임오버 때와 새 게임을 시작할 때(진행 중이던 판을 그만둔 경우)만 불린다.
  /// 화면을 나갈 때는 불리지 않는다 (판은 저장되어 나중에 이어서 한다).
  ///
  /// 기록은 두 갈래다. 되돌리기나 타일 브레이커를 쓴 판은 [itemUsed] 가 true 로 오고,
  /// 일반 기록과 섞이지 않도록 **따로 저장**해야 한다 (랭킹도 따로 낼 수 있다).
  Future<void> submitScore({
    required String userId,
    required int score,
    bool itemUsed = false,
  });

  /// 서버에 저장된 이 사용자의 최고 점수. 없으면 0. [itemUsed] 로 어느 갈래의 기록인지 고른다.
  Future<int> fetchBestScore(String userId, {bool itemUsed = false});
}

/// 서버 없이 앱 메모리에만 점수를 기억하는 구현. 개발/테스트용 기본값이다.
class InMemoryScoreRepository implements ScoreRepository {
  final Map<String, int> _best = {};
  final Map<String, int> _itemBest = {};

  @override
  Future<void> submitScore({
    required String userId,
    required int score,
    bool itemUsed = false,
  }) async {
    final map = itemUsed ? _itemBest : _best;
    if (score > (map[userId] ?? 0)) map[userId] = score;
  }

  @override
  Future<int> fetchBestScore(String userId, {bool itemUsed = false}) async =>
      (itemUsed ? _itemBest : _best)[userId] ?? 0;
}
