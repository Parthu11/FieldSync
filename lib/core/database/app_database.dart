import 'package:path/path.dart' as paths;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  const AppDatabase(this.factory, {this.directory});

  final DatabaseFactory factory;
  final String? directory;

  Future<Database> openVisits() => _open('field_sync.db', (db, _) async {
    await db.execute('''
        CREATE TABLE visits (
          id TEXT PRIMARY KEY NOT NULL,
          shop_name TEXT NOT NULL,
          outcome TEXT NOT NULL,
          note TEXT NOT NULL,
          photo_path TEXT,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          sync_status TEXT NOT NULL
            CHECK (sync_status IN ('pending', 'syncing', 'synced', 'failed')),
          retry_count INTEGER NOT NULL CHECK (retry_count >= 0),
          last_sync_attempt INTEGER,
          next_retry_at INTEGER,
          synced_at INTEGER,
          last_error TEXT
        )
      ''');
    await db.execute('CREATE INDEX visits_created_at ON visits(created_at)');
    await db.execute(
      'CREATE INDEX visits_retry ON visits(sync_status, next_retry_at)',
    );
  });

  Future<Database> openReceipts() => _open(
    'field_sync_mock.db',
    (db, _) => db.execute('''
      CREATE TABLE receipts (
        visit_id TEXT PRIMARY KEY NOT NULL,
        accepted_at INTEGER NOT NULL
      )
    '''),
  );

  Future<Database> _open(String name, OnDatabaseCreateFn create) async {
    final root = directory ?? await factory.getDatabasesPath();
    return factory.openDatabase(
      paths.join(root, name),
      options: OpenDatabaseOptions(version: 1, onCreate: create),
    );
  }
}
