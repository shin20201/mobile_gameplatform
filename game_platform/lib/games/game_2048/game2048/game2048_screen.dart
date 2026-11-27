import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'demo/demo_screen.dart';
import 'game_controller.dart';
import 'logic/game_engine.dart';
import 'services/game_storage.dart';
import 'services/score_repository.dart';
import 'services/shake_detector.dart';
import 'ui/board_view.dart';
import 'ui/dice_dialog.dart';
import 'ui/review_screen.dart';
import 'ui/share_dialog.dart';
import 'ui/stats_dialog.dart';
import 'ui/tile_palette.dart';

/// 2048 게임 화면. 메인 앱에서 이 위젯 하나만 띄우면 된다.
///
/// 화면을 닫을 때(`Navigator.pop`) 이번 판의 점수(int)를 결과로 돌려준다.
class Game2048Screen extends StatefulWidget {
  Game2048Screen({
    super.key,
    this.userId = 'guest',
    this.playerName,
    ScoreRepository? scoreRepository,
    this.storage = const GameStorage(),
    this.shakeDetector,
  }) : scoreRepository = scoreRepository ?? _defaultRepository;

  /// 로그인한 사용자의 id. 저장 데이터를 사용자별로 분리하고 점수 제출에 쓰인다.
  final String userId;

  /// 점수 카드에 표시할 이름 (선택)
  final String? playerName;

  /// 점수를 서버로 올리는 통로. 지정하지 않으면 서버에 올리지 않는다.
  final ScoreRepository scoreRepository;
  final GameStorage storage;

  /// 주사위 흔들기 감지기. 지정하지 않으면 실제 가속도 센서를 쓴다 (테스트용 주입 지점).
  final ShakeDetector? shakeDetector;

  static final ScoreRepository _defaultRepository = InMemoryScoreRepository();

  @override
  State<Game2048Screen> createState() => _Game2048ScreenState();
}

class _Game2048ScreenState extends State<Game2048Screen> {
  late final GameController _controller;
  final _focusNode = FocusNode();
  Offset _drag = Offset.zero;
  bool _dragHandled = false;

  static const _dragThreshold = 30.0;

  @override
  void initState() {
    super.initState();
    _controller = GameController(
      userId: widget.userId,
      scoreRepository: widget.scoreRepository,
      storage: widget.storage,
    )..init();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_dragHandled) return;
    _drag += details.delta;
    if (max(_drag.dx.abs(), _drag.dy.abs()) < _dragThreshold) return;
    _dragHandled = true;
    if (_drag.dx.abs() > _drag.dy.abs()) {
      _controller.move(_drag.dx > 0 ? Direction.right : Direction.left);
    } else {
      _controller.move(_drag.dy > 0 ? Direction.down : Direction.up);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => Direction.up,
      LogicalKeyboardKey.arrowDown => Direction.down,
      LogicalKeyboardKey.arrowLeft => Direction.left,
      LogicalKeyboardKey.arrowRight => Direction.right,
      _ => null,
    };
    if (event.logicalKey == LogicalKeyboardKey.keyZ &&
        HardwareKeyboard.instance.isControlPressed) {
      _requestUndo();
      return KeyEventResult.handled;
    }
    if (direction == null) return KeyEventResult.ignored;
    _controller.move(direction);
    return KeyEventResult.handled;
  }

  /// 되돌리기. 쓰면 이 판은 묻지 않고 자동으로 아이템 사용판으로 집계된다.
  void _requestUndo() => _controller.undo();

  void _openDice() => showDiceDialog(
    context,
    controller: _controller,
    shakeDetector: widget.shakeDetector,
  );

  /// 이번 판(이동이 없으면 직전 판)을 수마다 되짚어 보는 분석 화면을 연다.
  Future<void> _openReview() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final record = await _controller.recordForReview();
    if (!mounted) return;
    if (record == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('분석할 기록이 아직 없어요. 먼저 몇 수 움직여 보세요.')),
      );
      return;
    }
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => ReviewScreen(record: record)),
    );
  }

  /// AI 가 스스로 한 판을 두는 데모. 내 판/최고점/랭킹과 완전히 분리되어 있다.
  void _openDemo() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const DemoScreen()));

  void _share() => showShareDialog(
    context,
    state: _controller.state,
    best: _controller.displayBest,
    playerName: widget.playerName,
    itemUsed: _controller.itemUsed,
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (navigator.canPop()) navigator.pop(_controller.state.score);
      },
      child: Scaffold(
        backgroundColor: TilePalette.background,
        appBar: AppBar(
          backgroundColor: TilePalette.background,
          foregroundColor: TilePalette.darkText,
          title: const Text(
            '2048',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          actions: [
            IconButton(
              tooltip: '통계',
              icon: const Icon(Icons.bar_chart),
              onPressed: () =>
                  showStatsDialog(context, controller: _controller),
            ),
            IconButton(
              tooltip: '플레이 분석',
              icon: const Icon(Icons.insights),
              onPressed: _openReview,
            ),
            IconButton(
              tooltip: '점수 카드 공유',
              icon: const Icon(Icons.share),
              onPressed: _share,
            ),
            IconButton(
              tooltip: '새 게임',
              icon: const Icon(Icons.refresh),
              onPressed: () => _controller.restart(),
            ),
          ],
        ),
        body: SafeArea(
          child: Focus(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: _onKey,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) {
                _drag = Offset.zero;
                _dragHandled = false;
              },
              onPanUpdate: _onPanUpdate,
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => _buildBody(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (!_controller.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    final state = _controller.state;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ScoreBox(label: '점수', value: state.score),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ScoreBox(
                      label: _controller.itemUsed ? '최고 점수 (아이템)' : '최고 점수',
                      value: _controller.displayBest,
                    ),
                  ),
                ],
              ),
              if (_controller.itemUsed) ...[
                const SizedBox(height: 8),
                const _ItemUsedBanner(),
              ],
              const SizedBox(height: 16),
              // 화면 높이가 모자라면 정사각형 보드가 남은 높이에 맞춰 줄어든다.
              Flexible(
                child: Stack(
                  children: [
                    BoardView(
                      state: state,
                      onTileTap: _controller.breakerMode
                          ? _controller.breakTile
                          : null,
                    ),
                    Positioned.fill(
                      child: _Overlay(
                        // 타일 브레이커를 고르는 중에는 막이 보드를 가리지 않는다.
                        visible:
                            (state.isOver || _controller.showWin) &&
                            !_controller.breakerMode,
                        child: state.isOver
                            ? _OverlayContent(
                                title: '게임 오버',
                                subtitle: _controller.itemUsed
                                    ? '아이템 사용판 · 따로 집계돼요'
                                    : null,
                                actions: [
                                  if (_controller.canUndo)
                                    FilledButton(
                                      onPressed: _requestUndo,
                                      child: const Text('되돌리기'),
                                    ),
                                  FilledButton(
                                    onPressed: _controller.restart,
                                    child: const Text('다시 시작'),
                                  ),
                                  OutlinedButton(
                                    onPressed: _openReview,
                                    child: const Text('플레이 분석'),
                                  ),
                                  OutlinedButton(
                                    onPressed: _share,
                                    child: const Text('점수 카드 공유'),
                                  ),
                                ],
                              )
                            : _OverlayContent(
                                title: '2048 달성!',
                                actions: [
                                  FilledButton(
                                    onPressed: _controller.dismissWin,
                                    child: const Text('계속하기'),
                                  ),
                                  OutlinedButton(
                                    onPressed: _controller.restart,
                                    child: const Text('새 게임'),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 아이템 버튼이 한 줄에 다 안 들어가는 좁은 화면에서는 줄바꿈한다.
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  _ItemButton(
                    icon: Icons.casino,
                    label: '오늘의 주사위',
                    badge: _controller.canRollToday ? '!' : null,
                    onPressed: _openDice,
                  ),
                  _ItemButton(
                    icon: Icons.gavel,
                    label: '타일 브레이커',
                    badge: _controller.tileBreakers > 0
                        ? '${_controller.tileBreakers}'
                        : null,
                    selected: _controller.breakerMode,
                    onPressed: _controller.tileBreakers > 0
                        ? _controller.toggleBreakerMode
                        : null,
                  ),
                  _ItemButton(
                    icon: Icons.undo,
                    label: '되돌리기',
                    badge: _controller.canUndo
                        ? '${_controller.undoDepth}'
                        : null,
                    onPressed: _controller.canUndo ? _requestUndo : null,
                  ),
                  _ItemButton(
                    icon: Icons.smart_toy,
                    label: 'AI 데모',
                    onPressed: _openDemo,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _controller.breakerMode
                    ? '부술 타일을 선택하세요 (다시 누르면 취소)'
                    : '스와이프 또는 방향키로 타일을 움직여 2048을 만드세요',
                textAlign: TextAlign.center,
                style: const TextStyle(color: TilePalette.darkText),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 아이템 버튼. 오른쪽 위에 배지(남은 개수 또는 새 알림)를 표시할 수 있다.
class _ItemButton extends StatelessWidget {
  const _ItemButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.badge,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final String? badge;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: badge != null,
      label: Text(badge ?? ''),
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: selected ? Colors.redAccent : TilePalette.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: TilePalette.board.withValues(alpha: 0.5),
          disabledForegroundColor: Colors.white70,
        ),
      ),
    );
  }
}

class _ScoreBox extends StatelessWidget {
  const _ScoreBox({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: TilePalette.board,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFFEEE4DA)),
          ),
          Text(
            '$value',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// 보드 위에 페이드로 나타나는 반투명 막.
class _Overlay extends StatelessWidget {
  const _Overlay({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 300),
        child: Container(
          decoration: BoxDecoration(
            color: TilePalette.background.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(10),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _OverlayContent extends StatelessWidget {
  const _OverlayContent({
    required this.title,
    required this.actions,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: TilePalette.darkText,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.redAccent,
            ),
          ),
        ],
        const SizedBox(height: 16),
        for (final a in actions)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: a),
      ],
    );
  }
}

/// 아이템을 쓴 판임을 알리는 띠.
class _ItemUsedBanner extends StatelessWidget {
  const _ItemUsedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        '아이템 사용판 · 통계와 기록이 일반판과 따로 집계돼요',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.redAccent,
        ),
      ),
    );
  }
}
