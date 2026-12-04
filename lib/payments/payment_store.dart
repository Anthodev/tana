import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:sqflite/sqflite.dart';

import 'payment.dart';
import 'recurrence.dart';

class PaymentStore {
  PaymentStore._(this._database);

  static const String _table = 'payments';
  static const String _recurringTable = 'recurring_charges';
  static const String _preferencesTable = 'ledger_preferences';
  static const String _appearanceTable = 'appearance_preferences';
  static const int _schemaVersion = 4;

  final Database _database;

  static Future<PaymentStore> open({
    required DatabaseFactory factory,
    required String path,
  }) async {
    final database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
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

  Future<Payment> addPayment({
    required String name,
    required int amountCents,
    required DateTime date,
    bool isPreorder = false,
  }) async {
    final civilDate = DateTime.utc(date.year, date.month, date.day);
    final id = await _database.insert(_table, <String, Object?>{
      'name': name,
      'amount_cents': amountCents,
      'paid_on': _dateKey(civilDate),
      'is_preorder': isPreorder ? 1 : 0,
    });
    return Payment(
      id: id,
      name: name,
      amountCents: amountCents,
      date: civilDate,
      isPreorder: isPreorder,
    );
  }

  Future<RecurringCharge> addRecurringCharge({
    required RecurringKind kind,
    required String name,
    required int amountCents,
    required RecurrenceCadence cadence,
    required DateTime firstChargeOn,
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
    });
    return RecurringCharge(
      id: id,
      kind: kind,
      name: name,
      amountCents: amountCents,
      cadence: cadence,
      firstChargeOn: civilDate,
    );
  }

  Future<Payment> updatePayment({
    required Payment payment,
    required String name,
    required int amountCents,
    required DateTime date,
  }) async {
    final civilDate = DateTime.utc(date.year, date.month, date.day);
    final updated = await _database.update(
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
    return Payment(
      id: payment.id,
      name: name,
      amountCents: amountCents,
      date: civilDate,
      isPreorder: payment.isPreorder,
    );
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
       NULL AS kind, NULL AS cadence
FROM payments
WHERE paid_on >= ? AND paid_on <= ?
UNION ALL
SELECT id, name, amount_cents, first_charge_on AS civil_on, 0 AS is_preorder,
       kind, cadence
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
