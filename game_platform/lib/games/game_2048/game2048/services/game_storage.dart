import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/game_record.dart';
import '../models/game_stats.dart';
import '../models/game_state.dart';

/// 기기 안에 진행 중인 판과 최고 점수를 저장한다.
///
/// 한 기기에서 계정이 바뀔 수 있으므로 모든 키에 userId를 붙여 사용자별로 분리한다.
class GameStorage {
  const GameStorage();

  String _key(String userId, String name) => 'game2048.$userId.$name';

  Future<GameState?> loadState(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, 'state'));
    if (raw == null) return null;
    try {
      return GameState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // 저장 형식이 깨졌으면 새 게임으로 시작한다.
      return null;
    }
  }

  Future<void> saveState(String userId, GameState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId, 'state'), jsonEncode(state.toJson()));
  }

  Future<int> loadBest(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_key(userId, 'best')) ?? 0;
  }

  Future<void> saveBest(String userId, int best) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(userId, 'best'), best);
  }

  /// 아이템 사용판만의 최고 점수 (일반판 최고 점수와 따로 센다).
  Future<int> loadItemBest(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_key(userId, 'itemBest')) ?? 0;
  }

  Future<void> saveItemBest(String userId, int best) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(userId, 'itemBest'), best);
  }

  /// 보유 중인 타일 브레이커 개수. 판이 바뀌어도 유지되는 인벤토리다.
  Future<int> loadBreakers(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_key(userId, 'breakers')) ?? 0;
  }

  Future<void> saveBreakers(String userId, int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key(userId, 'breakers'), count);
  }

  /// 마지막으로 주사위를 굴린 날짜 키 (DiceService.dateKey)
  Future<String?> loadLastRoll(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key(userId, 'lastRoll'));
  }

  Future<void> clearLastRoll(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(userId, 'lastRoll'));
  }

  Future<void> saveLastRoll(String userId, String dateKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(userId, 'lastRoll'), dateKey);
  }

  /// 이번 판에서 아이템(되돌리기, 타일 브레이커)을 썼는지. 쓴 판은 "아이템 사용판"으로 따로 집계한다.
  Future<bool> loadItemUsed(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(userId, 'itemUsed')) ?? false;
  }

  Future<void> saveItemUsed(String userId, bool used) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(userId, 'itemUsed'), used);
  }

  /// 지금까지 끝난(또는 그만둔) 판들의 결과. 통계의 바탕이다.
  Future<List<GameResult>> loadResults(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, 'results'));
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => GameResult.fromJson(e as List<dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveResults(String userId, List<GameResult> results) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, 'results'),
      jsonEncode(results.map((r) => r.toJson()).toList()),
    );
  }

  /// 진행 중인 판의 이동 기록. 이어하기를 해도 분석할 수 있도록 판과 함께 저장한다.
  Future<List<MoveRecord>> loadHistory(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, 'history'));
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((m) => MoveRecord.fromJson(m as List<dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(String userId, List<MoveRecord> history) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, 'history'),
      jsonEncode(history.map((m) => m.toJson()).toList()),
    );
  }

  /// 가장 최근에 끝난(또는 그만둔) 판의 전체 기록. 분석 화면에서 되짚어 본다.
  Future<GameRecord?> loadLastRecord(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, 'lastRecord'));
    if (raw == null) return null;
    try {
      return GameRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastRecord(String userId, GameRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, 'lastRecord'),
      jsonEncode(record.toJson()),
    );
  }
}
