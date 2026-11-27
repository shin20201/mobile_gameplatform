import 'package:cloud_firestore/cloud_firestore.dart';

import 'game2048/game2048.dart';

/// 2048 점수를 팀 파이어스토어(`scores` 컬렉션)에 저장하는 구현.
///
/// 문서 형식은 다른 게임(aim_boost)과 같다:
/// `gameId`, `userId`, `nickname`, `score`, `stats`, `createdAt`.
///
/// 제출은 게임오버와 새 게임 시작(그만둔 판) 때만 온다. 그래도 이어하기 때문에 같은 판이
/// 다시 제출될 수 있으므로(앱 재시작 후 새 게임, 게임오버 후 되돌리기), 판마다 새 문서를
/// 만들지 않고 **사용자당 문서 1개**(`scores/{uid}_game_2048`)에 최고 점수만 갱신한다.
/// 그래서 랭킹에 사용자별로 한 줄씩(최고 점수) 나온다.
///
/// 되돌리기/타일 브레이커를 쓴 판은 [itemGameId] 로 따로 저장해서 일반 랭킹에 섞이지 않는다.
///
/// 사용:
/// ```dart
/// Game2048.route(userId: user.uid, scoreRepository: FirebaseScoreRepository2048())
/// ```
class FirebaseScoreRepository2048 implements ScoreRepository {
  FirebaseScoreRepository2048({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  /// 랭킹 화면이 2048 을 찾을 때 쓰는 gameId. 팀 랭킹 코드와 같은 값이어야 한다.
  static const gameId = 'game_2048';

  /// 아이템 사용판의 gameId (일반 랭킹과 분리)
  static const itemGameId = 'game_2048_item';

  final FirebaseFirestore _db;
  final Map<String, String> _nicknames = {};

  DocumentReference<Map<String, dynamic>> _doc(String userId, bool itemUsed) =>
      _db.collection('scores').doc('${userId}_${itemUsed ? itemGameId : gameId}');

  Future<String> _nickname(String userId) async {
    final cached = _nicknames[userId];
    if (cached != null) return cached;
    final snap = await _db.collection('users').doc(userId).get();
    final name = (snap.data()?['nickname'] as String?) ?? '';
    return _nicknames[userId] = name;
  }

  @override
  Future<void> submitScore({
    required String userId,
    required int score,
    bool itemUsed = false,
  }) async {
    final nickname = await _nickname(userId);
    final ref = _doc(userId, itemUsed);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final old = (snap.data()?['score'] as num?)?.toInt() ?? 0;
      if (snap.exists && score <= old) return; // 최고 점수가 아니면 그대로 둔다
      tx.set(ref, {
        'gameId': itemUsed ? itemGameId : gameId,
        'userId': userId,
        'nickname': nickname,
        'score': score,
        'stats': {'itemUsed': itemUsed},
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<int> fetchBestScore(String userId, {bool itemUsed = false}) async {
    final snap = await _doc(userId, itemUsed).get();
    return (snap.data()?['score'] as num?)?.toInt() ?? 0;
  }
}
