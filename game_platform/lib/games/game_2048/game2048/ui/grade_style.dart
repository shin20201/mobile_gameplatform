import 'package:flutter/material.dart';

import '../logic/game_analyzer.dart';
import '../logic/game_engine.dart' show Direction;

/// 등급별 표시: 색에만 의존하지 않도록 아이콘과 라벨을 항상 함께 쓴다.
extension MoveGradeStyle on MoveGrade {
  IconData get icon => switch (this) {
    MoveGrade.best => Icons.star,
    MoveGrade.good => Icons.thumb_up,
    MoveGrade.okay => Icons.check,
    MoveGrade.inaccuracy => Icons.help_outline,
    MoveGrade.mistake => Icons.error_outline,
    MoveGrade.blunder => Icons.dangerous_outlined,
  };

  /// 좋은 수는 차분한 초록/회색, 나쁜 수일수록 따뜻하고 진한 색.
  /// (밝은 배경에서 막대/아이콘으로 구분되도록 명도를 나눴다.)
  Color get color => switch (this) {
    MoveGrade.best => const Color(0xFF2E7D4F),
    MoveGrade.good => const Color(0xFF5A9E6F),
    MoveGrade.okay => const Color(0xFF9A9288),
    MoveGrade.inaccuracy => const Color(0xFFD99A00),
    MoveGrade.mistake => const Color(0xFFE0662C),
    MoveGrade.blunder => const Color(0xFFB3261E),
  };
}

extension DirectionStyle on Direction {
  IconData get icon => switch (this) {
    Direction.up => Icons.arrow_upward,
    Direction.down => Icons.arrow_downward,
    Direction.left => Icons.arrow_back,
    Direction.right => Icons.arrow_forward,
  };

  String get label => switch (this) {
    Direction.up => '위',
    Direction.down => '아래',
    Direction.left => '왼쪽',
    Direction.right => '오른쪽',
  };
}
