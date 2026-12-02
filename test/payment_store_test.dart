import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_store.dart';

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

    expect(december.payments, isEmpty);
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
      december.payments.map((payment) => payment.id),
      <int>[firstDecemberFirst.id, secondDecemberFirst.id, finDecember.id],
    );
    expect(
      december.payments.map((payment) => payment.name),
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
      reopenedDecember.payments.map((payment) => payment.name),
      <String>[
        'Début décembre, premier',
        'Début décembre, second',
        'Fin décembre',
      ],
    );
    expect(
      reopenedDecember.payments.map(_civilDate),
      <String>['2026-12-01', '2026-12-01', '2026-12-31'],
    );
    expect(
      reopenedDecember.payments.every((payment) => payment.paidOn.isUtc),
      isTrue,
    );
    expect(reopenedDecember.totalCents, BigInt.from(950));

    final january = await store!.readMonth(DateTime.utc(2027, 1));
    expect(january.payments.single.name, 'Janvier');
    expect(january.totalCents, BigInt.from(500));

    final november = await store!.readMonth(DateTime.utc(2026, 11));
    expect(november.payments.single.name, 'Novembre');
    expect(november.totalCents, BigInt.from(9900));
  });

  test('sums the exact rows as BigInt beyond the signed 64-bit range',
      () async {
    await store!.addPayment(
      name: 'Presque maximum',
      amountCents: 9223372036854775807,
      paidOn: DateTime.utc(2026, 12, 2),
    );
    await store!.addPayment(
      name: 'Un centime',
      amountCents: 1,
      paidOn: DateTime.utc(2026, 12, 2),
    );

    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(december.payments, hasLength(2));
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

    expect(december.payments.map((payment) => payment.name), <String>[
      'Décembre 1994',
    ]);
    expect(_civilDate(december.payments.single), '1994-12-31');
    expect(december.payments.single.paidOn.isUtc, isTrue);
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
}

String _civilDate(Payment payment) {
  final date = payment.paidOn;
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
