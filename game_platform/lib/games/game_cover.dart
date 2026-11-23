import 'package:flutter/material.dart';

class GameCover extends StatelessWidget {
  const GameCover({super.key, required this.assetName});

  final String assetName;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Image.asset(
        'assets/game_icons/$assetName.webp',
        width: 240,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }
}

class UpcomingGameBody extends StatelessWidget {
  const UpcomingGameBody({
    super.key,
    required this.assetName,
    required this.title,
  });

  final String assetName;
  final String title;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GameCover(assetName: assetName),
              const SizedBox(height: 20),
              Text(
                '$title 게임 준비 중',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
