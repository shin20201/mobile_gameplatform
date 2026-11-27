import 'package:flutter/material.dart';

/// 2048 특유의 타일 색상표.
abstract final class TilePalette {
  static const board = Color(0xFFBBADA0);
  static const emptyCell = Color(0xFFCDC1B4);
  static const background = Color(0xFFFAF8EF);
  static const darkText = Color(0xFF776E65);
  static const lightText = Color(0xFFF9F6F2);
  static const accent = Color(0xFF8F7A66);

  static const _colors = <int, Color>{
    2: Color(0xFFEEE4DA),
    4: Color(0xFFEDE0C8),
    8: Color(0xFFF2B179),
    16: Color(0xFFF59563),
    32: Color(0xFFF67C5F),
    64: Color(0xFFF65E3B),
    128: Color(0xFFEDCF72),
    256: Color(0xFFEDCC61),
    512: Color(0xFFEDC850),
    1024: Color(0xFFEDC53F),
    2048: Color(0xFFEDC22E),
  };

  static Color tile(int value) => _colors[value] ?? const Color(0xFF3C3A32);

  static Color text(int value) => value <= 4 ? darkText : lightText;
}
