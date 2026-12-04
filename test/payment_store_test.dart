import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/recurrence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDirectory;
  late String databasePath;
  PaymentStore? store;

  setUp(() async {
    sqfliteFfiInit();
    tempDirectory = await Directory.systemTemp.createTemp('tana_store_test_');
    databasePath = '${tempDirectory.path}/tana.db';
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );
  });

  tearDown(() async {
    await store?.close();
    store = null;
    await tempDirectory.delete(recursive: true);
  });

  test('a fresh month is empty and totals zero', () async {
    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(december.expenses, isEmpty);
    expect(december.totalCents, BigInt.zero);
  });

  test('orders a month by date then id and survives reopen', () async {
    final finDecember = await store!.addPayment(
      name: 'Fin décembre',
      amountCents: 800,
      paidOn: DateTime.utc(2026, 12, 31),
    );
    await store!.addPayment(
      name: 'Novembre',
      amountCents: 9900,
      paidOn: DateTime.utc(2026, 11, 30),
    );
    final firstDecemberFirst = await store!.addPayment(
      name: 'Début décembre, premier',
      amountCents: 120,
      paidOn: DateTime.utc(2026, 12, 1),
    );
    await store!.addPayment(
      name: 'Janvier',
      amountCents: 500,
      paidOn: DateTime.utc(2027, 1, 1),
    );
    final secondDecemberFirst = await store!.addPayment(
      name: 'Début décembre, second',
      amountCents: 30,
      paidOn: DateTime.utc(2026, 12, 1),
    );

    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(
      december.expenses.map((expense) => expense.id),
      <int>[firstDecemberFirst.id, secondDecemberFirst.id, finDecember.id],
    );
    expect(
      december.expenses.map((expense) => expense.name),
      <String>[
        'Début décembre, premier',
        'Début décembre, second',
        'Fin décembre',
      ],
    );
    expect(december.totalCents, BigInt.from(950));

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reopenedDecember = await store!.readMonth(DateTime.utc(2026, 12));
    expect(
      reopenedDecember.expenses.map((expense) => expense.name),
      <String>[
        'Début décembre, premier',
        'Début décembre, second',
        'Fin décembre',
      ],
    );
    expect(
      reopenedDecember.expenses.map(_civilDate),
      <String>['2026-12-01', '2026-12-01', '2026-12-31'],
    );
    expect(
      reopenedDecember.expenses.every((expense) => expense.date.isUtc),
      isTrue,
    );
    expect(reopenedDecember.totalCents, BigInt.from(950));

    final january = await store!.readMonth(DateTime.utc(2027, 1));
    expect(january.expenses.single.name, 'Janvier');
    expect(january.totalCents, BigInt.from(500));

    final november = await store!.readMonth(DateTime.utc(2026, 11));
    expect(november.expenses.single.name, 'Novembre');
    expect(november.totalCents, BigInt.from(9900));
  });

  test('updates only the selected payment and survives reopen', () async {
    final first = await store!.addPayment(
      name: 'Doublon',
      amountCents: 100,
      paidOn: DateTime.utc(2026, 12, 5),
    );
    final second = await store!.addPayment(
      name: 'Doublon',
      amountCents: 200,
      paidOn: DateTime.utc(2026, 12, 5),
    );
    final third = await store!.addPayment(
      name: 'Autre',
      amountCents: 300,
      paidOn: DateTime.utc(2026, 12, 6),
    );

    final updated = await store!.updatePayment(
      id: second.id,
      name: 'Corrigé',
      amountCents: 4250,
      paidOn: DateTime(2026, 12, 5),
    );

    expect(updated.id, second.id);
    expect(updated.name, 'Corrigé');
    expect(updated.amountCents, 4250);
    expect(_civilDate(updated), '2026-12-05');
    expect(updated.paidOn.isUtc, isTrue);

    final december = await store!.readMonth(DateTime.utc(2026, 12));
    expect(
      december.expenses.map((expense) => expense.id),
      <int>[first.id, second.id, third.id],
    );
    expect(
      december.expenses.map((expense) => expense.name),
      <String>['Doublon', 'Corrigé', 'Autre'],
    );
    expect(
      december.expenses.map((expense) => expense.amountCents),
      <int>[100, 4250, 300],
    );
    expect(december.totalCents, BigInt.from(4650));

    await store!.updatePayment(
      id: second.id,
      name: 'Corrigé',
      amountCents: 4250,
      paidOn: DateTime(2027, 1, 1),
    );

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reopenedDecember = await store!.readMonth(DateTime.utc(2026, 12));
    expect(
      reopenedDecember.expenses.map((expense) => expense.id),
      <int>[first.id, third.id],
    );
    expect(
      reopenedDecember.expenses.map((expense) => expense.name),
      <String>['Doublon', 'Autre'],
    );
    expect(
      reopenedDecember.expenses.map(_civilDate),
      <String>['2026-12-05', '2026-12-06'],
    );
    expect(reopenedDecember.totalCents, BigInt.from(400));

    final reopenedJanuary = await store!.readMonth(DateTime.utc(2027, 1));
    expect(reopenedJanuary.expenses.single.id, second.id);
    expect(reopenedJanuary.expenses.single.name, 'Corrigé');
    expect(reopenedJanuary.expenses.single.amountCents, 4250);
    expect(_civilDate(reopenedJanuary.expenses.single), '2027-01-01');
    expect(reopenedJanuary.expenses.single.date.isUtc, isTrue);
    expect(reopenedJanuary.totalCents, BigInt.from(4250));
  });

  test('deletes only the selected payment and survives reopen', () async {
    final kept = await store!.addPayment(
      name: 'Doublon',
      amountCents: 100,
      paidOn: DateTime.utc(2026, 12, 5),
    );
    final removed = await store!.addPayment(
      name: 'Doublon',
      amountCents: 200,
      paidOn: DateTime.utc(2026, 12, 5),
    );

    await store!.deletePayment(removed.id);

    final december = await store!.readMonth(DateTime.utc(2026, 12));
    expect(december.expenses.map((expense) => expense.id), <int>[kept.id]);
    expect(december.expenses.single.name, 'Doublon');
    expect(december.expenses.single.amountCents, 100);
    expect(december.totalCents, BigInt.from(100));

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reopenedDecember = await store!.readMonth(DateTime.utc(2026, 12));
    expect(reopenedDecember.expenses.map((expense) => expense.id), <int>[
      kept.id,
    ]);
    expect(reopenedDecember.totalCents, BigInt.from(100));

    await expectLater(
      store!.updatePayment(
        id: removed.id,
        name: 'Corrigé',
        amountCents: 4250,
        paidOn: DateTime.utc(2026, 12, 5),
      ),
      throwsStateError,
    );
    await expectLater(store!.deletePayment(removed.id), throwsStateError);

    final afterFailures = await store!.readMonth(DateTime.utc(2026, 12));
    expect(afterFailures.expenses.map((expense) => expense.id), <int>[
      kept.id,
    ]);
    expect(afterFailures.expenses.single.name, 'Doublon');
    expect(afterFailures.expenses.single.amountCents, 100);
    expect(afterFailures.totalCents, BigInt.from(100));
  });

  test('sums the exact rows as BigInt beyond the signed 64-bit range',
      () async {
    await store!.addPayment(
      name: 'Presque maximum',
      amountCents: 9223372036854775807,
      paidOn: DateTime.utc(2026, 12, 2),
    );
    await store!.addRecurringCharge(
      kind: RecurringKind.payment,
      name: 'Un centime',
      amountCents: 1,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime.utc(2026, 12, 2),
    );

    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(december.expenses, hasLength(2));
    expect(december.totalCents, BigInt.parse('9223372036854775808'));
  });

  test('preserves a civil date skipped by the current zone across reopen',
      () async {
    await store!.addPayment(
      name: 'Décembre 1994',
      amountCents: 1234,
      paidOn: DateTime.utc(1994, 12, 31),
    );
    await store!.addPayment(
      name: 'Novembre 1994',
      amountCents: 1,
      paidOn: DateTime.utc(1994, 11, 30),
    );
    await store!.addPayment(
      name: 'Janvier 1995',
      amountCents: 2,
      paidOn: DateTime.utc(1995, 1, 1),
    );

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final december = await store!.readMonth(DateTime.utc(1994, 12));

    expect(december.expenses.map((expense) => expense.name), <String>[
      'Décembre 1994',
    ]);
    expect(_civilDate(december.expenses.single), '1994-12-31');
    expect(december.expenses.single.date.isUtc, isTrue);
    expect(december.totalCents, BigInt.from(1234));

    final raw = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(singleInstance: false, readOnly: true),
    );
    try {
      final rows = await raw.query(
        'payments',
        columns: const <String>['paid_on'],
        where: 'name = ?',
        whereArgs: <Object?>['Décembre 1994'],
      );
      expect(rows.single['paid_on'], '1994-12-31');
    } finally {
      await raw.close();
    }
  });

  test('upgrades a populated v1 ledger and projects mixed dates after reopen',
      () async {
    final legacyPath = '${tempDirectory.path}/legacy.db';
    final legacy = await databaseFactoryFfi.openDatabase(
      legacyPath,
      options: OpenDatabaseOptions(
        version: 1,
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
    try {
      await legacy.insert('payments', <String, Object?>{
        'id': 1,
        'name': 'Doublon',
        'amount_cents': 250,
        'paid_on': '2027-02-28',
      });
    } finally {
      await legacy.close();
    }

    await store!.close();
    store = null;
    Future<PaymentStore> openLegacy() =>
        PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
    store = await openLegacy();

    final february = DateTime(2027, 2, 12);
    final retained = await store!.readMonth(february);
    expect(retained.expenses.single, isA<Payment>());
    expect(retained.expenses.single.id, 1);
    expect(retained.expenses.single.date, DateTime.utc(2027, 2, 28));
    expect(retained.totalCents, BigInt.from(250));

    final monthly = await store!.addRecurringCharge(
      kind: RecurringKind.subscription,
      name: 'Doublon',
      amountCents: 1250,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime(2027, 1, 31, 23),
    );
    expect(monthly.id, 1);
    expect(monthly.firstChargeOn, DateTime.utc(2027, 1, 31));
    final yearly = await store!.addRecurringCharge(
      kind: RecurringKind.payment,
      name: 'Annuel',
      amountCents: 100,
      cadence: RecurrenceCadence.yearly,
      firstChargeOn: DateTime.utc(2027, 2, 28),
    );
    await store!.addRecurringCharge(
      kind: RecurringKind.payment,
      name: 'Futur',
      amountCents: 300,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime.utc(2027, 3, 1),
    );
    await store!.addRecurringCharge(
      kind: RecurringKind.subscription,
      name: 'Janvier',
      amountCents: 800,
      cadence: RecurrenceCadence.yearly,
      firstChargeOn: DateTime.utc(2026, 1, 28),
    );

    Future<void> expectFebruaryLedger() async {
      final ledger = await store!.readMonth(february);
      expect(ledger.expenses, [
        isA<Payment>().having((expense) => expense.id, 'id', 1),
        isA<RecurringOccurrence>()
            .having((expense) => expense.id, 'id', monthly.id)
            .having((expense) => expense.charge.kind, 'kind',
                RecurringKind.subscription)
            .having((expense) => expense.charge.cadence, 'cadence',
                RecurrenceCadence.monthly)
            .having((expense) => expense.charge.firstChargeOn, 'anchor',
                DateTime.utc(2027, 1, 31)),
        isA<RecurringOccurrence>()
            .having((expense) => expense.id, 'id', yearly.id)
            .having((expense) => expense.charge.kind, 'kind',
                RecurringKind.payment)
            .having((expense) => expense.charge.cadence, 'cadence',
                RecurrenceCadence.yearly),
      ]);
      expect(ledger.expenses.map((expense) => expense.name),
          ['Doublon', 'Doublon', 'Annuel']);
      expect(ledger.expenses.map(_civilDate), List.filled(3, '2027-02-28'));
      expect(ledger.totalCents, BigInt.from(1600));
    }

    await expectFebruaryLedger();
    await expectFebruaryLedger();
    await store!.close();
    store = null;
    store = await openLegacy();
    await expectFebruaryLedger();

    final march = await store!.readMonth(DateTime.utc(2027, 3));
    expect(march.expenses.map(_civilDate), ['2027-03-01', '2027-03-31']);
    expect(march.expenses.last.name, 'Doublon');
  });
}

String _civilDate(LedgerExpense expense) {
  final date = expense.date;
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
