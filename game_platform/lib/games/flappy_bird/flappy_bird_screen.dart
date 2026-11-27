import 'package:flutter/material.dart';

import 'flappy_bird/flappy_bird.dart';

class FlappyBirdScreen extends StatelessWidget {
  const FlappyBirdScreen({
    super.key,
    this.userId,
    this.accountBestScore = 0,
  });

  final String? userId;
  final int accountBestScore;

  @override
  Widget build(BuildContext context) => FlappyBirdGame(
    key: ValueKey(userId),
    userId: userId,
    accountBestScore: accountBestScore,
  );
}
