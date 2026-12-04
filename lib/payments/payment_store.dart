import 'package:sqflite/sqflite.dart';

import 'payment.dart';
import 'recurrence.dart';

class PaymentStore {
  PaymentStore._(this._database);

  static const String _table = 'payments';
  static const String _recurringTable = 'recurring_charges';
  static const int _schemaVersion = 2;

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
  paid_on TEXT NOT NULL
)
''');
          await database.execute(
            'CREATE INDEX payments_paid_on ON payments(paid_on)',
          );
          await _createRecurringCharges(database);
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createRecurringCharges(database);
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

  Future<Payment> addPayment({
    required String name,
    required int amountCents,
    required DateTime paidOn,
  }) async {
    final civilDate = DateTime.utc(paidOn.year, paidOn.month, paidOn.day);
    final id = await _database.insert(_table, <String, Object?>{
      'name': name,
      'amount_cents': amountCents,
      'paid_on': _dateKey(civilDate),
    });
    return Payment(
      id: id,
      name: name,
      amountCents: amountCents,
      paidOn: civilDate,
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
    required int id,
    required String name,
    required int amountCents,
    required DateTime paidOn,
  }) async {
    final civilDate = DateTime.utc(paidOn.year, paidOn.month, paidOn.day);
    final updated = await _database.update(
      _table,
      <String, Object?>{
        'name': name,
        'amount_cents': amountCents,
        'paid_on': _dateKey(civilDate),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (updated == 0) {
      throw StateError('Payment $id does not exist.');
    }
    return Payment(
      id: id,
      name: name,
      amountCents: amountCents,
      paidOn: civilDate,
    );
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
    final rows = await _database.rawQuery('''
SELECT id, name, amount_cents, paid_on AS civil_on, NULL AS kind, NULL AS cadence
FROM payments
WHERE paid_on >= ? AND paid_on <= ?
UNION ALL
SELECT id, name, amount_cents, first_charge_on AS civil_on, kind, cadence
FROM recurring_charges
WHERE first_charge_on <= ?
''', <Object?>[_dateKey(first), lastKey, lastKey]);

    final expenses = <LedgerExpense>[];
    var total = BigInt.zero;
    for (final row in rows) {
      final id = row['id'] as int;
      final name = row['name'] as String;
      final amountCents = row['amount_cents'] as int;
      final civilDate = _dateFromKey(row['civil_on'] as String);
      final kind = row['kind'] as String?;
      if (kind == null) {
        expenses.add(
          Payment(id: id, name: name, amountCents: amountCents, paidOn: civilDate),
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
      total += BigInt.from(amountCents);
    }
    expenses.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      if (a is Payment && b is RecurringOccurrence) return -1;
      if (a is RecurringOccurrence && b is Payment) return 1;
      return a.id.compareTo(b.id);
    });
    return MonthExpenses(expenses: expenses, totalCents: total);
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
