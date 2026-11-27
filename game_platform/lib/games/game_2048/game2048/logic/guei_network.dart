import 'dart:typed_data';

import 'board_evaluator.dart';

/// Guei(OTD+TC) 방식으로 학습한 8x6 n-tuple 네트워크 평가 함수 (추론 전용).
///
/// 가중치는 `tools/td` 의 `export_app_model.py` 가 TDQ3 형식으로 줄여 낸 것이다
/// (한 번이라도 충분히 읽힌 항목만 저장, 5000 을 기준으로 [step] 단위 양자화).
///
/// - 보드에서 칸 6개짜리 패턴 [patternCount] 개를 대칭 8방향으로 돌려가며
///   `patternCount * 8` 번 표를 조회해 더한다 (8패턴이면 64번).
/// - 표는 `Int16List`(칸 6개 = 24비트 색인)이고, 파일에 없는 항목은 기호 0 = 기준값이다.
/// - 값 = (조회 수 × [base]) + [step] × (기호의 합).
///
/// 이 모델은 단일 단계라서 구버전 [NTupleNetwork] 와 달리 보드의 단계를 가리지 않는다.
class GueiNetwork implements BoardEvaluator {
  GueiNetwork._(
    this._tables,
    this._shifts,
    this._step,
    this._offset,
    this.patterns,
  );

  static const cellsPerPattern = 6;
  static const symmetries = 8;
  static const tableSize = 1 << 24; // 16^6

  /// 파일에 담긴 패턴 정의 (행 우선 칸 번호)
  final List<List<int>> patterns;

  final List<Int16List> _tables;
  final double _step;

  /// 조회 수 × 기준값. 기호의 합에 더하는 상수다.
  final double _offset;

  /// [패턴][대칭][k] 순으로 펼친 비트 이동량. 읽을 칸 번호 × 4.
  final Int32List _shifts;

  int get patternCount => patterns.length;

  /// 표에 실제로 저장된(기호가 0이 아닌) 항목 수. 크기를 가늠하거나 테스트할 때 쓴다.
  int get storedEntries {
    var n = 0;
    for (final table in _tables) {
      for (var i = 0; i < table.length; i++) {
        if (table[i] != 0) n++;
      }
    }
    return n;
  }

  /// TDQ3 파일(gzip 은 호출한 쪽에서 풀어서 넘긴다)을 읽는다.
  ///
  /// 배치: `"TDQ3" | i32 패턴 수 | i32 패턴당 칸 수 | i32 칸 번호[패턴 수 × 칸 수] | f32 step | f32 base`
  /// 뒤에 표마다 `u32 개수 | u32 간격 바이트 수 | u32 값 바이트 수 | 간격들 | 값들`.
  /// 간격은 (색인 − 이전 색인 − 1) 의 LEB128, 값은 zigzag 한 기호의 LEB128 이다.
  factory GueiNetwork.fromTdq3(Uint8List bytes) {
    if (bytes.length < 12 ||
        bytes[0] != 0x54 || // T
        bytes[1] != 0x44 || // D
        bytes[2] != 0x51 || // Q
        bytes[3] != 0x33) {
      // 3
      throw const FormatException('TDQ3 형식이 아닙니다.');
    }
    final data = ByteData.sublistView(bytes);
    var pos = 4;
    int readInt32() {
      if (pos + 4 > bytes.length) {
        throw const FormatException('TDQ3 파일이 중간에 끊겼습니다.');
      }
      final v = data.getInt32(pos, Endian.little);
      pos += 4;
      return v;
    }

    final count = readInt32();
    if (count < 1 || count > 16) {
      throw const FormatException('지원하지 않는 패턴 수입니다.');
    }
    if (readInt32() != cellsPerPattern) {
      throw const FormatException('패턴당 칸 수가 다릅니다.');
    }
    final patterns = <List<int>>[];
    for (var p = 0; p < count; p++) {
      final cells = <int>[];
      for (var k = 0; k < cellsPerPattern; k++) {
        final cell = readInt32();
        if (cell < 0 || cell > 15) {
          throw const FormatException('패턴 칸 번호가 범위를 벗어났습니다.');
        }
        cells.add(cell);
      }
      patterns.add(cells);
    }
    if (pos + 8 > bytes.length) {
      throw const FormatException('TDQ3 파일이 중간에 끊겼습니다.');
    }
    final step = data.getFloat32(pos, Endian.little);
    final base = data.getFloat32(pos + 4, Endian.little);
    pos += 8;

    final tables = <Int16List>[];
    for (var p = 0; p < count; p++) {
      if (pos + 12 > bytes.length) {
        throw const FormatException('TDQ3 파일이 중간에 끊겼습니다.');
      }
      final kept = data.getUint32(pos, Endian.little);
      final gapBytes = data.getUint32(pos + 4, Endian.little);
      final valueBytes = data.getUint32(pos + 8, Endian.little);
      pos += 12;
      if (pos + gapBytes + valueBytes > bytes.length || kept > tableSize) {
        throw const FormatException('TDQ3 표 길이가 맞지 않습니다.');
      }
      final table = Int16List(tableSize);
      var gp = pos;
      var vp = pos + gapBytes;
      final gapEnd = vp;
      final valueEnd = vp + valueBytes;
      var index = -1;
      for (var n = 0; n < kept; n++) {
        var gap = 0;
        var shift = 0;
        while (true) {
          if (gp >= gapEnd) {
            throw const FormatException('TDQ3 간격 데이터가 모자랍니다.');
          }
          final b = bytes[gp++];
          gap |= (b & 0x7F) << shift;
          if (b & 0x80 == 0) break;
          shift += 7;
          if (shift > 35) throw const FormatException('TDQ3 간격이 너무 큽니다.');
        }
        var u = 0;
        shift = 0;
        while (true) {
          if (vp >= valueEnd) {
            throw const FormatException('TDQ3 값 데이터가 모자랍니다.');
          }
          final b = bytes[vp++];
          u |= (b & 0x7F) << shift;
          if (b & 0x80 == 0) break;
          shift += 7;
          if (shift > 35) throw const FormatException('TDQ3 값이 너무 큽니다.');
        }
        index += gap + 1;
        if (index >= tableSize) {
          throw const FormatException('TDQ3 색인이 범위를 벗어났습니다.');
        }
        table[index] = (u >> 1) ^ -(u & 1);
      }
      if (gp != gapEnd || vp != valueEnd) {
        throw const FormatException('TDQ3 표 길이가 맞지 않습니다.');
      }
      pos = valueEnd;
      tables.add(table);
    }
    return GueiNetwork._(
      tables,
      _buildShifts(patterns),
      step,
      base * count * symmetries,
      patterns,
    );
  }

  /// 테스트용: 표를 직접 주어 네트워크를 만든다. 키는 (패턴 번호 → {색인: 기호}).
  factory GueiNetwork.fromEntries(
    List<List<int>> patterns,
    List<Map<int, int>> entries, {
    double step = 64,
    double base = 5000,
  }) {
    final tables = <Int16List>[];
    for (var p = 0; p < patterns.length; p++) {
      final table = Int16List(tableSize);
      entries[p].forEach((i, q) => table[i] = q);
      tables.add(table);
    }
    return GueiNetwork._(
      tables,
      _buildShifts(patterns),
      step,
      base * patterns.length * symmetries,
      patterns,
    );
  }

  /// 대칭 변환별로 읽을 칸을 계산한다. 학습기와 같은 규칙이어야 한다
  /// (구버전 [NTupleNetwork] 와 같은 회전·반사 정의).
  static Int32List _buildShifts(List<List<int>> patterns) {
    final shifts = Int32List(patterns.length * symmetries * cellsPerPattern);
    for (var flip = 0; flip < 2; flip++) {
      for (var rot = 0; rot < 4; rot++) {
        final sym = flip * 4 + rot;
        // 변환된 보드의 (r,c) 위치에 오는 원래 칸
        final map = List<int>.filled(16, 0);
        for (var r = 0; r < 4; r++) {
          for (var c = 0; c < 4; c++) {
            var r2 = r;
            var c2 = c;
            if (flip == 1) c2 = 3 - c2;
            for (var t = 0; t < rot; t++) {
              final nr = c2;
              final nc = 3 - r2;
              r2 = nr;
              c2 = nc;
            }
            map[r * 4 + c] = r2 * 4 + c2;
          }
        }
        for (var p = 0; p < patterns.length; p++) {
          for (var k = 0; k < cellsPerPattern; k++) {
            shifts[(p * symmetries + sym) * cellsPerPattern + k] =
                4 * map[patterns[p][k]];
          }
        }
      }
    }
    return shifts;
  }

  @override
  double evaluate(int board) {
    var sum = 0;
    for (var p = 0; p < _tables.length; p++) {
      final table = _tables[p];
      for (var s = 0; s < symmetries; s++) {
        final base = (p * symmetries + s) * cellsPerPattern;
        final index =
            ((board >>> _shifts[base]) & 0xF) |
            (((board >>> _shifts[base + 1]) & 0xF) << 4) |
            (((board >>> _shifts[base + 2]) & 0xF) << 8) |
            (((board >>> _shifts[base + 3]) & 0xF) << 12) |
            (((board >>> _shifts[base + 4]) & 0xF) << 16) |
            (((board >>> _shifts[base + 5]) & 0xF) << 20);
        sum += table[index];
      }
    }
    return _offset + _step * sum;
  }
}
