import 'package:flutter/material.dart';

import '../game_cover.dart';

class FlappyBirdScreen extends StatelessWidget {
  const FlappyBirdScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Flappy Bird')),
      body: const UpcomingGameBody(
        assetName: 'flappy_bird',
        title: 'Flappy Bird',
      ),
    );
  }
}
