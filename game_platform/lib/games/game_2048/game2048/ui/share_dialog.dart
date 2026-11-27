import 'package:flutter/material.dart';

import '../models/game_state.dart';
import '../services/share_service.dart';
import 'score_card.dart';

/// 점수 카드를 미리 보여주고, 이미지로 캡처해 공유하는 다이얼로그.
Future<void> showShareDialog(
  BuildContext context, {
  required GameState state,
  required int best,
  String? playerName,
  bool itemUsed = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ShareDialog(
      state: state,
      best: best,
      playerName: playerName,
      itemUsed: itemUsed,
    ),
  );
}

class ShareDialog extends StatefulWidget {
  const ShareDialog({
    super.key,
    required this.state,
    required this.best,
    this.playerName,
    this.itemUsed = false,
    this.service = const ShareService(),
  });

  final GameState state;
  final int best;
  final String? playerName;
  final bool itemUsed;
  final ShareService service;

  @override
  State<ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<ShareDialog> {
  final _cardKey = GlobalKey();
  final _date = DateTime.now();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final png = await widget.service.capturePng(_cardKey);
      await widget.service.shareImage(
        png,
        text:
            '2048에서 ${widget.state.score}점을 달성했어요! '
            '(최고 타일 ${widget.state.maxTile}'
            '${widget.itemUsed ? ', 아이템 사용판' : ''})',
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('공유에 실패했어요: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: _cardKey,
              child: ScoreCard(
                state: widget.state,
                best: widget.best,
                date: _date,
                playerName: widget.playerName,
                itemUsed: widget.itemUsed,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('닫기'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _busy ? null : _share,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.share),
                  label: const Text('공유하기'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
