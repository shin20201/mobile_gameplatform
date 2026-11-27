import 'dart:math';

import 'package:flutter/material.dart';

import '../logic/ai_worker.dart';
import '../logic/game_analyzer.dart';
import '../logic/game_engine.dart' show Direction;
import '../models/game_record.dart';
import '../services/td_model_loader.dart';
import 'grade_style.dart';
import 'move_chart.dart';
import 'static_board.dart';
import 'tile_palette.dart';

/// 분석 함수. 테스트에서는 동기식 가짜로 바꿔 끼울 수 있다.
///
/// [depth] 는 내다보는 수다 (2 = 빠름, 3 = 정밀).
typedef AnalyzeFunction = Future<List<MoveAnalysis>> Function(
  List<MoveRecord> moves,
  int depth,
  void Function(double progress) onProgress,
);

Future<List<MoveAnalysis>> _defaultAnalyze(
  List<MoveRecord> moves,
  int depth,
  void Function(double) onProgress,
) async {
  // 앱에 포함된 Guei 모델을 작업자 Isolate 에 올려서 수마다 평가한다.
  final worker = await AiWorker.start(
    gueiModel: await TdModelLoader.loadGuei(),
  );
  try {
    return await GameAnalyzer.analyzeWithGuei(
      moves,
      worker,
      ply: depth,
      onProgress: onProgress,
    );
  } finally {
    worker.dispose();
  }
}

/// 게임이 끝난 뒤 수마다 "좋은 수였는지 아쉬웠는지" 되짚어 보는 화면.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.record,
    this.analyze = _defaultAnalyze,
  });

  final GameRecord record;
  final AnalyzeFunction analyze;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  /// 내다보는 수: 2 = 빠른 분석, 3 = 정밀 분석
  int _depth = 2;

  /// 분석에 실패했을 때 사용자에게 보여줄 안내 (예: 모델 파일을 읽지 못함)
  String? _error;
  List<MoveAnalysis>? _analyses;
  GameSummary? _summary;
  double _progress = 0;
  int _selected = 0;
  int _run = 0; // 분석을 다시 시작했을 때 이전 결과를 버리기 위한 번호
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _startAnalysis();
  }

  Future<void> _startAnalysis() async {
    final run = ++_run;
    setState(() {
      _analyses = null;
      _error = null;
      _progress = 0;
    });
    List<MoveAnalysis> result;
    try {
      result = await widget.analyze(widget.record.moves, _depth, (p) {
        if (mounted && run == _run) setState(() => _progress = p);
      });
    } on Object catch (e) {
      if (!mounted || run != _run) return;
      // 분석은 Guei 모델 하나로만 한다. 읽지 못하면 다른 엔진으로 대체하지 않고 알려 준다.
      setState(() => _error = '분석 모델(Guei)을 쓸 수 없어요: $e');
      return;
    }
    if (!mounted || run != _run) return;
    final firstError = result.indexWhere((a) => a.grade.isError);
    setState(() {
      _analyses = result;
      _summary = GameAnalyzer.summarize(result);
      _selected = firstError >= 0 ? firstError : 0;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(int index) {
    final items = _analyses;
    if (items == null) return;
    setState(() => _selected = index.clamp(0, items.length - 1));
  }

  void _jumpToError(int step) {
    final items = _analyses!;
    var i = _selected + step;
    while (i >= 0 && i < items.length) {
      if (items[i].grade.isError) {
        _select(i);
        return;
      }
      i += step;
    }
  }

  void _selectFromList(int index) {
    _select(index);
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TilePalette.background,
      appBar: AppBar(
        backgroundColor: TilePalette.background,
        foregroundColor: TilePalette.darkText,
        title: const Text(
          '플레이 분석',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: _error != null
            ? _buildError()
            : _analyses == null
            ? _buildLoading()
            : _buildReview(),
      ),
    );
  }

  /// 분석 모델을 읽지 못했을 때. 다른 엔진으로 대신하지 않고 이유와 다시 시도 버튼을 보여준다.
  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: TilePalette.darkText),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _startAnalysis, child: const Text('다시 시도')),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.record.moves.length}수를 분석하고 있어요',
              style: const TextStyle(fontSize: 16, color: TilePalette.darkText),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _progress == 0 ? null : _progress,
              color: TilePalette.accent,
              backgroundColor: TilePalette.board.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 8),
            Text(
              '${(_progress * 100).round()}%',
              style: const TextStyle(color: TilePalette.darkText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReview() {
    final items = _analyses!;
    final summary = _summary!;
    if (items.isEmpty) {
      return const Center(child: Text('분석할 수가 없어요.'));
    }
    final current = items[_selected];
    final errors = items.where((a) => a.grade.isError).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _SummaryCard(
              summary: summary,
              record: widget.record,
              depth: _depth,
              onDepthChanged: (d) {
                if (d == _depth) return;
                _depth = d;
                _startAnalysis();
              },
            ),
            const SizedBox(height: 12),
            const _SectionTitle('수별 손해 (막대가 높을수록 아쉬운 수)'),
            MoveChart(items: items, selected: _selected, onSelect: _select),
            const SizedBox(height: 4),
            const _Legend(),
            const SizedBox(height: 12),
            _Navigator(
              index: _selected,
              count: items.length,
              onPrev: () => _select(_selected - 1),
              onNext: () => _select(_selected + 1),
              onPrevError: errors.isEmpty ? null : () => _jumpToError(-1),
              onNextError: errors.isEmpty ? null : () => _jumpToError(1),
            ),
            const SizedBox(height: 8),
            _MoveDetail(analysis: current),
            const SizedBox(height: 16),
            _SectionTitle('되짚어 볼 수 (${errors.length})'),
            if (errors.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '아쉬운 수가 하나도 없어요. 아주 깔끔한 판이었어요!',
                  style: TextStyle(color: TilePalette.darkText),
                ),
              )
            else
              for (final a in errors)
                _ErrorTile(
                  analysis: a,
                  selected: a.index == _selected,
                  onTap: () => _selectFromList(a.index),
                ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: TilePalette.darkText,
      ),
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.record,
    required this.depth,
    required this.onDepthChanged,
  });

  final GameSummary summary;
  final GameRecord record;
  final int depth;
  final ValueChanged<int> onDepthChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TilePalette.board.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                summary.accuracy.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 44,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  color: TilePalette.darkText,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 4),
                child: Text(
                  '% 정확도',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: TilePalette.darkText,
                  ),
                ),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${summary.analysedMoves}수',
                    style: const TextStyle(color: TilePalette.darkText),
                  ),
                  Text(
                    '${record.finalScore}점${record.finished ? '' : ' (진행 중)'}',
                    style: const TextStyle(color: TilePalette.darkText),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final g in MoveGrade.values)
                _GradeChip(grade: g, count: summary.counts[g] ?? 0),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            '분석 엔진: Guei 모델 (낙관적 TD+TC로 학습한 8패턴 네트워크)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: TilePalette.darkText,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 2, label: Text('빠른 분석 (2수 앞)')),
              ButtonSegment(value: 3, label: Text('정밀 분석 (3수 앞)')),
            ],
            selected: {depth},
            onSelectionChanged: (s) => onDepthChanged(s.first),
          ),
        ],
      ),
    );
  }
}

/// 등급 칩: 아이콘 + 라벨 + 개수. 색만으로 구분하지 않는다.
class _GradeChip extends StatelessWidget {
  const _GradeChip({required this.grade, required this.count});

  final MoveGrade grade;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: TilePalette.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: grade.color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(grade.icon, size: 14, color: grade.color),
          const SizedBox(width: 4),
          Text(
            '${grade.label} $count',
            style: const TextStyle(fontSize: 12, color: TilePalette.darkText),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: [
        for (final g in MoveGrade.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: g.color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                g.label,
                style: const TextStyle(
                  fontSize: 11,
                  color: TilePalette.darkText,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Navigator extends StatelessWidget {
  const _Navigator({
    required this.index,
    required this.count,
    required this.onPrev,
    required this.onNext,
    required this.onPrevError,
    required this.onNextError,
  });

  final int index;
  final int count;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback? onPrevError;
  final VoidCallback? onNextError;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '이전 아쉬운 수',
              onPressed: onPrevError,
              icon: const Icon(Icons.skip_previous),
            ),
            IconButton(
              tooltip: '이전 수',
              onPressed: index > 0 ? onPrev : null,
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
        Text(
          '${index + 1} / $count 번째 수',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: TilePalette.darkText,
          ),
        ),
        Row(
          children: [
            IconButton(
              tooltip: '다음 수',
              onPressed: index < count - 1 ? onNext : null,
              icon: const Icon(Icons.chevron_right),
            ),
            IconButton(
              tooltip: '다음 아쉬운 수',
              onPressed: onNextError,
              icon: const Icon(Icons.skip_next),
            ),
          ],
        ),
      ],
    );
  }
}

/// 선택한 수의 상세: 직전 보드, 방향별 평가, 설명.
class _MoveDetail extends StatelessWidget {
  const _MoveDetail({required this.analysis});

  final MoveAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final a = analysis;
    final reasons = GameAnalyzer.explain(a);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TilePalette.board.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(a.grade.icon, color: a.grade.color),
              const SizedBox(width: 6),
              Text(
                a.grade.label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: a.grade.color,
                ),
              ),
              const Spacer(),
              Text(
                '점수 ${a.record.score}',
                style: const TextStyle(color: TilePalette.darkText),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: StaticBoardView(cells: a.record.board),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              '이 수를 두기 직전의 보드',
              style: TextStyle(fontSize: 11, color: TilePalette.darkText),
            ),
          ),
          const SizedBox(height: 10),
          _DirectionRow(analysis: a),
          const SizedBox(height: 10),
          for (final r in reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2, right: 6),
                    child: Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: TilePalette.accent,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      r,
                      style: const TextStyle(color: TilePalette.darkText),
                    ),
                  ),
                ],
              ),
            ),
          if (!a.isForced && a.lossRatio > 0)
            Text(
              '추천 수 대비 손해 ${(a.lossRatio * 100).toStringAsFixed(1)}%',
              style: const TextStyle(fontSize: 12, color: TilePalette.accent),
            ),
        ],
      ),
    );
  }
}

/// 네 방향의 평가를 나란히 보여준다. 내가 고른 방향과 추천 방향에 표식을 단다.
class _DirectionRow extends StatelessWidget {
  const _DirectionRow({required this.analysis});

  final MoveAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final a = analysis;
    final legal = a.values.whereType<double>().toList();
    final maxV = legal.isEmpty ? 1.0 : legal.reduce(max);
    final minV = legal.isEmpty ? 0.0 : legal.reduce(min);
    final spread = maxV - minV;

    return Row(
      children: [
        for (final d in Direction.values)
          Expanded(
            child: _DirectionCell(
              direction: d,
              // 같은 값이면 모두 가득 찬 막대, 아니면 최소~최대 사이 상대 위치
              fraction: a.values[d.index] == null
                  ? 0
                  : spread < maxV * 1e-6
                  ? 1
                  : 0.15 + 0.85 * (a.values[d.index]! - minV) / spread,
              legal: a.values[d.index] != null,
              isPlayed: d == a.played,
              isBest: d == a.best,
              playedGrade: a.grade,
            ),
          ),
      ],
    );
  }
}

class _DirectionCell extends StatelessWidget {
  const _DirectionCell({
    required this.direction,
    required this.fraction,
    required this.legal,
    required this.isPlayed,
    required this.isBest,
    required this.playedGrade,
  });

  final Direction direction;
  final double fraction;
  final bool legal;
  final bool isPlayed;
  final bool isBest;
  final MoveGrade playedGrade;

  @override
  Widget build(BuildContext context) {
    final ink = legal
        ? TilePalette.darkText
        : TilePalette.darkText.withValues(alpha: 0.35);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: TilePalette.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isPlayed ? playedGrade.color : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Icon(direction.icon, color: ink),
          const SizedBox(height: 2),
          Text(direction.label, style: TextStyle(fontSize: 11, color: ink)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              color: isBest ? MoveGrade.best.color : TilePalette.accent,
              backgroundColor: TilePalette.board.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 6),
          // 표식은 색이 아니라 글자로도 알 수 있게 한다.
          SizedBox(
            height: 28,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                if (isPlayed)
                  const Text(
                    '내 선택',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: TilePalette.darkText,
                    ),
                  ),
                if (isBest)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.star, size: 11, color: MoveGrade.best.color),
                      Text(
                        '추천',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: MoveGrade.best.color,
                        ),
                      ),
                    ],
                  ),
                if (!legal)
                  Text('불가', style: TextStyle(fontSize: 10, color: ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorTile extends StatelessWidget {
  const _ErrorTile({
    required this.analysis,
    required this.selected,
    required this.onTap,
  });

  final MoveAnalysis analysis;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = analysis;
    return Material(
      color: selected
          ? TilePalette.board.withValues(alpha: 0.35)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: ListTile(
        dense: true,
        onTap: onTap,
        leading: Icon(a.grade.icon, color: a.grade.color),
        title: Text(
          '${a.index + 1}번째 수 · ${a.grade.label}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: TilePalette.darkText,
          ),
        ),
        subtitle: Text(
          '내 선택 ${a.played.label}  →  추천 ${a.best.label}',
          style: const TextStyle(color: TilePalette.darkText),
        ),
        trailing: Text(
          '-${(a.lossRatio * 100).toStringAsFixed(1)}%',
          style: TextStyle(fontWeight: FontWeight.w700, color: a.grade.color),
        ),
      ),
    );
  }
}
