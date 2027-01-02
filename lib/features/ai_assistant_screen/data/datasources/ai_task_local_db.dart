import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_history_entry_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';

class PendingAiSyncOp {
  final int id;
  final String opType; // UPDATE_STATUS | UPDATE | DELETE | UPSERT
  final int? serverId;
  final Map<String, dynamic> payload;

  const PendingAiSyncOp({
    required this.id,
    required this.opType,
    this.serverId,
    required this.payload,
  });
}

class AiTaskLocalDb {
  static final AiTaskLocalDb _instance = AiTaskLocalDb._internal();
  factory AiTaskLocalDb() => _instance;
  AiTaskLocalDb._internal();

  Database? _db;

  Future<Database> _getDb() async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'scard_ai_assistant.db');
    _db = await openDatabase(
      fullPath,
      version: 3,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE ai_tasks_cache (
            local_key TEXT PRIMARY KEY,
            server_id INTEGER,
            status TEXT,
            payload_json TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE ai_sync_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            op_type TEXT NOT NULL,
            server_id INTEGER,
            payload_json TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE ai_history_cache (
            entry_id INTEGER PRIMARY KEY,
            action TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS ai_sync_queue (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              op_type TEXT NOT NULL,
              server_id INTEGER,
              payload_json TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS ai_history_cache (
              entry_id INTEGER PRIMARY KEY,
              action TEXT NOT NULL,
              payload_json TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
        }
      },
    );
    return _db!;
  }

  Future<void> replaceAllTasks(List<AiTaskModel> tasks) async {
    try {
      final db = await _getDb();
      await db.transaction((txn) async {
        final batch = txn.batch();
        batch.delete('ai_tasks_cache');
        for (final t in tasks) {
          final key = t.id != null
              ? 'srv_${t.id}'
              : (t.clientUuid ?? 'loc_${DateTime.now().microsecondsSinceEpoch}');
          batch.insert(
            'ai_tasks_cache',
            {
              'local_key': key,
              'server_id': t.id,
              'status': t.status,
              'payload_json': jsonEncode(t.toJson()),
              'updated_at': (t.updatedAt ?? DateTime.now()).toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
    } catch (_) {
      // Non-fatal on platforms without local SQLite (e.g. Flutter Web).
    }
  }

  Future<List<AiTaskModel>> loadCachedTasks() async {
    try {
      final db = await _getDb();
      final rows = await db.query('ai_tasks_cache', orderBy: 'updated_at DESC');
      return rows
          .map((r) => AiTaskModel.fromJson(jsonDecode(r['payload_json'] as String) as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> replaceAllHistory(List<AiHistoryEntryModel> entries) async {
    try {
      final db = await _getDb();
      await db.transaction((txn) async {
        final batch = txn.batch();
        batch.delete('ai_history_cache');
        for (final entry in entries) {
          batch.insert(
            'ai_history_cache',
            {
              'entry_id': entry.id,
              'action': entry.normalizedAction,
              'payload_json': jsonEncode(entry.toJson()),
              'created_at': (entry.createdAt ?? DateTime.now()).toUtc().toIso8601String(),
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
      });
    } catch (_) {}
  }

  Future<List<AiHistoryEntryModel>> loadCachedHistory() async {
    try {
      final db = await _getDb();
      final rows = await db.query('ai_history_cache', orderBy: 'created_at DESC');
      return rows
          .map((r) => AiHistoryEntryModel.fromJson(
              jsonDecode(r['payload_json'] as String) as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> enqueueSyncOp({
    required String opType,
    int? serverId,
    Map<String, dynamic> payload = const {},
  }) async {
    try {
      final db = await _getDb();
      await db.insert('ai_sync_queue', {
        'op_type': opType,
        'server_id': serverId,
        'payload_json': jsonEncode(payload),
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<List<PendingAiSyncOp>> getPendingSyncOps() async {
    try {
      final db = await _getDb();
      final rows = await db.query('ai_sync_queue', orderBy: 'id ASC');
      return rows
          .map((r) => PendingAiSyncOp(
                id: r['id'] as int,
                opType: r['op_type'] as String,
                serverId: r['server_id'] as int?,
                payload: jsonDecode(r['payload_json'] as String) as Map<String, dynamic>,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> removeSyncOp(int opId) async {
    try {
      final db = await _getDb();
      await db.delete('ai_sync_queue', where: 'id = ?', whereArgs: [opId]);
    } catch (_) {}
  }
}
