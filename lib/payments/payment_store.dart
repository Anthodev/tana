import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:sqflite/sqflite.dart';

import 'dashboard_icons.dart';
import 'expense_source.dart';
import 'payment.dart';
import 'recurrence.dart';

class PaymentStore {
  PaymentStore._(this._database);

  static const String _table = 'payments';
  static const String _recurringTable = 'recurring_charges';
  static const String _preferencesTable = 'ledger_preferences';
  static const String _appearanceTable = 'appearance_preferences';
  static const String _sourcesTable = 'expense_sources';
  static const String _sourceLogosTable = 'selected_source_logos';
  static const int _schemaVersion = 8;

  final Database _database;

  static Future<PaymentStore> open({
    required DatabaseFactory factory,
    required String path,
  }) async {
    final database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (database, version) async {
          await database.execute('''
CREATE TABLE payments(
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
  paid_on TEXT NOT NULL,
  is_preorder INTEGER NOT NULL DEFAULT 0 CHECK(is_preorder IN (0, 1))
)
''');
          await database.execute(
            'CREATE INDEX payments_paid_on ON payments(paid_on)',
          );
          await _createRecurringCharges(database);
          await _createLedgerPreferences(database);
          await _createAppearancePreferences(database);
          await _createExpenseSources(database);
          await _addSourceLogo(database);
          await _createSelectedSourceLogos(database);
          await _addSourceFavorite(database);
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createRecurringCharges(database);
          if (oldVersion < 3) {
            await database.execute(
              'ALTER TABLE payments ADD COLUMN is_preorder '
              'INTEGER NOT NULL DEFAULT 0 CHECK(is_preorder IN (0, 1))',
            );
            await _createLedgerPreferences(database);
          }
          if (oldVersion < 4) await _createAppearancePreferences(database);
          if (oldVersion < 5) await _createExpenseSources(database);
          if (oldVersion < 6) await _addSourceLogo(database);
          if (oldVersion < 7) await _createSelectedSourceLogos(database);
          if (oldVersion < 8) await _addSourceFavorite(database);
        },
      ),
    );
    return PaymentStore._(database);
  }

  static Future<void> _createRecurringCharges(Database database) async {
    await database.execute('''
CREATE TABLE recurring_charges(
  id INTEGER PRIMARY KEY,
  kind TEXT NOT NULL CHECK(kind IN ('payment','subscription')),
  name TEXT NOT NULL,
  amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
  cadence TEXT NOT NULL CHECK(cadence IN ('monthly','yearly')),
  first_charge_on TEXT NOT NULL
)
''');
    await database.execute(
      'CREATE INDEX recurring_charges_first_charge_on '
      'ON recurring_charges(first_charge_on)',
    );
  }

  static Future<void> _createLedgerPreferences(Database database) async {
    await database.execute('''
CREATE TABLE ledger_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  include_preorders INTEGER NOT NULL CHECK(include_preorders IN (0, 1))
)
''');
  }

  static Future<void> _createAppearancePreferences(Database database) async {
    await database.execute('''
CREATE TABLE appearance_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  theme_mode TEXT NOT NULL CHECK(theme_mode IN ('system', 'light', 'dark'))
)
''');
  }

  // SQLITE_CONSTRAINT and SQLITE_CONSTRAINT_UNIQUE.
  static const int _sqliteConstraint = 19;
  static const int _sqliteConstraintUnique = 2067;

  static Future<void> _createExpenseSources(Database database) async {
    await database.execute('''
CREATE TABLE expense_sources(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL UNIQUE,
  is_builtin INTEGER NOT NULL CHECK(is_builtin IN (0, 1))
)
''');
    for (final builtIn in BuiltInExpenseSource.values) {
      await database.insert(_sourcesTable, <String, Object?>{
        'id': builtIn.id,
        'name': builtIn.label,
        'name_key': builtIn.label.toLowerCase(),
        'is_builtin': 1,
      });
    }
    for (final table in const <String>[_table, _recurringTable]) {
      await database.execute(
        'ALTER TABLE $table ADD COLUMN source_id INTEGER '
        'REFERENCES $_sourcesTable(id) ON DELETE SET NULL',
      );
      await database.execute('ALTER TABLE $table ADD COLUMN source_name TEXT');
      await database.execute(
        'CREATE INDEX ${table}_source_id ON $table(source_id)',
      );
    }
  }

  static Future<void> _addSourceLogo(Database database) async {
    await database.execute(
      'ALTER TABLE $_sourcesTable ADD COLUMN logo_id TEXT',
    );
  }

  static Future<void> _createSelectedSourceLogos(Database database) async {
    await database.execute('''
CREATE TABLE $_sourceLogosTable(
  id TEXT NOT NULL PRIMARY KEY,
  png BLOB NOT NULL
)
''');
    await database.execute(
      'CREATE INDEX ${_sourcesTable}_logo_id ON $_sourcesTable(logo_id)',
    );
    const pruneUnreferencedLogo =
        '''
  DELETE FROM $_sourceLogosTable
  WHERE id = OLD.logo_id
    AND NOT EXISTS (
      SELECT 1 FROM $_sourcesTable WHERE logo_id = OLD.logo_id
    );
''';
    await database.execute('''
CREATE TRIGGER prune_source_logo_after_update
AFTER UPDATE OF logo_id ON $_sourcesTable
WHEN OLD.logo_id IS NOT NULL AND NEW.logo_id IS NOT OLD.logo_id
BEGIN
$pruneUnreferencedLogo
END
''');
    await database.execute('''
CREATE TRIGGER prune_source_logo_after_delete
AFTER DELETE ON $_sourcesTable
WHEN OLD.logo_id IS NOT NULL
BEGIN
$pruneUnreferencedLogo
END
''');
  }

  static Future<void> _addSourceFavorite(Database database) async {
    await database.execute(
      'ALTER TABLE $_sourcesTable ADD COLUMN is_favorite INTEGER NOT NULL '
      'DEFAULT 0 CHECK(is_favorite IN (0, 1))',
    );
  }

  Future<List<ExpenseSource>> listSources() async {
    final rows = await _database.query(
      _sourcesTable,
      columns: const <String>[
        'id',
        'name',
        'is_builtin',
        'logo_id',
        'is_favorite',
      ],
      orderBy: 'is_favorite DESC, is_builtin, '
          'CASE WHEN is_builtin = 0 THEN name_key END, id',
    );
    return <ExpenseSource>[
      for (final row in rows)
        ExpenseSource(
          id: row['id'] as int,
          name: row['name'] as String,
          isBuiltIn: row['is_builtin'] == 1,
          logoId: row['logo_id'] as String?,
          isFavorite: row['is_favorite'] == 1,
        ),
    ];
  }

  Future<bool> setSourceFavorite(int id, {required bool isFavorite}) async {
    final updated = await _database.update(
      _sourcesTable,
      <String, Object?>{'is_favorite': isFavorite ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return updated > 0;
  }

  Future<ExpenseSource> createSource(
    String name, {
    String? logoId,
    Uint8List? logoBytes,
  }) async {
    final label = name.trim();
    if (label.isEmpty) {
      throw const SourceNameException(SourceNameProblem.blank);
    }
    try {
      final id = await _writeSourceLogo(logoId, logoBytes, (database) {
        return database.insert(_sourcesTable, <String, Object?>{
          'name': label,
          'name_key': label.toLowerCase(),
          'is_builtin': 0,
          'logo_id': logoId,
        });
      });
      return ExpenseSource(
        id: id,
        name: label,
        isBuiltIn: false,
        logoId: logoId,
      );
    } on DatabaseException catch (error) {
      final resultCode = error.getResultCode();
      if (resultCode != _sqliteConstraint &&
          resultCode != _sqliteConstraintUnique) {
        rethrow;
      }
      if (error.isUniqueConstraintError('$_sourcesTable.name_key')) {
        throw const SourceNameException(SourceNameProblem.duplicate);
      }
      rethrow;
    }
  }

  Future<bool> updateCustomSourceLogo(
    int id, {
    required String? logoId,
    Uint8List? logoBytes,
  }) async {
    final updated = await _writeSourceLogo(logoId, logoBytes, (database) {
      return database.update(
        _sourcesTable,
        <String, Object?>{'logo_id': logoId},
        where: 'id = ? AND is_builtin = 0',
        whereArgs: <Object?>[id],
      );
    });
    return updated > 0;
  }

  Future<int> _writeSourceLogo(
    String? logoId,
    Uint8List? logoBytes,
    Future<int> Function(DatabaseExecutor) write,
  ) {
    if (logoId == null || !DashboardIcon.isStoredId(logoId)) {
      if (logoBytes != null) {
        throw ArgumentError('Logo bytes require a Dashboard Icons ID.');
      }
      return write(_database);
    }
    if (logoBytes != null && logoBytes.isEmpty) {
      throw ArgumentError('Logo bytes must not be empty.');
    }

    return _database.transaction((transaction) async {
      final result = await write(transaction);
      if (result == 0) return result;

      if (logoBytes != null) {
        await transaction.insert(_sourceLogosTable, <String, Object?>{
          'id': logoId,
          'png': logoBytes,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      } else {
        final rows = await transaction.query(
          _sourceLogosTable,
          columns: const <String>['id'],
          where: 'id = ?',
          whereArgs: <Object?>[logoId],
        );
        if (rows.isEmpty) {
          throw ArgumentError('A downloaded logo requires local PNG bytes.');
        }
      }
      return result;
    });
  }

  Future<Uint8List?> loadSourceLogo(String logoId) async {
    if (!DashboardIcon.isStoredId(logoId)) return null;
    final rows = await _database.query(
      _sourceLogosTable,
      columns: const <String>['png'],
      where: 'id = ?',
      whereArgs: <Object?>[logoId],
    );
    return rows.isEmpty ? null : rows.single['png'] as Uint8List;
  }

  Future<bool> deleteCustomSource(int id) async {
    final removed = await _database.delete(
      _sourcesTable,
      where: 'id = ? AND is_builtin = 0',
      whereArgs: <Object?>[id],
    );
    return removed > 0;
  }

  Future<Payment> addPayment({
    required String name,
    required int amountCents,
    required DateTime date,
    bool isPreorder = false,
    ExpenseSource? source,
  }) async {
    final civilDate = DateTime.utc(date.year, date.month, date.day);
    final id = await _database.insert(_table, <String, Object?>{
      'name': name,
      'amount_cents': amountCents,
      'paid_on': _dateKey(civilDate),
      'is_preorder': isPreorder ? 1 : 0,
      'source_id': source?.id,
      'source_name': source?.name,
    });
    return Payment(
      id: id,
      name: name,
      amountCents: amountCents,
      date: civilDate,
      isPreorder: isPreorder,
      sourceId: source?.id,
      sourceName: source?.name,
    );
  }

  Future<RecurringCharge> addRecurringCharge({
    required RecurringKind kind,
    required String name,
    required int amountCents,
    required RecurrenceCadence cadence,
    required DateTime firstChargeOn,
    ExpenseSource? source,
  }) async {
    final civilDate = DateTime.utc(
      firstChargeOn.year,
      firstChargeOn.month,
      firstChargeOn.day,
    );
    final id = await _database.insert(_recurringTable, <String, Object?>{
      'kind': kind.name,
      'name': name,
      'amount_cents': amountCents,
      'cadence': cadence.name,
      'first_charge_on': _dateKey(civilDate),
      'source_id': source?.id,
      'source_name': source?.name,
    });
    return RecurringCharge(
      id: id,
      kind: kind,
      name: name,
      amountCents: amountCents,
      cadence: cadence,
      firstChargeOn: civilDate,
      sourceId: source?.id,
      sourceName: source?.name,
    );
  }

  Future<Payment> updatePayment({
    required Payment payment,
    required String name,
    required int amountCents,
    required DateTime date,
  }) async {
    final civilDate = DateTime.utc(date.year, date.month, date.day);
    return _database.transaction((transaction) async {
      final updated = await transaction.update(
        _table,
        <String, Object?>{
          'name': name,
          'amount_cents': amountCents,
          'paid_on': _dateKey(civilDate),
        },
        where: 'id = ?',
        whereArgs: <Object?>[payment.id],
      );
      if (updated == 0) {
        throw StateError('Payment ${payment.id} does not exist.');
      }
      final rows = await transaction.query(
        _table,
        columns: const <String>[
          'id',
          'is_preorder',
          'source_id',
          'source_name',
        ],
        where: 'id = ?',
        whereArgs: <Object?>[payment.id],
      );
      final row = rows.single;
      return Payment(
        id: row['id'] as int,
        name: name,
        amountCents: amountCents,
        date: civilDate,
        isPreorder: row['is_preorder'] == 1,
        sourceId: row['source_id'] as int?,
        sourceName: row['source_name'] as String?,
      );
    });
  }

  Future<bool> readIncludePreorders() async {
    final rows = await _database.query(
      _preferencesTable,
      columns: const <String>['include_preorders'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
    if (rows.isEmpty) return true;
    return rows.single['include_preorders'] == 1;
  }

  Future<void> setIncludePreorders(bool include) async {
    await _database.insert(_preferencesTable, <String, Object?>{
      'id': 1,
      'include_preorders': include ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<ThemeMode> readThemeMode() async {
    final rows = await _database.query(
      _appearanceTable,
      columns: const <String>['theme_mode'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
    if (rows.isEmpty) return ThemeMode.system;
    return ThemeMode.values.byName(rows.single['theme_mode'] as String);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _database.insert(_appearanceTable, <String, Object?>{
      'id': 1,
      'theme_mode': mode.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deletePayment(int id) async {
    final deleted = await _database.delete(
      _table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (deleted == 0) {
      throw StateError('Payment $id does not exist.');
    }
  }

  Future<MonthExpenses> readMonth(DateTime month) async {
    final first = DateTime.utc(month.year, month.month, 1);
    final lastKey = _dateKey(DateTime.utc(month.year, month.month + 1, 0));
    final rows = await _database.rawQuery(
      '''
SELECT id, name, amount_cents, paid_on AS civil_on, is_preorder,
       source_id, source_name, NULL AS kind, NULL AS cadence
FROM payments
WHERE paid_on >= ? AND paid_on <= ?
UNION ALL
SELECT id, name, amount_cents, first_charge_on AS civil_on, 0 AS is_preorder,
       source_id, source_name, kind, cadence
FROM recurring_charges
WHERE first_charge_on <= ?
''',
      <Object?>[_dateKey(first), lastKey, lastKey],
    );

    final expenses = <LedgerExpense>[];
    final preorders = <Payment>[];
    var expenseTotal = BigInt.zero;
    var preorderTotal = BigInt.zero;
    for (final row in rows) {
      final id = row['id'] as int;
      final name = row['name'] as String;
      final amountCents = row['amount_cents'] as int;
      final civilDate = _dateFromKey(row['civil_on'] as String);
      final sourceId = row['source_id'] as int?;
      final sourceName = row['source_name'] as String?;
      final kind = row['kind'] as String?;
      if (kind == null) {
        final isPreorder = row['is_preorder'] == 1;
        if (isPreorder) {
          preorders.add(
            Payment(
              id: id,
              name: name,
              amountCents: amountCents,
              date: civilDate,
              isPreorder: true,
              sourceId: sourceId,
              sourceName: sourceName,
            ),
          );
          preorderTotal += BigInt.from(amountCents);
          continue;
        }
        expenses.add(
          Payment(
            id: id,
            name: name,
            amountCents: amountCents,
            date: civilDate,
            sourceId: sourceId,
            sourceName: sourceName,
          ),
        );
      } else {
        final charge = RecurringCharge(
          id: id,
          kind: RecurringKind.values.byName(kind),
          name: name,
          amountCents: amountCents,
          cadence: RecurrenceCadence.values.byName(row['cadence'] as String),
          firstChargeOn: civilDate,
          sourceId: sourceId,
          sourceName: sourceName,
        );
        final due = charge.dueOnIn(first);
        if (due == null) continue;
        expenses.add(RecurringOccurrence(charge: charge, date: due));
      }
      expenseTotal += BigInt.from(amountCents);
    }
    expenses.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      if (a is Payment && b is RecurringOccurrence) return -1;
      if (a is RecurringOccurrence && b is Payment) return 1;
      return a.id.compareTo(b.id);
    });
    preorders.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return a.id.compareTo(b.id);
    });
    return MonthExpenses(
      expenses: expenses,
      preorders: preorders,
      expenseTotalCents: expenseTotal,
      preorderTotalCents: preorderTotal,
    );
  }

  Future<void> close() {
    return _database.close();
  }

  static String _dateKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static DateTime _dateFromKey(String value) {
    final parts = value.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }
}
