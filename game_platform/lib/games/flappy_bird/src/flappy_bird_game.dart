import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/ranking_service.dart';
import 'game_config.dart';
import 'game_painter.dart';
import 'game_world.dart';

/// Flappy Bird 게임 화면. 통합 앱에서는 이 위젯 하나만 띄우면 됩니다.
///
/// ```dart
/// Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FlappyBirdGame()));
/// ```
class FlappyBirdGame extends StatefulWidget {
  const FlappyBirdGame({
    super.key,
    this.onExit,
    this.userId,
    this.accountBestScore = 0,
  });

  final String? userId;
  final int accountBestScore;

  /// 뒤로가기 버튼을 눌렀을 때 호출. 지정하지 않으면 Navigator.pop()으로 이전 화면에 돌아감.
  /// 돌아갈 화면이 없고 onExit도 없으면 뒤로가기 버튼을 숨김.
  final VoidCallback? onExit;

  @override
  State<FlappyBirdGame> createState() => _FlappyBirdGameState();
}

class _FlappyBirdGameState extends State<FlappyBirdGame> with SingleTickerProviderStateMixin {
  String get _bestScoreKey {
    final userId = widget.userId;
    return userId == null
        ? 'flappy_bird.best_score.guest'
        : 'flappy_bird.best_score.user.$userId';
  }

  late final Ticker _ticker;
  GameWorld? _world;
  Duration _lastTick = Duration.zero;

  /// 캔버스만 다시 그리게 하는 신호. 매 프레임 setState로
  /// 위젯 트리 전체를 다시 만들지 않기 위해 사용.
  final _frame = ValueNotifier<int>(0);

  late int _bestScore;
  String? _scoreId;
  bool _saving = false;
  bool _saved = false;
  bool _saveFailed = false;
  int _shownScore = -1;
  GamePhase? _shownPhase;
  bool _shownCanRestart = false;

  @override
  void initState() {
    super.initState();
    _bestScore = widget.accountBestScore;
    // 이 게임은 세로 화면 전용. 화면을 나갈 때 dispose에서 원래대로 되돌림
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _ticker = createTicker(_onTick)..start();
    _loadBestScore();
  }

  Future<void> _loadBestScore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _bestScore = max(_bestScore, prefs.getInt(_bestScoreKey) ?? 0));
  }

  Future<void> _saveBestScore(int score) async {
    if (score <= _bestScore) return;
    setState(() => _bestScore = score);
    final prefs = await SharedPreferences.getInstance();
    final key = _bestScoreKey;
    if (score > (prefs.getInt(key) ?? 0)) {
      await prefs.setInt(key, score);
    }
  }

  void _onGameOver(int score) {
    _saveBestScore(score);
    _scoreId = RankingService.newScoreId();
    _saving = _saved = _saveFailed = false;
    _saveResult();
  }

  Future<void> _saveResult() async {
    final scoreId = _scoreId;
    if (scoreId == null || _saving || _saved) return;
    final score = _world!.score;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    var saved = false;
    try {
      await RankingService.saveScore(
        game: 'flappy_bird',
        score: score,
        scoreId: scoreId,
      );
      saved = true;
    } catch (_) {
      // The game-over screen lets the player retry this round.
    } finally {
      if (mounted && _scoreId == scoreId) {
        setState(() {
          _saving = false;
          _saved = saved;
          _saveFailed = !saved;
        });
      }
    }
  }

  /// 게임 루프: 화면 주사율(보통 60/120Hz)마다 호출됨
  void _onTick(Duration elapsed) {
    final world = _world;
    if (world == null) return;

    // 프레임 간 시간(초). 앱이 잠깐 멈췄다 돌아와도 새가 순간이동하지 않게 상한을 둠
    final dt = min((elapsed - _lastTick).inMicroseconds / 1e6, 1 / 30);
    _lastTick = elapsed;

    world.update(dt);
    _frame.value++;

    // 점수/상태가 바뀐 경우에만 HUD(위젯) 갱신
    if (world.score != _shownScore || world.phase != _shownPhase || world.canRestart != _shownCanRestart) {
      setState(() {
        _shownScore = world.score;
        _shownPhase = world.phase;
        _shownCanRestart = world.canRestart;
      });
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([]);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _exit() {
    if (widget.onExit != null) {
      widget.onExit!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 화면 비율에 맞춰 가상 월드 폭 계산 (높이는 800 고정)
          final worldWidth = constraints.maxWidth * GameConfig.worldHeight / constraints.maxHeight;
          final world = _world ??= GameWorld(width: worldWidth)..onGameOver = _onGameOver;
          world.width = worldWidth;

          final canExit = widget.onExit != null || Navigator.of(context).canPop();

          return Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) {
                  if (world.phase == GamePhase.gameOver && world.canRestart) {
                    _scoreId = null;
                  }
                  world.tap();
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: GamePainter(world, repaint: _frame)),
                    _buildHud(world),
                  ],
                ),
              ),
              if (world.phase == GamePhase.gameOver)
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _saveFailed
                          ? FilledButton(
                              onPressed: _saveResult,
                              child: const Text('기록 저장 다시 시도'),
                            )
                          : _OutlinedText(
                              _saving ? '기록 저장 중…' : '기록이 저장되었습니다.',
                              size: 18,
                            ),
                    ),
                  ),
                ),
              // 게임 탭 영역 위에 따로 올려서, 버튼을 눌러도 새가 점프하지 않게 함
              if (canExit && world.phase != GamePhase.playing)
                SafeArea(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: IconButton(
                      onPressed: _exit,
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 32),
                      tooltip: '게임 목록으로',
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHud(GameWorld world) {
    return SafeArea(
      child: switch (world.phase) {
        GamePhase.ready => const _ReadyOverlay(),
        GamePhase.playing => Align(
          alignment: const Alignment(0, -0.8),
          child: _OutlinedText('${world.score}', size: 64),
        ),
        GamePhase.gameOver => _GameOverOverlay(score: world.score, best: _bestScore, canRestart: world.canRestart),
      },
    );
  }
}

class _ReadyOverlay extends StatelessWidget {
  const _ReadyOverlay();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Spacer(flex: 2),
        _OutlinedText('Flappy Bird', size: 48),
        Spacer(flex: 3),
        _OutlinedText('화면을 탭해서 시작', size: 22),
        SizedBox(height: 8),
        _OutlinedText('탭할 때마다 위로 날아올라요', size: 16),
        Spacer(flex: 2),
      ],
    );
  }
}

class _GameOverOverlay extends StatelessWidget {
  const _GameOverOverlay({required this.score, required this.best, required this.canRestart});

  final int score;
  final int best;
  final bool canRestart;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _OutlinedText('GAME OVER', size: 44),
          const SizedBox(height: 24),
          Container(
            width: 220,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF6B4F3A), width: 4),
            ),
            child: Column(children: [_scoreRow('점수', score), const SizedBox(height: 12), _scoreRow('최고', best)]),
          ),
          const SizedBox(height: 28),
          AnimatedOpacity(
            opacity: canRestart ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: const _OutlinedText('탭해서 다시 하기', size: 22),
          ),
        ],
      ),
    );
  }

  Widget _scoreRow(String label, int value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 16, color: Color(0xFF8D6E63), fontWeight: FontWeight.bold),
        ),
        Text(
          '$value',
          style: const TextStyle(fontSize: 36, color: Color(0xFF4E342E), fontWeight: FontWeight.w900),
        ),
      ],
    );
  }
}

/// 배경 위에서도 잘 보이도록 검은 테두리가 있는 흰 글씨
class _OutlinedText extends StatelessWidget {
  const _OutlinedText(this.text, {required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = size / 8
              ..color = Colors.black87,
          ),
        ),
        Text(
          text,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: Colors.white),
        ),
      ],
    );
  }
}
