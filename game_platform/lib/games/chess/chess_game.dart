import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ================= 체스 전역 설정 (로컬 저장) =================
class ChessSettings {
  static bool soundEnabled = true;
  static bool vibrationEnabled = true;
  static bool showLastMove = true;
  static bool showValidMoves = true;

  static const _kSound = 'chess_sound_enabled';
  static const _kVibration = 'chess_vibration_enabled';
  static const _kLastMove = 'chess_show_last_move';
  static const _kValidMoves = 'chess_show_valid_moves';

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    soundEnabled = prefs.getBool(_kSound) ?? true;
    vibrationEnabled = prefs.getBool(_kVibration) ?? true;
    showLastMove = prefs.getBool(_kLastMove) ?? true;
    showValidMoves = prefs.getBool(_kValidMoves) ?? true;
  }

  static Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kSound, soundEnabled);
    await prefs.setBool(_kVibration, vibrationEnabled);
    await prefs.setBool(_kLastMove, showLastMove);
    await prefs.setBool(_kValidMoves, showValidMoves);
  }
}

// ================= 체스 경기 전적 (로컬 저장) =================
class ChessStats {
  static int pvpWhiteWins = 0;
  static int pvpBlackWins = 0;
  static int pvpDraws = 0;
  static int aiWins = 0;
  static int aiLosses = 0;
  static int aiDraws = 0;

  static const _kPvpWhite = 'chess_pvp_white_wins';
  static const _kPvpBlack = 'chess_pvp_black_wins';
  static const _kPvpDraws = 'chess_pvp_draws';
  static const _kAiWins = 'chess_ai_wins';
  static const _kAiLosses = 'chess_ai_losses';
  static const _kAiDraws = 'chess_ai_draws';

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    pvpWhiteWins = prefs.getInt(_kPvpWhite) ?? 0;
    pvpBlackWins = prefs.getInt(_kPvpBlack) ?? 0;
    pvpDraws = prefs.getInt(_kPvpDraws) ?? 0;
    aiWins = prefs.getInt(_kAiWins) ?? 0;
    aiLosses = prefs.getInt(_kAiLosses) ?? 0;
    aiDraws = prefs.getInt(_kAiDraws) ?? 0;
  }

  static Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kPvpWhite, pvpWhiteWins);
    await prefs.setInt(_kPvpBlack, pvpBlackWins);
    await prefs.setInt(_kPvpDraws, pvpDraws);
    await prefs.setInt(_kAiWins, aiWins);
    await prefs.setInt(_kAiLosses, aiLosses);
    await prefs.setInt(_kAiDraws, aiDraws);
  }

  static Future<void> reset() async {
    pvpWhiteWins = 0;
    pvpBlackWins = 0;
    pvpDraws = 0;
    aiWins = 0;
    aiLosses = 0;
    aiDraws = 0;
    await save();
  }
}

// ================= 체스 경기 기보 저장소 (복기용) =================
class ChessMatchRecord {
  final String id;
  final String date;
  final String modeLabel;
  final String resultMessage;
  final List<List<int>> moves; // 각 요소: [fRow, fCol, tRow, tCol]

  ChessMatchRecord({
    required this.id,
    required this.date,
    required this.modeLabel,
    required this.resultMessage,
    required this.moves,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'modeLabel': modeLabel,
    'resultMessage': resultMessage,
    'moves': moves,
  };

  factory ChessMatchRecord.fromJson(Map<String, dynamic> json) {
    final rawMoves = (json['moves'] as List<dynamic>)
        .map((m) => (m as List<dynamic>).map((v) => v as int).toList())
        .toList();
    return ChessMatchRecord(
      id: json['id'] as String,
      date: json['date'] as String,
      modeLabel: json['modeLabel'] as String,
      resultMessage: json['resultMessage'] as String,
      moves: rawMoves,
    );
  }
}

class ChessMatchHistory {
  static const _kHistory = 'chess_match_history';
  static const int _maxRecords = 20;
  static List<ChessMatchRecord> records = [];

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kHistory);
    if (raw == null || raw.isEmpty) {
      records = [];
      return;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      records = decoded
          .map((e) => ChessMatchRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      records = [];
    }
  }

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(records.map((r) => r.toJson()).toList());
    await prefs.setString(_kHistory, encoded);
  }

  static Future<void> addRecord(ChessMatchRecord record) async {
    records.insert(0, record);
    if (records.length > _maxRecords) {
      records = records.sublist(0, _maxRecords);
    }
    await _save();
  }

  static Future<void> deleteRecord(String id) async {
    records.removeWhere((r) => r.id == id);
    await _save();
  }

  static Future<void> clear() async {
    records.clear();
    await _save();
  }
}

// ================= 체스 데이터 모델 =================
enum ChessPlayer { white, black }
enum ChessPieceType { king, queen, rook, bishop, knight, pawn }
enum ChessGameMode { pvp, vsAi }
enum ChessDifficulty { easy, medium, hard }

class ChessPiece {
  final ChessPlayer player;
  final ChessPieceType type;
  bool hasMoved;

  ChessPiece(this.player, this.type, {this.hasMoved = false});
  ChessPiece clone() => ChessPiece(player, type, hasMoved: hasMoved);

  int get value {
    switch (type) {
      case ChessPieceType.pawn:
        return 1;
      case ChessPieceType.knight:
        return 3;
      case ChessPieceType.bishop:
        return 3;
      case ChessPieceType.rook:
        return 5;
      case ChessPieceType.queen:
        return 9;
      case ChessPieceType.king:
        return 100;
    }
  }

  String get symbol {
    if (player == ChessPlayer.white) {
      switch (type) {
        case ChessPieceType.king:
          return '♔';
        case ChessPieceType.queen:
          return '♕';
        case ChessPieceType.rook:
          return '♖';
        case ChessPieceType.bishop:
          return '♗';
        case ChessPieceType.knight:
          return '♘';
        case ChessPieceType.pawn:
          return '♙';
      }
    } else {
      switch (type) {
        case ChessPieceType.king:
          return '♚';
        case ChessPieceType.queen:
          return '♛';
        case ChessPieceType.rook:
          return '♜';
        case ChessPieceType.bishop:
          return '♝';
        case ChessPieceType.knight:
          return '♞';
        case ChessPieceType.pawn:
          return '♟';
      }
    }
  }
}

class ChessMove {
  final ChessPiece piece;
  final int fRow, fCol, tRow, tCol;
  ChessMove(this.piece, this.fRow, this.fCol, this.tRow, this.tCol);
}

class ChessGameState {
  final List<List<ChessPiece?>> board;
  final ChessPlayer turn;
  final ChessMove? lastMove;
  final bool isGameOver;
  final String gameOverMessage;
  final List<ChessPiece> capturedByWhite;
  final List<ChessPiece> capturedByBlack;

  ChessGameState({
    required this.board,
    required this.turn,
    required this.lastMove,
    required this.isGameOver,
    required this.gameOverMessage,
    required this.capturedByWhite,
    required this.capturedByBlack,
  });
}

// ================= 체스 규칙 및 AI 엔진 =================
class ChessEngine {
  static List<List<ChessPiece?>> createInitialBoard() {
    final b = List.generate(8, (_) => List<ChessPiece?>.filled(8, null));
    void placeMajor(int row, ChessPlayer p) {
      b[row] = [
        ChessPiece(p, ChessPieceType.rook),
        ChessPiece(p, ChessPieceType.knight),
        ChessPiece(p, ChessPieceType.bishop),
        ChessPiece(p, ChessPieceType.queen),
        ChessPiece(p, ChessPieceType.king),
        ChessPiece(p, ChessPieceType.bishop),
        ChessPiece(p, ChessPieceType.knight),
        ChessPiece(p, ChessPieceType.rook),
      ];
    }

    placeMajor(0, ChessPlayer.black);
    for (int i = 0; i < 8; i++) {
      b[1][i] = ChessPiece(ChessPlayer.black, ChessPieceType.pawn);
      b[6][i] = ChessPiece(ChessPlayer.white, ChessPieceType.pawn);
    }
    placeMajor(7, ChessPlayer.white);
    return b;
  }

  static String coordLabel(int row, int col) {
    const files = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
    return '${files[col]}${8 - row}';
  }

  static List<List<ChessPiece?>> cloneBoard(List<List<ChessPiece?>> b) {
    return b.map((row) => row.map((p) => p?.clone()).toList()).toList();
  }

  static bool isPathClear(
      List<List<ChessPiece?>> b,
      int r1,
      int c1,
      int r2,
      int c2,
      ) {
    int rStep = r1 == r2 ? 0 : (r2 - r1).sign;
    int cStep = c1 == c2 ? 0 : (c2 - c1).sign;
    int r = r1 + rStep, c = c1 + cStep;
    while (r != r2 || c != c2) {
      if (b[r][c] != null) return false;
      r += rStep;
      c += cStep;
    }
    return true;
  }

  static bool isValidPieceMove(
      List<List<ChessPiece?>> b,
      int fRow,
      int fCol,
      int tRow,
      int tCol,
      ChessPlayer turn,
      ChessMove? lastMove, {
        bool checkEnPassant = true,
        bool checkCastling = true,
      }) {
    ChessPiece? piece = b[fRow][fCol];
    ChessPiece? target = b[tRow][tCol];
    if (piece == null || piece.player != turn) return false;
    if (target != null && target.player == piece.player) return false;

    int rDiff = tRow - fRow, cDiff = tCol - fCol;

    switch (piece.type) {
      case ChessPieceType.pawn:
        int dir = piece.player == ChessPlayer.white ? -1 : 1;
        int startRow = piece.player == ChessPlayer.white ? 6 : 1;
        if (cDiff == 0 && rDiff == dir && target == null) return true;
        if (cDiff == 0 &&
            rDiff == dir * 2 &&
            fRow == startRow &&
            target == null &&
            b[fRow + dir][fCol] == null) {
          return true;
        }
        if (cDiff.abs() == 1 && rDiff == dir && target != null) return true;
        if (checkEnPassant &&
            cDiff.abs() == 1 &&
            rDiff == dir &&
            target == null &&
            lastMove != null) {
          if (lastMove.piece.type == ChessPieceType.pawn &&
              lastMove.piece.player != piece.player &&
              lastMove.tRow == fRow &&
              lastMove.tCol == tCol &&
              (lastMove.tRow - lastMove.fRow).abs() == 2) {
            return true;
          }
        }
        return false;
      case ChessPieceType.knight:
        return (rDiff.abs() == 2 && cDiff.abs() == 1) ||
            (rDiff.abs() == 1 && cDiff.abs() == 2);
      case ChessPieceType.rook:
        return (rDiff == 0 || cDiff == 0) &&
            isPathClear(b, fRow, fCol, tRow, tCol);
      case ChessPieceType.bishop:
        return (rDiff.abs() == cDiff.abs()) &&
            isPathClear(b, fRow, fCol, tRow, tCol);
      case ChessPieceType.queen:
        return (rDiff == 0 || cDiff == 0 || rDiff.abs() == cDiff.abs()) &&
            isPathClear(b, fRow, fCol, tRow, tCol);
      case ChessPieceType.king:
        if (rDiff.abs() <= 1 && cDiff.abs() <= 1) return true;
        if (checkCastling && !piece.hasMoved && rDiff == 0 && cDiff.abs() == 2) {
          int rookCol = cDiff > 0 ? 7 : 0;
          ChessPiece? rook = b[fRow][rookCol];
          if (rook != null &&
              rook.type == ChessPieceType.rook &&
              !rook.hasMoved &&
              isPathClear(b, fRow, fCol, fRow, rookCol)) {
            int step = cDiff.sign;
            if (!isSquareAttacked(b, fRow, fCol, piece.player, lastMove) &&
                !isSquareAttacked(
                    b, fRow, fCol + step, piece.player, lastMove) &&
                !isSquareAttacked(
                    b, fRow, fCol + step * 2, piece.player, lastMove)) {
              return true;
            }
          }
        }
        return false;
    }
  }

  static bool isSquareAttacked(
      List<List<ChessPiece?>> b,
      int r,
      int c,
      ChessPlayer defender,
      ChessMove? lastMove,
      ) {
    ChessPlayer attacker =
    defender == ChessPlayer.white ? ChessPlayer.black : ChessPlayer.white;
    for (int i = 0; i < 8; i++) {
      for (int j = 0; j < 8; j++) {
        ChessPiece? p = b[i][j];
        if (p != null && p.player == attacker) {
          if (isValidPieceMove(
            b,
            i,
            j,
            r,
            c,
            attacker,
            lastMove,
            checkEnPassant: false,
            checkCastling: false,
          )) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static bool isInCheck(
      List<List<ChessPiece?>> b,
      ChessPlayer player,
      ChessMove? lastMove,
      ) {
    for (int i = 0; i < 8; i++) {
      for (int j = 0; j < 8; j++) {
        if (b[i][j]?.type == ChessPieceType.king && b[i][j]?.player == player) {
          return isSquareAttacked(b, i, j, player, lastMove);
        }
      }
    }
    return false;
  }

  static List<List<ChessPiece?>> simulateMove(
      List<List<ChessPiece?>> b,
      int fRow,
      int fCol,
      int tRow,
      int tCol,
      ChessMove? lastMove,
      ) {
    var nextBoard = cloneBoard(b);
    ChessPiece piece = nextBoard[fRow][fCol]!;
    bool isEnPassant = piece.type == ChessPieceType.pawn &&
        fCol != tCol &&
        nextBoard[tRow][tCol] == null &&
        lastMove != null &&
        lastMove.tCol == tCol &&
        lastMove.piece.type == ChessPieceType.pawn;

    nextBoard[tRow][tCol] = piece;
    nextBoard[fRow][fCol] = null;
    piece.hasMoved = true;

    if (isEnPassant) {
      nextBoard[fRow][tCol] = null;
    }
    if (piece.type == ChessPieceType.king && (tCol - fCol).abs() == 2) {
      int rookFCol = tCol > fCol ? 7 : 0;
      int rookTCol = tCol > fCol ? tCol - 1 : tCol + 1;
      nextBoard[tRow][rookTCol] = nextBoard[fRow][rookFCol];
      nextBoard[fRow][rookFCol] = null;
      nextBoard[tRow][rookTCol]?.hasMoved = true;
    }
    if (piece.type == ChessPieceType.pawn && (tRow == 0 || tRow == 7)) {
      nextBoard[tRow][tCol] =
          ChessPiece(piece.player, ChessPieceType.queen, hasMoved: true);
    }
    return nextBoard;
  }

  static bool isValidMove(
      List<List<ChessPiece?>> b,
      int fRow,
      int fCol,
      int tRow,
      int tCol,
      ChessPlayer turn,
      ChessMove? lastMove,
      ) {
    if (!isValidPieceMove(b, fRow, fCol, tRow, tCol, turn, lastMove)) {
      return false;
    }
    var tempBoard = simulateMove(b, fRow, fCol, tRow, tCol, lastMove);
    return !isInCheck(tempBoard, turn, lastMove);
  }

  static List<ChessMove> getAllValidMoves(
      List<List<ChessPiece?>> b,
      ChessPlayer turn,
      ChessMove? lastMove,
      ) {
    List<ChessMove> moves = [];
    for (int r1 = 0; r1 < 8; r1++) {
      for (int c1 = 0; c1 < 8; c1++) {
        ChessPiece? p = b[r1][c1];
        if (p != null && p.player == turn) {
          for (int r2 = 0; r2 < 8; r2++) {
            for (int c2 = 0; c2 < 8; c2++) {
              if (isValidMove(b, r1, c1, r2, c2, turn, lastMove)) {
                moves.add(ChessMove(p, r1, c1, r2, c2));
              }
            }
          }
        }
      }
    }
    return moves;
  }

  static int evaluateBoard(List<List<ChessPiece?>> b) {
    int score = 0;
    for (int r = 0; r < 8; r++) {
      for (int c = 0; c < 8; c++) {
        ChessPiece? p = b[r][c];
        if (p == null) continue;
        int val = p.value * 10;
        if (r >= 2 && r <= 5 && c >= 2 && c <= 5) {
          val += (p.type == ChessPieceType.king ? 0 : 2);
        }
        score += (p.player == ChessPlayer.white) ? val : -val;
      }
    }
    return score;
  }

  static int _minimax(
      List<List<ChessPiece?>> b,
      int depth,
      int alpha,
      int beta,
      bool isMaximizing,
      ChessMove? lastMove,
      ) {
    ChessPlayer turn = isMaximizing ? ChessPlayer.white : ChessPlayer.black;
    if (depth == 0) return evaluateBoard(b);

    var moves = getAllValidMoves(b, turn, lastMove);
    if (moves.isEmpty) {
      if (isInCheck(b, turn, lastMove)) {
        return isMaximizing ? -9999 - depth : 9999 + depth;
      }
      return 0;
    }

    if (isMaximizing) {
      int maxEval = -100000;
      for (var m in moves) {
        var nextB = simulateMove(b, m.fRow, m.fCol, m.tRow, m.tCol, lastMove);
        int eval = _minimax(nextB, depth - 1, alpha, beta, false, m);
        maxEval = max(maxEval, eval);
        alpha = max(alpha, eval);
        if (beta <= alpha) break;
      }
      return maxEval;
    } else {
      int minEval = 100000;
      for (var m in moves) {
        var nextB = simulateMove(b, m.fRow, m.fCol, m.tRow, m.tCol, lastMove);
        int eval = _minimax(nextB, depth - 1, alpha, beta, true, m);
        minEval = min(minEval, eval);
        beta = min(beta, eval);
        if (beta <= alpha) break;
      }
      return minEval;
    }
  }

  static ChessMove? findBestMove(
      List<List<ChessPiece?>> b,
      ChessPlayer turn,
      ChessMove? lastMove,
      ChessDifficulty difficulty,
      ) {
    var moves = getAllValidMoves(b, turn, lastMove);
    if (moves.isEmpty) return null;

    final random = Random();
    moves.shuffle(random);

    if (difficulty == ChessDifficulty.easy && random.nextDouble() < 0.4) {
      return moves.first;
    }

    int depth = difficulty == ChessDifficulty.easy
        ? 1
        : (difficulty == ChessDifficulty.medium ? 2 : 3);

    bool isMaximizing = turn == ChessPlayer.white;
    ChessMove? bestMove = moves.first;
    int bestValue = isMaximizing ? -100000 : 100000;

    for (var m in moves) {
      var nextB = simulateMove(b, m.fRow, m.fCol, m.tRow, m.tCol, lastMove);
      int eval = _minimax(nextB, depth - 1, -100000, 100000, !isMaximizing, m);

      if (isMaximizing && eval > bestValue) {
        bestValue = eval;
        bestMove = m;
      } else if (!isMaximizing && eval < bestValue) {
        bestValue = eval;
        bestMove = m;
      }
    }
    return bestMove;
  }
}

// ================= 공통 UI 헬퍼 =================
ButtonStyle _chessMenuButtonStyle() {
  return ElevatedButton.styleFrom(
    backgroundColor: Colors.blue,
    foregroundColor: Colors.white,
    minimumSize: const Size(220, 50),
    textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );
}

Widget _chessPieceWidget(ChessPiece piece, double size) {
  return Center(
    child: Text(
      piece.symbol,
      style: TextStyle(
        fontSize: size,
        color: piece.player == ChessPlayer.white ? Colors.white : Colors.black,
        shadows: const [Shadow(color: Colors.black54, blurRadius: 2)],
      ),
    ),
  );
}

// ================= 1. 체스 시작 페이지 =================
class ChessStartScreen extends StatefulWidget {
  final void Function(String result)? onGameFinished;
  final void Function(String result)? onAiGameFinished;

  const ChessStartScreen({
    super.key,
    this.onGameFinished,
    this.onAiGameFinished,
  });

  @override
  State<ChessStartScreen> createState() => _ChessStartScreenState();
}

class _ChessStartScreenState extends State<ChessStartScreen> {
  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    await ChessSettings.load();
    await ChessStats.load();
    await ChessMatchHistory.load();
    if (mounted) setState(() {});
  }

  void _showDifficultyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[850],
        title: const Text('AI 난이도 선택', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _difficultyTile(ctx, '쉬움 (입문)', ChessDifficulty.easy),
            _difficultyTile(ctx, '보통 (일반)', ChessDifficulty.medium),
            _difficultyTile(ctx, '어려움 (고급)', ChessDifficulty.hard),
          ],
        ),
      ),
    );
  }

  Widget _difficultyTile(
      BuildContext context,
      String label,
      ChessDifficulty diff,
      ) {
    return ListTile(
      title: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 17),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.white70),
      onTap: () {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChessBoardScreen(
              gameMode: ChessGameMode.vsAi,
              aiDifficulty: diff,
              onGameFinished: (result) {
                widget.onGameFinished?.call(result);
                widget.onAiGameFinished?.call(result);
              },
            ),
          ),
        ).then((_) {
          if (mounted) setState(() {});
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 32),
          tooltip: '메인 로비로 돌아가기',
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.sports_esports, size: 72, color: Colors.white),
              const SizedBox(height: 12),
              const Text(
                '플러터 체스',
                style: TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.grey[850],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      'AI 대결 전적  ${ChessStats.aiWins}승  ${ChessStats.aiDraws}무  ${ChessStats.aiLosses}패',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '2인 대결 전적  백 ${ChessStats.pvpWhiteWins}  :  무 ${ChessStats.pvpDraws}  :  흑 ${ChessStats.pvpBlackWins}',
                      style:
                      const TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              ElevatedButton(
                style: _chessMenuButtonStyle(),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChessBoardScreen(
                      gameMode: ChessGameMode.pvp,
                      onGameFinished: widget.onGameFinished,
                    ),
                  ),
                ).then((_) {
                  if (mounted) setState(() {});
                }),
                child: const Text('2인 대결 시작'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: _chessMenuButtonStyle(),
                onPressed: () => _showDifficultyDialog(context),
                child: const Text('AI 대결 시작'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: _chessMenuButtonStyle(),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ChessHistoryScreen()),
                ).then((_) {
                  if (mounted) setState(() {});
                }),
                child: Text('경기 복기 (${ChessMatchHistory.records.length})'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: _chessMenuButtonStyle(),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ChessSettingsScreen()),
                ).then((_) {
                  if (mounted) setState(() {});
                }),
                child: const Text('환경 설정'),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: _chessMenuButtonStyle(),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ChessHowToPlayScreen()),
                ),
                child: const Text('게임 방법'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= 2. 지난 경기 목록 페이지 =================
class ChessHistoryScreen extends StatefulWidget {
  const ChessHistoryScreen({Key? key}) : super(key: key);

  @override
  State<ChessHistoryScreen> createState() => _ChessHistoryScreenState();
}

class _ChessHistoryScreenState extends State<ChessHistoryScreen> {
  @override
  void initState() {
    super.initState();
    ChessMatchHistory.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = ChessMatchHistory.records;
    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        title: const Text('지난 경기 복기', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.grey[850],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 32),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: list.isEmpty
          ? const Center(
        child: Text(
          '저장된 경기가 없습니다.\n경기를 완료하거나 기권하면 자동으로 기록됩니다.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey, fontSize: 16, height: 1.5),
        ),
      )
          : ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final rec = list[index];
          return Card(
            color: Colors.grey[850],
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              title: Text(
                '${rec.resultMessage}  (${rec.moves.length}수)',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${rec.modeLabel}  •  ${rec.date}',
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 13),
                ),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                onPressed: () async {
                  await ChessMatchHistory.deleteRecord(rec.id);
                  if (mounted) setState(() {});
                },
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ChessReplayScreen(record: rec)),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ================= 3. 경기 복기 플레이어 페이지 =================
class ChessReplayScreen extends StatefulWidget {
  final ChessMatchRecord record;
  const ChessReplayScreen({Key? key, required this.record}) : super(key: key);

  @override
  State<ChessReplayScreen> createState() => _ChessReplayScreenState();
}

class _ChessReplayScreenState extends State<ChessReplayScreen> {
  late List<List<List<ChessPiece?>>> snapshots;
  late List<ChessMove?> moveSnapshots;
  int currentStep = 0;
  bool isPlaying = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _buildSnapshots();
  }

  void _buildSnapshots() {
    snapshots = [];
    moveSnapshots = [];
    var b = ChessEngine.createInitialBoard();
    ChessMove? prev;
    snapshots.add(ChessEngine.cloneBoard(b));
    moveSnapshots.add(null);

    for (final m in widget.record.moves) {
      final fRow = m[0], fCol = m[1], tRow = m[2], tCol = m[3];
      final piece = b[fRow][fCol];
      if (piece == null) break;
      final moveObj = ChessMove(piece.clone(), fRow, fCol, tRow, tCol);
      b = ChessEngine.simulateMove(b, fRow, fCol, tRow, tCol, prev);
      prev = moveObj;
      snapshots.add(ChessEngine.cloneBoard(b));
      moveSnapshots.add(moveObj);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _togglePlay() {
    if (isPlaying) {
      _stopAutoPlay();
      return;
    }
    if (currentStep >= snapshots.length - 1) {
      setState(() => currentStep = 0);
    }
    setState(() => isPlaying = true);
    _timer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      if (!mounted) return;
      if (currentStep < snapshots.length - 1) {
        setState(() => currentStep++);
      } else {
        _stopAutoPlay();
      }
    });
  }

  void _stopAutoPlay() {
    _timer?.cancel();
    _timer = null;
    if (mounted) setState(() => isPlaying = false);
  }

  void _goToStep(int step) {
    _stopAutoPlay();
    setState(() {
      currentStep = step.clamp(0, snapshots.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final board = snapshots[currentStep];
    final move = moveSnapshots[currentStep];
    final totalMoves = snapshots.length - 1;

    String moveText = '초기 배치';
    if (move != null) {
      final from = ChessEngine.coordLabel(move.fRow, move.fCol);
      final to = ChessEngine.coordLabel(move.tRow, move.tCol);
      moveText = '${move.piece.symbol} $from → $to';
    }

    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        title: Text(
          widget.record.modeLabel,
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        backgroundColor: Colors.grey[850],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 32),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                Text(
                  widget.record.resultMessage,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$currentStep / $totalMoves 수   •   $moveText',
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio: 1.0,
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 64,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8),
              itemBuilder: (context, index) {
                final row = index ~/ 8;
                final col = index % 8;
                final isLight = (row + col) % 2 == 0;
                final piece = board[row][col];
                final isHighlighted = move != null &&
                    ((move.fRow == row && move.fCol == col) ||
                        (move.tRow == row && move.tCol == col));

                Color sqColor = isLight
                    ? const Color(0xFFF0D9B5)
                    : const Color(0xFFB58863);
                if (isHighlighted) {
                  sqColor = Color.alphaBlend(
                      Colors.yellow.withOpacity(0.45), sqColor);
                }

                return Container(
                  color: sqColor,
                  child: piece != null ? _chessPieceWidget(piece, 38) : null,
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          if (totalMoves > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Slider(
                value: currentStep.toDouble(),
                min: 0,
                max: totalMoves.toDouble(),
                divisions: totalMoves,
                activeColor: Colors.blue,
                inactiveColor: Colors.grey[700],
                onChanged: (v) => _goToStep(v.round()),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon:
                const Icon(Icons.first_page, color: Colors.white, size: 34),
                onPressed: currentStep > 0 ? () => _goToStep(0) : null,
              ),
              IconButton(
                icon: const Icon(Icons.chevron_left,
                    color: Colors.white, size: 36),
                onPressed:
                currentStep > 0 ? () => _goToStep(currentStep - 1) : null,
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(14),
                ),
                onPressed: totalMoves > 0 ? _togglePlay : null,
                child: Icon(
                  isPlaying ? Icons.pause : Icons.play_arrow,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.chevron_right,
                    color: Colors.white, size: 36),
                onPressed: currentStep < totalMoves
                    ? () => _goToStep(currentStep + 1)
                    : null,
              ),
              IconButton(
                icon:
                const Icon(Icons.last_page, color: Colors.white, size: 34),
                onPressed:
                currentStep < totalMoves ? () => _goToStep(totalMoves) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ================= 4. 체스 환경 설정 페이지 =================
class ChessSettingsScreen extends StatefulWidget {
  const ChessSettingsScreen({Key? key}) : super(key: key);
  @override
  State<ChessSettingsScreen> createState() => _ChessSettingsScreenState();
}

class _ChessSettingsScreenState extends State<ChessSettingsScreen> {
  @override
  void initState() {
    super.initState();
    ChessSettings.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _confirmResetAll() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[850],
        title: const Text('기록 초기화', style: TextStyle(color: Colors.white)),
        content: const Text(
          '저장된 승/무/패 전적과 지난 경기 복기 기록을 모두 삭제할까요?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              await ChessStats.reset();
              await ChessMatchHistory.clear();
              if (!mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('모든 전적과 복기 기록이 초기화되었습니다.')),
              );
            },
            child: const Text('초기화', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        title: const Text('환경 설정', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.grey[850],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 32),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('효과음',
                style: TextStyle(color: Colors.white, fontSize: 18)),
            subtitle: const Text('기물 이동 시 소리 재생',
                style: TextStyle(color: Colors.grey)),
            value: ChessSettings.soundEnabled,
            activeColor: Colors.blue,
            onChanged: (v) {
              setState(() => ChessSettings.soundEnabled = v);
              ChessSettings.save();
            },
          ),
          const Divider(color: Colors.grey),
          SwitchListTile(
            title: const Text('진동 (햅틱)',
                style: TextStyle(color: Colors.white, fontSize: 18)),
            subtitle: const Text('기물 이동 및 포획 시 진동 피드백',
                style: TextStyle(color: Colors.grey)),
            value: ChessSettings.vibrationEnabled,
            activeColor: Colors.blue,
            onChanged: (v) {
              setState(() => ChessSettings.vibrationEnabled = v);
              ChessSettings.save();
            },
          ),
          const Divider(color: Colors.grey),
          SwitchListTile(
            title: const Text('지난 수 보이기',
                style: TextStyle(color: Colors.white, fontSize: 18)),
            subtitle: const Text('직전에 이동한 출발·도착 칸 강조 표시',
                style: TextStyle(color: Colors.grey)),
            value: ChessSettings.showLastMove,
            activeColor: Colors.blue,
            onChanged: (v) {
              setState(() => ChessSettings.showLastMove = v);
              ChessSettings.save();
            },
          ),
          const Divider(color: Colors.grey),
          SwitchListTile(
            title: const Text('이동 가능 경로 표시',
                style: TextStyle(color: Colors.white, fontSize: 18)),
            subtitle: const Text('기물을 터치했을 때 갈 수 있는 칸 표시',
                style: TextStyle(color: Colors.grey)),
            value: ChessSettings.showValidMoves,
            activeColor: Colors.blue,
            onChanged: (v) {
              setState(() => ChessSettings.showValidMoves = v);
              ChessSettings.save();
            },
          ),
          const Divider(color: Colors.grey),
          ListTile(
            title: const Text('전적 및 복기 기록 초기화',
                style: TextStyle(color: Colors.redAccent, fontSize: 18)),
            subtitle: const Text('저장된 승/무/패 및 경기 기보를 모두 삭제합니다',
                style: TextStyle(color: Colors.grey)),
            trailing:
            const Icon(Icons.delete_outline, color: Colors.redAccent),
            onTap: _confirmResetAll,
          ),
        ],
      ),
    );
  }
}

// ================= 5. 체스 게임 방법 페이지 =================
class ChessHowToPlayScreen extends StatelessWidget {
  const ChessHowToPlayScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        title: const Text('게임 방법', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.grey[850],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 32),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Text(
            '기본 규칙',
            style: TextStyle(
                color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 10),
          Text(
            '체스는 상대방의 킹을 잡을 수밖에 없는 상태(체크메이트)로 만들면 승리하는 게임입니다. 기물을 드래그하거나 터치해서 이동할 수 있습니다.',
            style: TextStyle(color: Colors.grey, fontSize: 16, height: 1.5),
          ),
          SizedBox(height: 24),
          Text(
            '기물 이동 방법',
            style: TextStyle(
                color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 10),
          ListTile(
            leading: Text('♔',
                style: TextStyle(fontSize: 32, color: Colors.white)),
            title: Text('킹 (King)',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('상하좌우 및 대각선으로 1칸씩 이동합니다. (캐슬링 지원)',
                style: TextStyle(color: Colors.grey)),
          ),
          ListTile(
            leading: Text('♕',
                style: TextStyle(fontSize: 32, color: Colors.white)),
            title: Text('퀸 (Queen)',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('상하좌우 및 대각선으로 장애물이 없는 한 원하는 만큼 이동합니다.',
                style: TextStyle(color: Colors.grey)),
          ),
          ListTile(
            leading: Text('♖',
                style: TextStyle(fontSize: 32, color: Colors.white)),
            title: Text('룩 (Rook)',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('상하좌우 직선 방향으로 원하는 만큼 이동합니다.',
                style: TextStyle(color: Colors.grey)),
          ),
          ListTile(
            leading: Text('♗',
                style: TextStyle(fontSize: 32, color: Colors.white)),
            title: Text('비숍 (Bishop)',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('대각선 방향으로 원하는 만큼 이동합니다.',
                style: TextStyle(color: Colors.grey)),
          ),
          ListTile(
            leading: Text('♘',
                style: TextStyle(fontSize: 32, color: Colors.white)),
            title: Text('나이트 (Knight)',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('L자 모양으로 이동하며, 다른 기물을 뛰어넘을 수 있습니다.',
                style: TextStyle(color: Colors.grey)),
          ),
          ListTile(
            leading: Text('♙',
                style: TextStyle(fontSize: 32, color: Colors.white)),
            title: Text('폰 (Pawn)',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text(
                '앞으로 1칸(첫 수 2칸) 전진하며 대각선으로 공격합니다. (앙파상·승급 지원)',
                style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }
}

// ================= 6. 체스 메인 게임 화면 =================
class ChessBoardScreen extends StatefulWidget {
  final ChessGameMode gameMode;
  final ChessDifficulty aiDifficulty;
  final void Function(String result)? onGameFinished;

  const ChessBoardScreen({
    Key? key,
    this.gameMode = ChessGameMode.pvp,
    this.aiDifficulty = ChessDifficulty.medium,
    this.onGameFinished,
  }) : super(key: key);

  @override
  State<ChessBoardScreen> createState() => _ChessBoardScreenState();
}

class _ChessBoardScreenState extends State<ChessBoardScreen> {
  late List<List<ChessPiece?>> board;
  ChessPlayer currentTurn = ChessPlayer.white;
  ChessMove? lastMove;
  ChessMove? hintMove;
  List<int>? selectedPos;
  bool isGameOver = false;
  bool isAiThinking = false;
  String gameOverMessage = "";

  List<ChessGameState> history = [];
  List<List<int>> moveLog = []; // 복기 저장용 수순
  ChessMatchRecord? finishedRecord;
  List<ChessPiece> capturedByWhite = [];
  List<ChessPiece> capturedByBlack = [];

  @override
  void initState() {
    super.initState();
    initializeBoard();
    ChessStats.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void initializeBoard() {
    board = ChessEngine.createInitialBoard();
    currentTurn = ChessPlayer.white;
    lastMove = null;
    hintMove = null;
    selectedPos = null;
    isGameOver = false;
    isAiThinking = false;
    gameOverMessage = "";
    history.clear();
    moveLog.clear();
    finishedRecord = null;
    capturedByWhite.clear();
    capturedByBlack.clear();
  }

  String _modeLabelText() {
    if (widget.gameMode == ChessGameMode.pvp) return '2인 대결';
    switch (widget.aiDifficulty) {
      case ChessDifficulty.easy:
        return 'AI 대결 (쉬움)';
      case ChessDifficulty.medium:
        return 'AI 대결 (보통)';
      case ChessDifficulty.hard:
        return 'AI 대결 (어려움)';
    }
  }

  String _formattedNow() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}';
  }

  void _triggerFeedback({bool isCapture = false}) {
    if (ChessSettings.soundEnabled) {
      SystemSound.play(SystemSoundType.click);
    }
    if (ChessSettings.vibrationEnabled) {
      if (isCapture) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    }
  }

  int _materialScore(List<ChessPiece> captured) {
    return captured.fold(0, (sum, p) => sum + p.value);
  }

  void _checkGameOver() {
    var moves = ChessEngine.getAllValidMoves(board, currentTurn, lastMove);
    if (moves.isEmpty) {
      bool inCheck = ChessEngine.isInCheck(board, currentTurn, lastMove);
      String result = 'draw';

      setState(() {
        isGameOver = true;
        if (inCheck) {
          if (currentTurn == ChessPlayer.white) {
            if (widget.gameMode == ChessGameMode.vsAi) {
              ChessStats.aiLosses++;
              gameOverMessage = "AI 승리! (체크메이트)";
            } else {
              ChessStats.pvpBlackWins++;
              gameOverMessage = "흑색 승리! (체크메이트)";
            }
            result = 'lose';
          } else {
            if (widget.gameMode == ChessGameMode.vsAi) {
              ChessStats.aiWins++;
              gameOverMessage = "승리! (체크메이트)";
            } else {
              ChessStats.pvpWhiteWins++;
              gameOverMessage = "백색 승리! (체크메이트)";
            }
            result = 'win';
          }
        } else {
          if (widget.gameMode == ChessGameMode.vsAi) {
            ChessStats.aiDraws++;
          } else {
            ChessStats.pvpDraws++;
          }
          gameOverMessage = "무승부! (스테일메이트)";
          result = 'draw';
        }

        finishedRecord = ChessMatchRecord(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          date: _formattedNow(),
          modeLabel: _modeLabelText(),
          resultMessage: gameOverMessage,
          moves: moveLog.map((e) => List<int>.from(e)).toList(),
        );
      });

      ChessStats.save();
      if (finishedRecord != null) {
        ChessMatchHistory.addRecord(finishedRecord!);
      }
      widget.onGameFinished?.call(result);
    }
  }

  void _confirmResign() {
    if (isGameOver || isAiThinking) return;

    final resigningPlayer = widget.gameMode == ChessGameMode.vsAi
        ? '나(백색)'
        : (currentTurn == ChessPlayer.white ? '백색' : '흑색');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[850],
        title: const Text('기권하기', style: TextStyle(color: Colors.white)),
        content: Text(
          '$resigningPlayer 플레이어가 기권할까요?\n상대방의 승리로 전적이 기록되며, 지금까지 둔 수가 복기 목록에 저장됩니다.',
          style: const TextStyle(color: Colors.white70, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _resignGame();
            },
            child: const Text('기권', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  void _resignGame() {
    String result = 'lose';

    setState(() {
      isGameOver = true;
      hintMove = null;
      selectedPos = null;

      if (widget.gameMode == ChessGameMode.vsAi) {
        ChessStats.aiLosses++;
        gameOverMessage = 'AI 승리! (기권)';
        result = 'lose';
      } else {
        if (currentTurn == ChessPlayer.white) {
          ChessStats.pvpBlackWins++;
          gameOverMessage = '흑색 승리! (백색 기권)';
          result = 'lose';
        } else {
          ChessStats.pvpWhiteWins++;
          gameOverMessage = '백색 승리! (흑색 기권)';
          result = 'win';
        }
      }

      finishedRecord = ChessMatchRecord(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        date: _formattedNow(),
        modeLabel: _modeLabelText(),
        resultMessage: gameOverMessage,
        moves: moveLog.map((e) => List<int>.from(e)).toList(),
      );
    });

    ChessStats.save();
    if (finishedRecord != null) {
      ChessMatchHistory.addRecord(finishedRecord!);
    }
    widget.onGameFinished?.call(result);
  }

  void _executeMove(int fRow, int fCol, int tRow, int tCol) {
    ChessPiece piece = board[fRow][fCol]!;
    ChessPiece? captured = board[tRow][tCol];
    bool isEnPassant = piece.type == ChessPieceType.pawn &&
        fCol != tCol &&
        captured == null &&
        lastMove != null &&
        lastMove!.tCol == tCol &&
        lastMove!.piece.type == ChessPieceType.pawn;

    if (isEnPassant) {
      captured = board[fRow][tCol];
    }

    setState(() {
      history.add(
        ChessGameState(
          board: ChessEngine.cloneBoard(board),
          turn: currentTurn,
          lastMove: lastMove,
          isGameOver: isGameOver,
          gameOverMessage: gameOverMessage,
          capturedByWhite: capturedByWhite.map((e) => e.clone()).toList(),
          capturedByBlack: capturedByBlack.map((e) => e.clone()).toList(),
        ),
      );
      moveLog.add([fRow, fCol, tRow, tCol]);

      if (captured != null) {
        if (piece.player == ChessPlayer.white) {
          capturedByWhite.add(captured);
        } else {
          capturedByBlack.add(captured);
        }
      }

      board = ChessEngine.simulateMove(board, fRow, fCol, tRow, tCol, lastMove);
      lastMove = ChessMove(piece, fRow, fCol, tRow, tCol);
      hintMove = null;
      selectedPos = null;
      currentTurn = currentTurn == ChessPlayer.white
          ? ChessPlayer.black
          : ChessPlayer.white;
    });

    _triggerFeedback(isCapture: captured != null);
    _checkGameOver();

    if (!isGameOver &&
        widget.gameMode == ChessGameMode.vsAi &&
        currentTurn == ChessPlayer.black) {
      _runAiTurn();
    }
  }

  Future<void> _runAiTurn() async {
    setState(() => isAiThinking = true);
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted || isGameOver) return;

    ChessMove? aiMove = ChessEngine.findBestMove(
      board,
      ChessPlayer.black,
      lastMove,
      widget.aiDifficulty,
    );

    if (mounted) {
      setState(() => isAiThinking = false);
      if (aiMove != null) {
        _executeMove(aiMove.fRow, aiMove.fCol, aiMove.tRow, aiMove.tCol);
      }
    }
  }

  void _showHint() {
    if (isGameOver || isAiThinking) return;
    ChessMove? best = ChessEngine.findBestMove(
      board,
      currentTurn,
      lastMove,
      ChessDifficulty.medium,
    );
    if (best != null) {
      setState(() => hintMove = best);
    }
  }

  void _undoMove() {
    if (isAiThinking || isGameOver) return;
    if (history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('더 이상 무를 수 없습니다.'),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    setState(() {
      int steps = (widget.gameMode == ChessGameMode.vsAi &&
          currentTurn == ChessPlayer.white &&
          history.length >= 2)
          ? 2
          : 1;

      ChessGameState prevState = history.removeLast();
      if (moveLog.isNotEmpty) moveLog.removeLast();
      if (steps == 2) {
        prevState = history.removeLast();
        if (moveLog.isNotEmpty) moveLog.removeLast();
      }

      board = prevState.board;
      currentTurn = prevState.turn;
      lastMove = prevState.lastMove;
      isGameOver = prevState.isGameOver;
      gameOverMessage = prevState.gameOverMessage;
      capturedByWhite = prevState.capturedByWhite;
      capturedByBlack = prevState.capturedByBlack;
      hintMove = null;
      selectedPos = null;
    });
  }

  void _onSquareTap(int row, int col) {
    if (isGameOver || isAiThinking) return;
    if (widget.gameMode == ChessGameMode.vsAi &&
        currentTurn == ChessPlayer.black) return;

    ChessPiece? tapped = board[row][col];
    if (selectedPos != null) {
      int fRow = selectedPos![0];
      int fCol = selectedPos![1];
      if (fRow == row && fCol == col) {
        setState(() => selectedPos = null);
        return;
      }
      if (ChessEngine.isValidMove(
          board, fRow, fCol, row, col, currentTurn, lastMove)) {
        _executeMove(fRow, fCol, row, col);
        return;
      }
    }

    if (tapped != null && tapped.player == currentTurn) {
      setState(() => selectedPos = [row, col]);
    } else {
      setState(() => selectedPos = null);
    }
  }

  Widget _buildScoreBar(
      String label,
      List<ChessPiece> captured,
      int advantage,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      color: Colors.grey[850],
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                captured.map((p) => p.symbol).join(' '),
                style: const TextStyle(color: Colors.white70, fontSize: 18),
              ),
            ),
          ),
          if (advantage > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.blueAccent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '+$advantage',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int whiteMat = _materialScore(capturedByWhite);
    int blackMat = _materialScore(capturedByBlack);
    String modeLabel = widget.gameMode == ChessGameMode.vsAi ? 'AI' : '흑색';
    String scoreHeader = widget.gameMode == ChessGameMode.vsAi
        ? 'AI 누적 전적  ${ChessStats.aiWins}승  ${ChessStats.aiDraws}무  ${ChessStats.aiLosses}패'
        : '2인 누적 전적  백 ${ChessStats.pvpWhiteWins}  :  무 ${ChessStats.pvpDraws}  :  흑 ${ChessStats.pvpBlackWins}';

    return Scaffold(
      backgroundColor: Colors.grey[900],
      appBar: AppBar(
        title: Text(
          isGameOver
              ? gameOverMessage
              : (isAiThinking
              ? 'AI 생각 중...'
              : (currentTurn == ChessPlayer.white
              ? '백색 턴'
              : '$modeLabel 턴')),
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        backgroundColor: Colors.grey[850],
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 32),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.lightbulb_outline,
                color: Colors.yellow, size: 28),
            tooltip: '최적의 수 힌트',
            onPressed: _showHint,
          ),
          IconButton(
            icon: const Icon(Icons.undo, color: Colors.white, size: 28),
            tooltip: '한 수 무르기',
            onPressed: _undoMove,
          ),
          IconButton(
            icon: const Icon(Icons.flag_outlined,
                color: Colors.redAccent, size: 28),
            tooltip: '기권하기',
            onPressed: isGameOver ? null : _confirmResign,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white, size: 28),
            tooltip: '새 게임',
            onPressed: () => setState(() => initializeBoard()),
          ),
        ],
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              scoreHeader,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _buildScoreBar(modeLabel, capturedByBlack, blackMat - whiteMat),
          const SizedBox(height: 8),
          Stack(
            alignment: Alignment.center,
            children: [
              AspectRatio(
                aspectRatio: 1.0,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 64,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 8),
                  itemBuilder: (context, index) {
                    int row = index ~/ 8;
                    int col = index % 8;
                    return _buildSquare(row, col, (row + col) % 2 == 0);
                  },
                ),
              ),
              if (isGameOver)
                Container(
                  color: Colors.black87,
                  padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        gameOverMessage,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (finishedRecord != null)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white70),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChessReplayScreen(
                                      record: finishedRecord!),
                                ),
                              ),
                              child: const Text('복기하기'),
                            ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue),
                            onPressed: () => setState(() => initializeBoard()),
                            child: const Text(
                              '다시 하기',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildScoreBar('백색 (나)', capturedByWhite, whiteMat - blackMat),
        ],
      ),
    );
  }

  Widget _buildSquare(int row, int col, bool isLightSquare) {
    ChessPiece? piece = board[row][col];

    bool isLastMoveSquare = ChessSettings.showLastMove &&
        lastMove != null &&
        ((lastMove!.fRow == row && lastMove!.fCol == col) ||
            (lastMove!.tRow == row && lastMove!.tCol == col));

    bool isHintSquare = hintMove != null &&
        ((hintMove!.fRow == row && hintMove!.fCol == col) ||
            (hintMove!.tRow == row && hintMove!.tCol == col));

    bool isSelected = selectedPos != null &&
        selectedPos![0] == row &&
        selectedPos![1] == col;

    bool isValidTarget = ChessSettings.showValidMoves &&
        selectedPos != null &&
        ChessEngine.isValidMove(
          board,
          selectedPos![0],
          selectedPos![1],
          row,
          col,
          currentTurn,
          lastMove,
        );

    Color baseColor =
    isLightSquare ? const Color(0xFFF0D9B5) : const Color(0xFFB58863);
    if (isLastMoveSquare) {
      baseColor = Color.alphaBlend(Colors.yellow.withOpacity(0.45), baseColor);
    }
    if (isSelected) {
      baseColor = Color.alphaBlend(Colors.blue.withOpacity(0.4), baseColor);
    }

    bool canDrag = !isGameOver &&
        !isAiThinking &&
        piece != null &&
        piece.player == currentTurn &&
        !(widget.gameMode == ChessGameMode.vsAi &&
            currentTurn == ChessPlayer.black);

    return GestureDetector(
      onTap: () => _onSquareTap(row, col),
      child: DragTarget<List<int>>(
        onWillAccept: (fromPos) {
          if (fromPos == null || isGameOver || isAiThinking) return false;
          return ChessEngine.isValidMove(
            board,
            fromPos[0],
            fromPos[1],
            row,
            col,
            currentTurn,
            lastMove,
          );
        },
        onAccept: (fromPos) => _executeMove(fromPos[0], fromPos[1], row, col),
        builder: (context, candidateData, rejectedData) {
          return Container(
            decoration: BoxDecoration(
              color: baseColor,
              border: isHintSquare
                  ? Border.all(color: Colors.greenAccent, width: 3.5)
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (isValidTarget && piece == null)
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.28),
                      shape: BoxShape.circle,
                    ),
                  ),
                if (isValidTarget && piece != null)
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Colors.redAccent.withOpacity(0.8),
                        width: 3,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                if (piece != null)
                  Draggable<List<int>>(
                    data: [row, col],
                    maxSimultaneousDrags: canDrag ? 1 : 0,
                    childWhenDragging: Container(),
                    feedback: Material(
                      color: Colors.transparent,
                      child: _chessPieceWidget(piece, 56),
                    ),
                    child: _chessPieceWidget(piece, 38),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}