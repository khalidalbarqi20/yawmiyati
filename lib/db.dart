import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'models.dart';

/// يزيد رقمه عند أي تغيير في البيانات عشان الشاشات تعيد التحميل.
final ValueNotifier<int> dataVersion = ValueNotifier<int>(0);

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();
  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'yawmiyati.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: (d, v) async {
        await d.execute('''
          CREATE TABLE tasks(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            description TEXT,
            category TEXT NOT NULL,
            hour INTEGER NOT NULL,
            minute INTEGER NOT NULL,
            start_date TEXT NOT NULL,
            end_date TEXT,
            repeat_type TEXT NOT NULL,
            repeat_days TEXT,
            question TEXT,
            enabled INTEGER NOT NULL DEFAULT 1,
            deleted INTEGER NOT NULL DEFAULT 0,
            tz TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await d.execute('''
          CREATE TABLE task_responses(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            task_id INTEGER NOT NULL,
            date TEXT NOT NULL,
            status TEXT NOT NULL,
            reason TEXT,
            postponed_to TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            UNIQUE(task_id, date)
          )
        ''');
      },
    );
  }

  String _now() => DateTime.now().toIso8601String();

  /// كل المهام غير المحذوفة (المعطّلة تظهر في قائمة المهام).
  Future<List<Task>> allTasks() async {
    final d = await db;
    final rows = await d.query('tasks', where: 'deleted = 0', orderBy: 'hour, minute');
    return rows.map(Task.fromMap).toList();
  }

  Future<int> insertTask(Task t) async {
    final d = await db;
    final now = _now();
    return d.insert('tasks', {
      ...t.toMap(),
      'tz': DateTime.now().timeZoneName,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateTask(Task t) async {
    final d = await db;
    await d.update(
      'tasks',
      {...t.toMap(), 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [t.id],
    );
  }

  Future<void> setEnabled(int id, bool enabled) async {
    final d = await db;
    await d.update(
      'tasks',
      {'enabled': enabled ? 1 : 0, 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// حذف ناعم: المهمة تختفي لكن سجلها التاريخي يبقى.
  Future<void> softDelete(int id) async {
    final d = await db;
    await d.update(
      'tasks',
      {'deleted': 1, 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<Map<int, TaskResponse>> responsesForDate(String date) async {
    final d = await db;
    final rows = await d.query('task_responses', where: 'date = ?', whereArgs: [date]);
    return {
      for (final r in rows)
        r['task_id'] as int: TaskResponse(
          taskId: r['task_id'] as int,
          date: r['date'] as String,
          status: r['status'] as String,
          reason: r['reason'] as String?,
          postponedTo: r['postponed_to'] as String?,
        ),
    };
  }

  Future<void> saveResponse(
    int taskId,
    String date,
    String status, {
    String? reason,
    String? postponedTo,
  }) async {
    final d = await db;
    final now = _now();
    final existing = await d.query(
      'task_responses',
      where: 'task_id = ? AND date = ?',
      whereArgs: [taskId, date],
    );
    final values = {
      'status': status,
      'reason': reason,
      'postponed_to': postponedTo,
      'updated_at': now,
    };
    if (existing.isEmpty) {
      await d.insert('task_responses', {
        'task_id': taskId,
        'date': date,
        'created_at': now,
        ...values,
      });
    } else {
      await d.update(
        'task_responses',
        values,
        where: 'task_id = ? AND date = ?',
        whereArgs: [taskId, date],
      );
    }
  }
}
