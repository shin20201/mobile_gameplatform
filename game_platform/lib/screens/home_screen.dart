import 'package:flutter/material.dart';

import '../games/aim_boost/aim_boost_screen.dart';
import '../games/chess/chess_screen.dart';
import '../games/flappy_bird/flappy_bird_screen.dart';
import '../games/game_2048/game2048/game2048.dart';
import '../games/game_2048/game2048_firebase_score_repository.dart';
import '../services/auth_service.dart';
import '../services/ranking_service.dart';
import 'profile_screen.dart';
import 'ranking_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _cream = Color(0xFFFFF0DF);
  static const _ink = Color(0xFF422C29);
  static const _peach = Color(0xFFFFD5BE);
  static const _spacing = 12.0;

  int _selectedIndex = 0;
  late final _game2048Scores = FirebaseScoreRepository2048();
  late Stream<Map<String, int>> _bestScores =
      RankingService.watchMyBestScores();

  Widget _gameCard({
    required String title,
    required String imageName,
    required String recordLabel,
    required String record,
    required Widget screen,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 3,
      shadowColor: const Color(0x55A66C49),
      color: const Color(0xFFFFF5E8),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<Object?>(builder: (context) => screen),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 320 / 205,
              child: Ink.image(
                image: AssetImage('assets/game_icons/$imageName'),
                fit: BoxFit.cover,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 12),
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: _peach,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            recordLabel,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            record,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gamePage(Map<String, int> best, bool loading, Object? error) {
    final failed = error != null;
    final name = AuthService.auth.currentUser?.displayName ?? 'Player';

    String score(String game) {
      if (failed) return '조회 실패';
      if (loading) return '…';
      return best[game]?.toString() ?? '—';
    }

    return ColoredBox(
      color: _cream,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '안녕하세요, $name님!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.circle, size: 8, color: Color(0xFFF4A788)),
                        SizedBox(width: 6),
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: Color(0xFFE7AC46),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.circle, size: 8, color: Color(0xFF91BCA5)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (failed)
                    Column(
                      children: [
                        Text(
                          RankingService.readErrorMessage(error),
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _bestScores = RankingService.watchMyBestScores();
                          }),
                          child: const Text('다시 시도'),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cardWidth = (constraints.maxWidth - _spacing) / 2;
                      return Wrap(
                        spacing: _spacing,
                        runSpacing: _spacing,
                        children:
                            [
                                  _gameCard(
                                    title: 'Aim Boost',
                                    imageName: 'aim_boost.webp',
                                    recordLabel: '최고 점수',
                                    record: score('aim_boost'),
                                    screen: const AimBoostScreen(),
                                  ),
                                  _gameCard(
                                    title: '2048',
                                    imageName: 'game_2048.png',
                                    recordLabel: '최고 점수',
                                    record: score('game_2048'),
                                    screen: Game2048Screen(
                                      userId: AuthService.auth.currentUser?.uid ?? 'guest',
                                      playerName: AuthService.auth.currentUser?.displayName,
                                      scoreRepository: AuthService.auth.currentUser == null
                                          ? null
                                          : _game2048Scores,
                                    ),
                                  ),
                                  _gameCard(
                                    title: 'Flappy Bird',
                                    imageName: 'flappy_bird.webp',
                                    recordLabel: '최고 점수',
                                    record: score('flappy_bird'),
                                    screen: FlappyBirdScreen(
                                      userId: AuthService.auth.currentUser?.uid,
                                      accountBestScore: best['flappy_bird'] ?? 0,
                                    ),
                                  ),
                                  _gameCard(
                                    title: 'Chess',
                                    imageName: 'chess.webp',
                                    recordLabel: 'AI 승리',
                                    record: score(RankingService.chessGameId),
                                    screen: const ChessScreen(),
                                  ),
                                ]
                                .map(
                                  (card) =>
                                      SizedBox(width: cardWidth, child: card),
                                )
                                .toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _selectedIndex == 0 ? _cream : null,
      body: SafeArea(
        child: StreamBuilder<Map<String, int>>(
          stream: _bestScores,
          builder: (context, snapshot) {
            final best = snapshot.data ?? <String, int>{};
            final loading = snapshot.connectionState == ConnectionState.waiting;
            return IndexedStack(
              index: _selectedIndex,
              children: [
                _gamePage(best, loading, snapshot.error),
                const RankingScreen(),
                ProfileScreen(
                  bestScores: best,
                  loading: loading,
                  loadFailed: snapshot.hasError,
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: Material(
        color: const Color(0xFFFFF5E8),
        elevation: 4,
        shadowColor: const Color(0x44A66C49),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Row(
                  children: [
                    _navButton(0, '게임', Icons.sports_esports),
                    _navButton(1, '랭킹', Icons.emoji_events),
                    _navButton(2, 'MY', Icons.person),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navButton(int index, String label, IconData icon) {
    final selected = _selectedIndex == index;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Semantics(
          selected: selected,
          child: TextButton(
            onPressed: () => setState(() => _selectedIndex = index),
            style: TextButton.styleFrom(
              foregroundColor: _ink,
              backgroundColor: selected ? _peach : Colors.transparent,
              padding: const EdgeInsets.symmetric(vertical: 7),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 23,
                  color: selected
                      ? const Color(0xFFA95136)
                      : const Color(0xFF795F94),
                ),
                const SizedBox(height: 2),
                Text(label, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
