import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class RankingService {
  static const chessGameId = 'chess';
  static String readErrorMessage(Object? error) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      return 'Firestore에서 점수 읽기 권한을 거부했습니다.';
    }
    return '점수를 불러오지 못했습니다. 연결 상태를 확인해 주세요.';
  }

  static Stream<Map<String, int>> watchMyBestScores() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Stream.value(<String, int>{});
    return FirebaseFirestore.instance
        .collection('scores')
        .where('userId', isEqualTo: user.uid)
        .snapshots()
        .map((snapshot) {
          final best = <String, int>{};
          for (final doc in snapshot.docs) {
            final data = doc.data();
            final game = data['gameId'];
            final score = data['score'];
            if (game is String && score is num) {
              final value = score.toInt();
              if (game == chessGameId) {
                best[game] = (best[game] ?? 0) + value;
              } else if (!best.containsKey(game) || value > best[game]!) {
                best[game] = value;
              }
            }
          }
          return best;
        });
  }

  // 체스는 누적 AI 승리 수를, 다른 게임은 최고 점수를 표시합니다.
  static Stream<List<RankingEntry>> watchRanking(String game) {
    return FirebaseFirestore.instance
        .collection('scores')
        .where('gameId', isEqualTo: game)
        .snapshots()
        .map((snapshot) {
          final best = <String, RankingEntry>{};
          for (final doc in snapshot.docs) {
            final data = doc.data();
            final uid = data['userId'];
            final score = data['score'];
            if (uid is! String || score is! num) continue;
            final previous = best[uid];
            final entry = RankingEntry(
              userId: uid,
              nickname: data['nickname'] is String
                  ? data['nickname'] as String
                  : 'Player',
              score: game == chessGameId
                  ? (previous?.score ?? 0) + score.toInt()
                  : score.toInt(),
            );
            if (game == chessGameId || previous == null || entry.score > previous.score) {
              best[uid] = entry;
            }
          }
          final entries = best.values.toList();
          entries.sort((a, b) {
            final result = b.score.compareTo(a.score);
            return result != 0 ? result : a.userId.compareTo(b.userId);
          });
          return entries;
        });
  }

  static String newScoreId() =>
      FirebaseFirestore.instance.collection('scores').doc().id;

  static Future<void> saveScore({
    required String game,
    required int score,
    required String scoreId,
    Map<String, int> stats = const {},
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('로그인이 필요합니다.');
    }
    if (score < 0) throw ArgumentError('점수는 0 이상이어야 합니다.');

    // 한 판마다 같은 ID를 사용하여 재시도해도 기록이 중복되지 않습니다.
    await FirebaseFirestore.instance
        .collection('scores')
        .doc(scoreId)
        .set({
          'userId': user.uid,
          'nickname': user.displayName ?? 'Player',
          'gameId': game,
          'score': score,
          'createdAt': FieldValue.serverTimestamp(),
          'stats': stats,
        })
        .timeout(const Duration(seconds: 15));
  }
}

class RankingEntry {
  const RankingEntry({
    required this.userId,
    required this.nickname,
    required this.score,
  });
  final String userId;
  final String nickname;
  final int score;
}
