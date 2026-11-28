import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/document_item.dart';

class LocalDatabaseService {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, 'infinite_documents_reader.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE favorites (
            path TEXT PRIMARY KEY
          )
        ''');
        await db.execute('''
          CREATE TABLE reading_progress (
            path TEXT PRIMARY KEY,
            last_page INTEGER NOT NULL DEFAULT 1,
            scroll_offset REAL NOT NULL DEFAULT 0.0,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE recycle_bin (
            trashed_path TEXT PRIMARY KEY,
            original_path TEXT NOT NULL,
            name TEXT NOT NULL,
            size INTEGER NOT NULL,
            deleted_at INTEGER NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  static Future<Set<String>> getFavorites() async {
    final db = await database;
    final rows = await db.query('favorites');
    return rows.map((r) => r['path'] as String).toSet();
  }

  static Future<void> setFavorite(String path, bool favorite) async {
    final db = await database;
    if (favorite) {
      await db.insert('favorites', {'path': path},
          conflictAlgorithm: ConflictAlgorithm.replace);
    } else {
      await db.delete('favorites', where: 'path = ?', whereArgs: [path]);
    }
  }

  static Future<void> updatePathReferences(String oldPath, String newPath) async {
    final db = await database;
    await db.update('favorites', {'path': newPath},
        where: 'path = ?', whereArgs: [oldPath]);
    await db.update('reading_progress', {'path': newPath},
        where: 'path = ?', whereArgs: [oldPath]);
  }

  static Future<void> saveProgress(String path, int page, double offset) async {
    final db = await database;
    await db.insert(
      'reading_progress',
      {
        'path': path,
        'last_page': page,
        'scroll_offset': offset,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<({int page, double offset})> getProgress(String path) async {
    final db = await database;
    final rows = await db.query('reading_progress',
        where: 'path = ?', whereArgs: [path], limit: 1);
    if (rows.isEmpty) return (page: 1, offset: 0.0);
    return (
      page: (rows.first['last_page'] as int?) ?? 1,
      offset: (rows.first['scroll_offset'] as num?)?.toDouble() ?? 0.0,
    );
  }

  static Future<void> addToRecycleBin(RecycleBinItem item) async {
    final db = await database;
    await db.insert(
      'recycle_bin',
      {
        'trashed_path': item.trashedPath,
        'original_path': item.originalPath,
        'name': item.name,
        'size': item.size,
        'deleted_at': item.deletedAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<List<RecycleBinItem>> getRecycleBinItems() async {
    final db = await database;
    final rows = await db.query('recycle_bin', orderBy: 'deleted_at DESC');
    return rows
        .map((r) => RecycleBinItem(
              trashedPath: r['trashed_path'] as String,
              originalPath: r['original_path'] as String,
              name: r['name'] as String,
              size: r['size'] as int,
              deletedAt:
                  DateTime.fromMillisecondsSinceEpoch(r['deleted_at'] as int),
            ))
        .toList();
  }

  static Future<void> removeFromRecycleBin(String trashedPath) async {
    final db = await database;
    await db.delete('recycle_bin',
        where: 'trashed_path = ?', whereArgs: [trashedPath]);
  }
}
