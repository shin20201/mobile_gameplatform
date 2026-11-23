import 'package:flutter/material.dart';

import '../game_cover.dart';

class Game1024Screen extends StatelessWidget {
  const Game1024Screen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('1024')),
      body: const UpcomingGameBody(assetName: 'game_1024', title: '1024'),
    );
  }
}
