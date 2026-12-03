import 'package:sqflite/sqflite.dart';

import 'payment.dart';

class PaymentStore {
  PaymentStore._(this._database);

  static const String _table = 'payments';
  static const int _schemaVersion = 1;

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
        },
      ),
    );
    return PaymentStore._(database);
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

  /// Orders by payment date, then by save order for payments on the same day.
  Future<MonthPayments> readMonth(DateTime month) async {
    final first = DateTime.utc(month.year, month.month, 1);
    final last = DateTime.utc(month.year, month.month + 1, 0);
    final rows = await _database.query(
      _table,
      columns: const <String>['id', 'name', 'amount_cents', 'paid_on'],
      where: 'paid_on >= ? AND paid_on <= ?',
      whereArgs: <Object?>[_dateKey(first), _dateKey(last)],
      orderBy: 'paid_on ASC, id ASC',
    );

    final payments = <Payment>[];
    var total = BigInt.zero;
    for (final row in rows) {
      final amountCents = row['amount_cents'] as int;
      payments.add(
        Payment(
          id: row['id'] as int,
          name: row['name'] as String,
          amountCents: amountCents,
          paidOn: _dateFromKey(row['paid_on'] as String),
        ),
      );
      total += BigInt.from(amountCents);
    }
    return MonthPayments(payments: payments, totalCents: total);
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
