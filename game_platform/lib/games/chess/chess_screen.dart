import 'package:flutter/material.dart';

import '../../services/ranking_service.dart';
import 'chess_game.dart';

class ChessScreen extends StatelessWidget {
  const ChessScreen({super.key});

  Future<void> _saveWin(BuildContext context, String scoreId) async {
    try {
      await RankingService.saveScore(
        game: RankingService.chessGameId,
        score: 1,
        scoreId: scoreId,
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('체스 승리 기록을 저장하지 못했습니다.'),
          action: SnackBarAction(
            label: '다시 시도',
            onPressed: () => _saveWin(context, scoreId),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ChessStartScreen(
    onAiGameFinished: (result) {
      if (result == 'win') {
        _saveWin(context, RankingService.newScoreId());
      }
    },
  );
}
