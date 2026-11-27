/// 2048 게임 모듈의 공개 진입점.
///
/// 메인 앱에서는 이 파일만 import 하면 된다.
///
/// ```dart
/// import 'games/game2048/game2048.dart';
///
/// final score = await Navigator.push<int>(
///   context,
///   Game2048.route(userId: user.uid, playerName: user.name,
///                  scoreRepository: FirebaseScoreRepository()),
/// );
/// ```
library;

import 'package:flutter/material.dart';

import 'game2048_screen.dart';
import 'services/score_repository.dart';

export 'game2048_screen.dart' show Game2048Screen;
export 'services/score_repository.dart';

abstract final class Game2048 {
  static const routeName = '/game2048';

  /// 메인 화면에서 `Navigator.push` 로 게임을 여는 라우트. 닫힐 때 점수(int)를 돌려준다.
  static Route<int> route({
    String userId = 'guest',
    String? playerName,
    ScoreRepository? scoreRepository,
  }) => MaterialPageRoute<int>(
    settings: const RouteSettings(name: routeName),
    builder: (_) => Game2048Screen(
      userId: userId,
      playerName: playerName,
      scoreRepository: scoreRepository,
    ),
  );
}
