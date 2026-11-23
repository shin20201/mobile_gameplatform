import 'package:flutter/material.dart';

import '../game_cover.dart';

class ChessScreen extends StatelessWidget {
  const ChessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chess')),
      body: const UpcomingGameBody(assetName: 'chess', title: 'Chess'),
    );
  }
}
