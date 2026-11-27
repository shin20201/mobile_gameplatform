import 'dart:math';

import 'package:flutter/material.dart';

import '../logic/game_analyzer.dart' show MoveGrade;
import '../logic/game_engine.dart' show Direction;
import '../ui/board_view.dart';
import '../ui/grade_style.dart';
import '../ui/tile_palette.dart';
import 'demo_controller.dart';

/// expectimax AI 가 한 판을 끝까지 스스로 두는 데모 화면.
///
/// 사용자의 저장된 판, 최고 점수, 점수 서버와 완전히 분리되어 있다.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key, this.controller, this.autoStart = true});

  /// 테스트에서 속도/난수를 고정한 컨트롤러를 넣을 수 있다.
  final DemoController? controller;

  /// 열자마자 자동으로 시작할지
  final bool autoStart;

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  late final DemoController _demo;
  late final bool _ownsController;
  bool _announced2048 = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _demo = widget.controller ?? DemoController();
    _demo.addListener(_onChange);
    if (widget.autoStart) _demo.start();
  }

  /// 2048 을 처음 만들면 한 번만 알려준다. 데모는 멈추지 않고 계속 진행한다.
  void _onChange() {
    if (_demo.reached2048 && !_announced2048) {
      _announced2048 = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('AI 가 ${_demo.moves}번째 수에 2048 을 만들었어요!'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
    if (_demo.moves == 0) _announced2048 = false;
  }

  @override
  void dispose() {
    _demo.removeListener(_onChange);
    if (_ownsController) _demo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TilePalette.background,
      appBar: AppBar(
        backgroundColor: TilePalette.background,
        foregroundColor: TilePalette.darkText,
        title: const Text(
          'AI 데모 · Expectimax',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _demo,
          builder: (context, _) => _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final state = _demo.state;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: _StatBox(label: '점수', value: '${state.score}'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatBox(label: '수', value: '${_demo.moves}'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatBox(label: '최대 타일', value: '${state.maxTile}'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Stack(
              children: [
                BoardView(state: state),
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !_demo.isOver,
                    child: AnimatedOpacity(
                      opacity: _demo.isOver ? 1 : 0,
                      duration: const Duration(milliseconds: 300),
                      child: Container(
                        decoration: BoxDecoration(
                          color: TilePalette.background.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'AI 플레이 종료',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: TilePalette.darkText,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_demo.moves}수 · ${state.score}점 · 최대 ${state.maxTile}',
                              style: const TextStyle(
                                color: TilePalette.darkText,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () {
                                _demo.restart();
                                _demo.start();
                              },
                              icon: const Icon(Icons.replay),
                              label: const Text('다시 보기'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_demo.error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: MoveGrade.blunder.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: MoveGrade.blunder.color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _demo.error!,
                        style: const TextStyle(color: TilePalette.darkText),
                      ),
                    ),
                  ],
                ),
              ),
            _ThinkingPanel(demo: _demo),
            const SizedBox(height: 12),
            _Controls(demo: _demo),
          ],
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.value});

  final String label;
  final String value;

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
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// AI 가 지금 무엇을 보고 어떻게 판단했는지: 방향별 기댓값과 선택.
class _ThinkingPanel extends StatelessWidget {
  const _ThinkingPanel({required this.demo});

  final DemoController demo;

  @override
  Widget build(BuildContext context) {
    final values = demo.lastValues;
    final legal = values?.whereType<double>().toList() ?? const <double>[];
    final maxV = legal.isEmpty ? 1.0 : legal.reduce(max);
    final minV = legal.isEmpty ? 0.0 : legal.reduce(min);
    final spread = maxV - minV;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TilePalette.board.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology,
                size: 18,
                color: TilePalette.darkText,
              ),
              const SizedBox(width: 6),
              const Text(
                'AI 의 판단',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: TilePalette.darkText,
                ),
              ),
              const SizedBox(width: 8),
              // 좁은 화면에서는 줄어들도록 Expanded 로 감싼다.
              Expanded(
                child: Text(
                  values == null
                      ? '대기 중'
                      : '깊이 ${demo.lastDepth} · ${demo.thinkMs.toStringAsFixed(1)}ms/수',
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: TilePalette.darkText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final d in Direction.values)
                Expanded(
                  child: _ValueCell(
                    direction: d,
                    legal: values != null && values[d.index] != null,
                    chosen: demo.lastChoice == d,
                    fraction: values == null || values[d.index] == null
                        ? 0
                        : spread < maxV * 1e-6
                        ? 1
                        : 0.15 + 0.85 * (values[d.index]! - minV) / spread,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '막대: 각 방향으로 움직였을 때 새 타일이 나올 모든 경우까지 내다본 기댓값',
            style: TextStyle(fontSize: 11, color: TilePalette.darkText),
          ),
        ],
      ),
    );
  }
}

class _ValueCell extends StatelessWidget {
  const _ValueCell({
    required this.direction,
    required this.legal,
    required this.chosen,
    required this.fraction,
  });

  final Direction direction;
  final bool legal;
  final bool chosen;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final ink = legal
        ? TilePalette.darkText
        : TilePalette.darkText.withValues(alpha: 0.35);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: TilePalette.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: chosen ? MoveGrade.best.color : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Icon(direction.icon, color: ink),
          Text(direction.label, style: TextStyle(fontSize: 11, color: ink)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              color: chosen ? MoveGrade.best.color : TilePalette.accent,
              backgroundColor: TilePalette.board.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 14,
            // 선택 표식은 색뿐 아니라 글자로도 알 수 있게 한다.
            child: chosen
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.star, size: 11, color: MoveGrade.best.color),
                      Text(
                        '선택',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: MoveGrade.best.color,
                        ),
                      ),
                    ],
                  )
                : (!legal
                      ? Text('불가', style: TextStyle(fontSize: 10, color: ink))
                      : null),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.demo});

  final DemoController demo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: demo.isOver ? null : demo.toggle,
                icon: Icon(demo.running ? Icons.pause : Icons.play_arrow),
                label: Text(demo.running ? '일시정지' : '재생'),
                style: FilledButton.styleFrom(
                  backgroundColor: TilePalette.accent,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: '한 수만 진행',
              onPressed: demo.running || demo.isOver ? null : demo.step,
              icon: const Icon(Icons.skip_next),
            ),
            const SizedBox(width: 4),
            IconButton.outlined(
              tooltip: '처음부터 다시',
              onPressed: () {
                final wasRunning = demo.running;
                demo.restart();
                if (wasRunning) demo.start();
              },
              icon: const Icon(Icons.replay),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const _Label('재생 속도'),
        SegmentedButton<DemoSpeed>(
          showSelectedIcon: false,
          segments: [
            for (final s in DemoSpeed.values)
              ButtonSegment(value: s, label: Text(s.label)),
          ],
          selected: {demo.speed},
          onSelectionChanged: (s) => demo.setSpeed(s.first),
        ),
        const SizedBox(height: 12),
        const _Label('AI'),
        const Text(
          DemoController.aiLabel,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: TilePalette.darkText,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          DemoController.aiDescription,
          style: TextStyle(fontSize: 11, color: TilePalette.darkText),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: TilePalette.darkText,
      ),
    ),
  );
}
