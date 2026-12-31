import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/payments/currency.dart';
import 'package:tana/payments/expense_source.dart';
import 'package:tana/payments/installment.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/recurrence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDirectory;
  late String databasePath;
  late DateTime clock;
  PaymentStore? store;

  setUp(() async {
    sqfliteFfiInit();
    tempDirectory = await Directory.systemTemp.createTemp('tana_store_test_');
    databasePath = '${tempDirectory.path}/tana.db';
    clock = DateTime(2026, 12, 5);
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
      now: () => clock,
    );
  });

  tearDown(() async {
    await store?.close();
    store = null;
    await tempDirectory.delete(recursive: true);
  });

  test('creates, lists, rejects, and deletes custom sources', () async {
    final fnac = await store!.createSource('  Fnac  ');
    expect(fnac.id, greaterThan(3));
    expect(fnac.name, 'Fnac');
    expect(fnac.isBuiltIn, isFalse);
    expect(fnac.isFavorite, isFalse);
    final builtIns = (await store!.listSources())
        .where((source) => source.isBuiltIn)
        .toList();
    expect(builtIns.map((source) => source.id), <int>[1, 2, 3]);
    expect(builtIns.map((source) => source.name), <String>[
      'Netflix',
      'Spotify',
      'YouTube Premium',
    ]);
    expect(builtIns.every((source) => !source.isFavorite), isTrue);

    var sources = await _customSources(store!);
    expect(sources.map((source) => source.name), <String>['Fnac']);
    expect(sources.single.id, fnac.id);
    expect(sources.single.isBuiltIn, isFalse);

    Future<void> expectProblem(String name, SourceNameProblem problem) async {
      await expectLater(
        store!.createSource(name),
        throwsA(
          isA<SourceNameException>().having(
            (error) => error.problem,
            'problem',
            problem,
          ),
        ),
      );
    }

    await expectProblem('   ', SourceNameProblem.blank);
    await expectProblem('fNaC', SourceNameProblem.duplicate);
    await expectProblem('netflix', SourceNameProblem.duplicate);
    await expectProblem('YouTube Premium', SourceNameProblem.duplicate);
    expect(await _customSources(store!), hasLength(1));

    expect(await store!.deleteCustomSource(1), isFalse);
    expect(await store!.deleteCustomSource(2), isFalse);
    expect(await store!.deleteCustomSource(3), isFalse);
    expect(await store!.deleteCustomSource(999), isFalse);
    expect(await _customSources(store!), hasLength(1));

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    sources = await _customSources(store!);
    expect(sources.single.id, fnac.id);
    expect(sources.single.name, 'Fnac');

    expect(await store!.deleteCustomSource(fnac.id), isTrue);
    expect(await _customSources(store!), isEmpty);
    expect(await store!.deleteCustomSource(fnac.id), isFalse);

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );
    expect(await _customSources(store!), isEmpty);
  });

  test(
    'keeps source snapshots through catalog deletion and totals intact',
    () async {
      const logoId = 'dashboard-icons:fnac';
      final fnac = await store!.createSource(
        'Fnac',
        logoId: logoId,
        logoBytes: Uint8List.fromList([1, 2, 3]),
      );
      final casque = await store!.addPayment(
        name: 'Casque',
        amountCents: 1250,
        date: DateTime.utc(2026, 12, 4),
        source: fnac,
      );
      final subscription = await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Fnac',
        amountCents: 500,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime.utc(2026, 12, 1),
        source: fnac,
      );
      final recurring = await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Fnac',
        amountCents: 300,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime.utc(2026, 12, 2),
        source: fnac,
      );
      final preorder = await store!.addPayment(
        name: 'Fnac',
        amountCents: 2000,
        date: DateTime.utc(2026, 12, 20),
        isPreorder: true,
        source: fnac,
      );

      expect(casque.sourceId, fnac.id);
      expect(casque.sourceName, 'Fnac');
      expect(subscription.sourceId, fnac.id);
      expect(subscription.sourceName, 'Fnac');
      expect(recurring.sourceId, fnac.id);
      expect(recurring.sourceName, 'Fnac');
      expect(preorder.sourceId, fnac.id);
      expect(preorder.sourceName, 'Fnac');

      await store!.close();
      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
      );

      final linked = await store!.readMonth(DateTime.utc(2026, 12));
      expect(linked.totalCents(includePreorders: false), BigInt.from(2050));
      expect(linked.totalCents(includePreorders: true), BigInt.from(4050));
      expect(linked.expenses.map((expense) => expense.amountCents), <int>[
        500,
        300,
        1250,
      ]);
      expect(linked.expenses.whereType<Payment>().single.id, casque.id);
      expect(
        linked.expenses.whereType<RecurringOccurrence>().map(
          (occurrence) => occurrence.charge.id,
        ),
        <int>[subscription.id, recurring.id],
      );
      for (final expense in linked.expenses) {
        if (expense is Payment) {
          expect(expense.sourceId, fnac.id);
          expect(expense.sourceName, 'Fnac');
        } else if (expense is RecurringOccurrence) {
          expect(expense.charge.sourceId, fnac.id);
          expect(expense.sourceName, 'Fnac');
        }
      }
      expect(linked.preorders.single.id, preorder.id);
      expect(linked.preorders.single.amountCents, 2000);
      expect(linked.preorders.single.sourceId, fnac.id);
      expect(linked.preorders.single.sourceName, 'Fnac');

      List<(int, String, int, int?, String?)> ledgerRows(MonthExpenses month) {
        return <(int, String, int, int?, String?)>[
          for (final expense in month.expenses)
            if (expense is Payment)
              (
                expense.id,
                expense.name,
                expense.amountCents,
                expense.sourceId,
                expense.sourceName,
              )
            else if (expense is RecurringOccurrence)
              (
                expense.charge.id,
                expense.charge.name,
                expense.amountCents,
                expense.charge.sourceId,
                expense.sourceName,
              ),
        ];
      }

      final beforePin = ledgerRows(linked);
      expect(await store!.setSourceFavorite(fnac.id, isFavorite: true), isTrue);
      var catalog = await store!.listSources();
      expect(catalog.first.id, fnac.id);
      expect(catalog.first.isFavorite, isTrue);
      final pinned = await store!.readMonth(DateTime.utc(2026, 12));
      expect(ledgerRows(pinned), beforePin);
      expect(pinned.totalCents(includePreorders: false), BigInt.from(2050));
      expect(pinned.totalCents(includePreorders: true), BigInt.from(4050));

      expect(
        await store!.setSourceFavorite(fnac.id, isFavorite: false),
        isTrue,
      );
      catalog = await store!.listSources();
      expect(
        catalog.singleWhere((source) => source.id == fnac.id).isFavorite,
        isFalse,
      );
      final unpinned = await store!.readMonth(DateTime.utc(2026, 12));
      expect(ledgerRows(unpinned), beforePin);
      expect(unpinned.totalCents(includePreorders: false), BigInt.from(2050));
      expect(unpinned.totalCents(includePreorders: true), BigInt.from(4050));

      expect(await store!.setSourceFavorite(fnac.id, isFavorite: true), isTrue);
      expect((await store!.listSources()).first.id, fnac.id);

      expect(await store!.deleteCustomSource(fnac.id), isTrue);
      await store!.close();
      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
      );

      expect(await store!.loadSourceLogo(logoId), isNull);
      final afterDelete = await store!.listSources();
      expect(afterDelete.where((source) => source.id == fnac.id), isEmpty);
      expect(afterDelete.every((source) => source.isBuiltIn), isTrue);
      final december = await store!.readMonth(DateTime.utc(2026, 12));
      expect(december.totalCents(includePreorders: false), BigInt.from(2050));
      expect(december.totalCents(includePreorders: true), BigInt.from(4050));
      expect(december.expenses.map((expense) => expense.name), <String>[
        'Fnac',
        'Fnac',
        'Casque',
      ]);
      expect(december.expenses.map((expense) => expense.amountCents), <int>[
        500,
        300,
        1250,
      ]);
      expect(december.preorders.single.id, preorder.id);
      expect(december.preorders.single.amountCents, 2000);

      final casqueRow = december.expenses.whereType<Payment>().single;
      expect(casqueRow.sourceId, isNull);
      expect(casqueRow.sourceName, 'Fnac');
      final recurringRows = december.expenses
          .whereType<RecurringOccurrence>()
          .toList();
      expect(recurringRows, hasLength(2));
      for (final occurrence in recurringRows) {
        expect(occurrence.charge.sourceId, isNull);
        expect(occurrence.sourceName, 'Fnac');
      }
      expect(december.preorders.single.sourceId, isNull);
      expect(december.preorders.single.sourceName, 'Fnac');

      final updated = await store!.updatePayment(
        payment: casque,
        name: 'Casque audio',
        amountCents: 1250,
        date: DateTime.utc(2026, 12, 4),
      );
      expect(updated.id, casque.id);
      expect(updated.sourceId, isNull);
      expect(updated.sourceName, 'Fnac');
      expect(updated.isPreorder, isFalse);

      final recreated = await store!.createSource('fnac');
      expect(recreated.id, isNot(fnac.id));
      expect(recreated.name, 'fnac');
      expect(recreated.isFavorite, isFalse);
      final catalogAfterRecreate = await store!.listSources();
      expect(
        catalogAfterRecreate.singleWhere((source) => !source.isBuiltIn).id,
        recreated.id,
      );
      expect(
        catalogAfterRecreate
            .singleWhere((source) => source.id == recreated.id)
            .isFavorite,
        isFalse,
      );

      final relinked = await store!.readMonth(DateTime.utc(2026, 12));
      expect(relinked.totalCents(includePreorders: false), BigInt.from(2050));
      expect(relinked.totalCents(includePreorders: true), BigInt.from(4050));
      expect(relinked.expenses.map((expense) => expense.amountCents), <int>[
        500,
        300,
        1250,
      ]);
      expect(relinked.preorders.single.amountCents, 2000);
      expect(relinked.expenses.whereType<Payment>().single.sourceId, isNull);
      expect(
        relinked.expenses.whereType<RecurringOccurrence>().every(
          (occurrence) => occurrence.charge.sourceId == null,
        ),
        isTrue,
      );
      expect(relinked.preorders.single.sourceId, isNull);
    },
  );

  test('a fresh month is empty and totals zero', () async {
    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(december.expenses, isEmpty);
    expect(december.preorders, isEmpty);
    expect(december.totalCents(includePreorders: true), BigInt.zero);
    expect(december.totalCents(includePreorders: false), BigInt.zero);
    expect(await store!.readLedgerPreferences(), defaultLedgerPreferences);
  });

  test('orders a month by date then id and survives reopen', () async {
    final finDecember = await store!.addPayment(
      name: 'Fin décembre',
      amountCents: 800,
      date: DateTime.utc(2026, 12, 31),
    );
    await store!.addPayment(
      name: 'Novembre',
      amountCents: 9900,
      date: DateTime.utc(2026, 11, 30),
    );
    final firstDecemberFirst = await store!.addPayment(
      name: 'Début décembre, premier',
      amountCents: 120,
      date: DateTime.utc(2026, 12, 1),
    );
    await store!.addPayment(
      name: 'Janvier',
      amountCents: 500,
      date: DateTime.utc(2027, 1, 1),
    );
    final secondDecemberFirst = await store!.addPayment(
      name: 'Début décembre, second',
      amountCents: 30,
      date: DateTime.utc(2026, 12, 1),
    );

    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(december.expenses.map((expense) => expense.id), <int>[
      firstDecemberFirst.id,
      secondDecemberFirst.id,
      finDecember.id,
    ]);
    expect(december.expenses.map((expense) => expense.name), <String>[
      'Début décembre, premier',
      'Début décembre, second',
      'Fin décembre',
    ]);
    expect(december.preorders, isEmpty);
    expect(december.totalCents(includePreorders: true), BigInt.from(950));

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reopenedDecember = await store!.readMonth(DateTime.utc(2026, 12));
    expect(reopenedDecember.expenses.map((expense) => expense.name), <String>[
      'Début décembre, premier',
      'Début décembre, second',
      'Fin décembre',
    ]);
    expect(reopenedDecember.expenses.map(_civilDate), <String>[
      '2026-12-01',
      '2026-12-01',
      '2026-12-31',
    ]);
    expect(
      reopenedDecember.expenses.every((expense) => expense.date.isUtc),
      isTrue,
    );
    expect(
      reopenedDecember.totalCents(includePreorders: true),
      BigInt.from(950),
    );

    final january = await store!.readMonth(DateTime.utc(2027, 1));
    expect(january.expenses.single.name, 'Janvier');
    expect(january.totalCents(includePreorders: true), BigInt.from(500));

    final november = await store!.readMonth(DateTime.utc(2026, 11));
    expect(november.expenses.single.name, 'Novembre');
    expect(november.totalCents(includePreorders: true), BigInt.from(9900));
  });

  test('updates only the selected payment and survives reopen', () async {
    final first = await store!.addPayment(
      name: 'Doublon',
      amountCents: 100,
      date: DateTime.utc(2026, 12, 5),
    );
    final second = await store!.addPayment(
      name: 'Doublon',
      amountCents: 200,
      date: DateTime.utc(2026, 12, 5),
    );
    final third = await store!.addPayment(
      name: 'Autre',
      amountCents: 300,
      date: DateTime.utc(2026, 12, 6),
    );

    final updated = await store!.updatePayment(
      payment: second,
      name: 'Corrigé',
      amountCents: 4250,
      date: DateTime(2026, 12, 5),
    );

    expect(updated.id, second.id);
    expect(updated.name, 'Corrigé');
    expect(updated.amountCents, 4250);
    expect(_civilDate(updated), '2026-12-05');
    expect(updated.date.isUtc, isTrue);
    expect(updated.isPreorder, isFalse);

    final december = await store!.readMonth(DateTime.utc(2026, 12));
    expect(december.expenses.map((expense) => expense.id), <int>[
      first.id,
      second.id,
      third.id,
    ]);
    expect(december.expenses.map((expense) => expense.name), <String>[
      'Doublon',
      'Corrigé',
      'Autre',
    ]);
    expect(december.expenses.map((expense) => expense.amountCents), <int>[
      100,
      4250,
      300,
    ]);
    expect(december.totalCents(includePreorders: true), BigInt.from(4650));

    await store!.updatePayment(
      payment: updated,
      name: 'Corrigé',
      amountCents: 4250,
      date: DateTime(2027, 1, 1),
    );

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reopenedDecember = await store!.readMonth(DateTime.utc(2026, 12));
    expect(reopenedDecember.expenses.map((expense) => expense.id), <int>[
      first.id,
      third.id,
    ]);
    expect(reopenedDecember.expenses.map((expense) => expense.name), <String>[
      'Doublon',
      'Autre',
    ]);
    expect(reopenedDecember.expenses.map(_civilDate), <String>[
      '2026-12-05',
      '2026-12-06',
    ]);
    expect(
      reopenedDecember.totalCents(includePreorders: true),
      BigInt.from(400),
    );

    final reopenedJanuary = await store!.readMonth(DateTime.utc(2027, 1));
    expect(reopenedJanuary.expenses.single.id, second.id);
    expect(reopenedJanuary.expenses.single.name, 'Corrigé');
    expect(reopenedJanuary.expenses.single.amountCents, 4250);
    expect(_civilDate(reopenedJanuary.expenses.single), '2027-01-01');
    expect(reopenedJanuary.expenses.single.date.isUtc, isTrue);
    expect(
      reopenedJanuary.totalCents(includePreorders: true),
      BigInt.from(4250),
    );
  });

  test('keeps a preorder classified through an update and reopen', () async {
    final preorder = await store!.addPayment(
      name: 'Figurine',
      amountCents: 4200,
      date: DateTime.utc(2026, 12, 20),
      isPreorder: true,
    );

    final updated = await store!.updatePayment(
      payment: preorder,
      name: 'Figurine corrigée',
      amountCents: 4500,
      date: DateTime(2026, 12, 21),
    );

    expect(updated.id, preorder.id);
    expect(updated.isPreorder, isTrue);
    expect(updated.date, DateTime.utc(2026, 12, 21));

    Future<void> expectPreorderMonth() async {
      final december = await store!.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses, isEmpty);
      expect(december.preorders.single.id, preorder.id);
      expect(december.preorders.single.name, 'Figurine corrigée');
      expect(december.preorders.single.amountCents, 4500);
      expect(december.preorders.single.isPreorder, isTrue);
      expect(december.preorders.single.date, DateTime.utc(2026, 12, 21));
      expect(december.totalCents(includePreorders: false), BigInt.zero);
      expect(december.totalCents(includePreorders: true), BigInt.from(4500));
    }

    await expectPreorderMonth();

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );
    await expectPreorderMonth();
  });

  test('deletes only the selected payment and survives reopen', () async {
    final kept = await store!.addPayment(
      name: 'Doublon',
      amountCents: 100,
      date: DateTime.utc(2026, 12, 5),
    );
    final removed = await store!.addPayment(
      name: 'Doublon',
      amountCents: 200,
      date: DateTime.utc(2026, 12, 5),
    );

    await store!.deletePayment(removed.id);

    final december = await store!.readMonth(DateTime.utc(2026, 12));
    expect(december.expenses.map((expense) => expense.id), <int>[kept.id]);
    expect(december.expenses.single.name, 'Doublon');
    expect(december.expenses.single.amountCents, 100);
    expect(december.totalCents(includePreorders: true), BigInt.from(100));

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reopenedDecember = await store!.readMonth(DateTime.utc(2026, 12));
    expect(reopenedDecember.expenses.map((expense) => expense.id), <int>[
      kept.id,
    ]);
    expect(
      reopenedDecember.totalCents(includePreorders: true),
      BigInt.from(100),
    );

    await expectLater(
      store!.updatePayment(
        payment: removed,
        name: 'Corrigé',
        amountCents: 4250,
        date: DateTime.utc(2026, 12, 5),
      ),
      throwsStateError,
    );
    await expectLater(store!.deletePayment(removed.id), throwsStateError);

    final afterFailures = await store!.readMonth(DateTime.utc(2026, 12));
    expect(afterFailures.expenses.map((expense) => expense.id), <int>[kept.id]);
    expect(afterFailures.expenses.single.name, 'Doublon');
    expect(afterFailures.expenses.single.amountCents, 100);
    expect(afterFailures.totalCents(includePreorders: true), BigInt.from(100));
  });

  test(
    'sums the exact rows as BigInt beyond the signed 64-bit range',
    () async {
      await store!.addPayment(
        name: 'Presque maximum',
        amountCents: 9223372036854775807,
        date: DateTime.utc(2026, 12, 2),
      );
      await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Un centime',
        amountCents: 1,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime.utc(2026, 12, 2),
      );
      await store!.addPayment(
        name: 'Précommande A',
        amountCents: 5,
        date: DateTime.utc(2026, 12, 10),
        isPreorder: true,
      );
      await store!.addPayment(
        name: 'Précommande B',
        amountCents: 7,
        date: DateTime.utc(2026, 12, 11),
        isPreorder: true,
      );

      final december = await store!.readMonth(DateTime.utc(2026, 12));

      expect(december.expenses, hasLength(2));
      expect(december.preorders, hasLength(2));
      expect(
        december.totalCents(includePreorders: false),
        BigInt.parse('9223372036854775808'),
      );
      expect(
        december.totalCents(includePreorders: true),
        BigInt.parse('9223372036854775820'),
      );
      expect(december.splitCents(includePreorders: false), (
        toDateCents: BigInt.parse('9223372036854775808'),
        expectedCents: BigInt.zero,
      ));
      expect(december.splitCents(includePreorders: true), (
        toDateCents: BigInt.parse('9223372036854775808'),
        expectedCents: BigInt.from(12),
      ));
    },
  );

  test('splits a real February mix by civil date, with and without '
      'preorders', () async {
    clock = DateTime(2027, 2, 15, 23, 59);
    await store!.addPayment(
      name: 'Hier',
      amountCents: 100,
      date: DateTime.utc(2027, 2, 14),
    );
    await store!.addPayment(
      name: 'Jour même',
      amountCents: 200,
      date: DateTime.utc(2027, 2, 15),
    );
    await store!.addPayment(
      name: 'Demain',
      amountCents: 400,
      date: DateTime.utc(2027, 2, 16),
    );
    await store!.addPayment(
      name: 'Témoin janvier',
      amountCents: 10,
      date: DateTime.utc(2027, 1, 31),
    );
    await store!.addPayment(
      name: 'Témoin mars',
      amountCents: 20,
      date: DateTime.utc(2027, 3, 1),
    );
    await store!.addRecurringCharge(
      kind: RecurringKind.subscription,
      name: 'Abonnement',
      amountCents: 300,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime.utc(2027, 1, 15),
    );
    await store!.addInstallmentPurchase(
      name: 'Achat',
      schedule: InstallmentSchedule(
        totalCents: 10000,
        count: 3,
        firstPaymentOn: DateTime.utc(2027, 1, 31),
      ),
    );
    await store!.addPayment(
      name: 'Précommande jour même',
      amountCents: 50,
      date: DateTime.utc(2027, 2, 15),
      isPreorder: true,
    );
    await store!.addPayment(
      name: 'Précommande demain',
      amountCents: 80,
      date: DateTime.utc(2027, 2, 16),
      isPreorder: true,
    );

    final february = await store!.readMonth(DateTime.utc(2027, 2));
    _expectSplit(
      february,
      (toDateCents: BigInt.from(650), expectedCents: BigInt.from(3813)),
      (toDateCents: BigInt.from(600), expectedCents: BigInt.from(3733)),
    );

    final january = await store!.readMonth(DateTime.utc(2027, 1));
    _expectSplit(
      january,
      (toDateCents: BigInt.from(3643), expectedCents: BigInt.zero),
      (toDateCents: BigInt.from(3643), expectedCents: BigInt.zero),
    );

    final march = await store!.readMonth(DateTime.utc(2027, 3));
    _expectSplit(
      march,
      (toDateCents: BigInt.zero, expectedCents: BigInt.from(3654)),
      (toDateCents: BigInt.zero, expectedCents: BigInt.from(3654)),
    );

    final december = await store!.readMonth(DateTime.utc(2026, 12));
    _expectSplit(
      december,
      (toDateCents: BigInt.zero, expectedCents: BigInt.zero),
      (toDateCents: BigInt.zero, expectedCents: BigInt.zero),
    );
  });

  test('splits corrected past and future recurring prices at their dated '
      'amounts', () async {
    clock = DateTime(2027, 2, 15, 23, 59);
    final charge = await store!.addRecurringCharge(
      kind: RecurringKind.payment,
      name: 'Série datée',
      amountCents: 300,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime.utc(2027, 1, 15),
    );
    await store!.changeRecurringAmount(
      seriesId: charge.id,
      effectiveOn: DateTime.utc(2027, 3, 15),
      amountCents: 900,
    );
    await store!.correctRecurringOccurrenceAmount(
      seriesId: charge.id,
      dueOn: DateTime.utc(2027, 1, 15),
      amountCents: 111,
    );
    await store!.addPayment(
      name: 'Précommande à venir',
      amountCents: 25,
      date: DateTime.utc(2027, 2, 16),
      isPreorder: true,
    );

    final january = await store!.readMonth(DateTime.utc(2027, 1));
    expect(
      january.expenses.whereType<RecurringOccurrence>().single.amountCents,
      111,
    );
    _expectSplit(
      january,
      (toDateCents: BigInt.from(111), expectedCents: BigInt.zero),
      (toDateCents: BigInt.from(111), expectedCents: BigInt.zero),
    );

    final february = await store!.readMonth(DateTime.utc(2027, 2));
    expect(
      february.expenses.whereType<RecurringOccurrence>().single.amountCents,
      300,
    );
    _expectSplit(
      february,
      (toDateCents: BigInt.from(300), expectedCents: BigInt.from(25)),
      (toDateCents: BigInt.from(300), expectedCents: BigInt.zero),
    );

    final march = await store!.readMonth(DateTime.utc(2027, 3));
    expect(
      march.expenses.whereType<RecurringOccurrence>().single.amountCents,
      900,
    );
    _expectSplit(
      march,
      (toDateCents: BigInt.zero, expectedCents: BigInt.from(900)),
      (toDateCents: BigInt.zero, expectedCents: BigInt.from(900)),
    );
  });

  test('splits preorders from expenses at the month boundaries', () async {
    final ordinary = await store!.addPayment(
      name: 'Ordinaire',
      amountCents: 1000,
      date: DateTime.utc(2026, 12, 5),
    );
    await store!.addPayment(
      name: 'Hors mois avant',
      amountCents: 1,
      date: DateTime.utc(2026, 11, 30),
      isPreorder: true,
    );
    await store!.addPayment(
      name: 'Hors mois après',
      amountCents: 2,
      date: DateTime.utc(2027, 1, 1),
      isPreorder: true,
    );
    final endOfDecember = await store!.addPayment(
      name: 'Fin décembre',
      amountCents: 400,
      date: DateTime.utc(2026, 12, 31),
      isPreorder: true,
    );
    final startOfDecember = await store!.addPayment(
      name: 'Début décembre',
      amountCents: 500,
      date: DateTime.utc(2026, 12, 1),
      isPreorder: true,
    );
    final tieFirstInserted = await store!.addPayment(
      name: 'Égal second',
      amountCents: 600,
      date: DateTime.utc(2026, 12, 10),
      isPreorder: true,
    );
    final tieSecondInserted = await store!.addPayment(
      name: 'Égal premier',
      amountCents: 700,
      date: DateTime.utc(2026, 12, 10),
      isPreorder: true,
    );

    final december = await store!.readMonth(DateTime.utc(2026, 12));

    expect(december.expenses.map((expense) => expense.id), <int>[ordinary.id]);
    expect(december.preorders.map((preorder) => preorder.id), <int>[
      startOfDecember.id,
      tieFirstInserted.id,
      tieSecondInserted.id,
      endOfDecember.id,
    ]);
    expect(december.preorders.map((preorder) => preorder.name), <String>[
      'Début décembre',
      'Égal second',
      'Égal premier',
      'Fin décembre',
    ]);
    expect(december.preorders.map(_civilDate), <String>[
      '2026-12-01',
      '2026-12-10',
      '2026-12-10',
      '2026-12-31',
    ]);
    expect(december.totalCents(includePreorders: false), BigInt.from(1000));
    expect(december.totalCents(includePreorders: true), BigInt.from(3200));

    final january = await store!.readMonth(DateTime.utc(2027, 1));
    expect(january.expenses, isEmpty);
    expect(january.preorders.single.name, 'Hors mois après');
    expect(january.totalCents(includePreorders: true), BigInt.from(2));

    final november = await store!.readMonth(DateTime.utc(2026, 11));
    expect(november.expenses, isEmpty);
    expect(november.preorders.single.name, 'Hors mois avant');
  });

  test(
    'preserves a civil date skipped by the current zone across reopen',
    () async {
      await store!.addPayment(
        name: 'Décembre 1994',
        amountCents: 1234,
        date: DateTime.utc(1994, 12, 31),
      );
      await store!.addPayment(
        name: 'Novembre 1994',
        amountCents: 1,
        date: DateTime.utc(1994, 11, 30),
      );
      await store!.addPayment(
        name: 'Janvier 1995',
        amountCents: 2,
        date: DateTime.utc(1995, 1, 1),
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
      expect(december.totalCents(includePreorders: true), BigInt.from(1234));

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
    },
  );

  test(
    'upgrades a populated v1 ledger and projects mixed dates after reopen',
    () async {
      final legacyPath = '${tempDirectory.path}/legacy.db';
      await _createLegacyDatabase(
        path: legacyPath,
        schemaVersion: 1,
        payments: <Map<String, Object?>>[
          <String, Object?>{
            'id': 1,
            'name': 'Doublon',
            'amount_cents': 250,
            'paid_on': '2027-02-28',
          },
        ],
      );

      await store!.close();
      store = null;
      Future<PaymentStore> openLegacy() =>
          PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
      store = await openLegacy();

      expect(await store!.readLedgerPreferences(), defaultLedgerPreferences);
      expect(await store!.readThemeMode(), ThemeMode.system);

      final february = DateTime(2027, 2, 12);
      final retained = await store!.readMonth(february);
      expect(retained.expenses.single, isA<Payment>());
      expect(retained.expenses.single.id, 1);
      expect(retained.expenses.single.date, DateTime.utc(2027, 2, 28));
      expect((retained.expenses.single as Payment).isPreorder, isFalse);
      expect(retained.preorders, isEmpty);
      expect(retained.totalCents(includePreorders: true), BigInt.from(250));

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
              .having(
                (expense) => expense.charge.kind,
                'kind',
                RecurringKind.subscription,
              )
              .having(
                (expense) => expense.charge.cadence,
                'cadence',
                RecurrenceCadence.monthly,
              )
              .having(
                (expense) => expense.charge.firstChargeOn,
                'anchor',
                DateTime.utc(2027, 1, 31),
              ),
          isA<RecurringOccurrence>()
              .having((expense) => expense.id, 'id', yearly.id)
              .having(
                (expense) => expense.charge.kind,
                'kind',
                RecurringKind.payment,
              )
              .having(
                (expense) => expense.charge.cadence,
                'cadence',
                RecurrenceCadence.yearly,
              ),
        ]);
        expect(ledger.expenses.map((expense) => expense.name), [
          'Doublon',
          'Doublon',
          'Annuel',
        ]);
        expect(ledger.expenses.map(_civilDate), List.filled(3, '2027-02-28'));
        expect(ledger.preorders, isEmpty);
        expect(ledger.totalCents(includePreorders: true), BigInt.from(1600));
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
    },
  );

  test(
    'upgrades a populated v2 ledger and keeps a preorder preference',
    () async {
      final legacyPath = '${tempDirectory.path}/legacy_v2.db';
      await _createLegacyDatabase(
        path: legacyPath,
        schemaVersion: 2,
        payments: <Map<String, Object?>>[
          <String, Object?>{
            'id': 1,
            'name': 'Ordinaire',
            'amount_cents': 250,
            'paid_on': '2026-12-05',
          },
        ],
        recurring: <Map<String, Object?>>[
          <String, Object?>{
            'id': 1,
            'kind': 'payment',
            'name': 'Récurrent dû',
            'amount_cents': 1250,
            'cadence': 'monthly',
            'first_charge_on': '2026-11-05',
          },
        ],
      );

      await store!.close();
      store = null;
      Future<PaymentStore> openLegacy() =>
          PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
      store = await openLegacy();

      expect(await store!.readLedgerPreferences(), defaultLedgerPreferences);
      expect(await store!.readThemeMode(), ThemeMode.system);

      final december = await store!.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses, [
        isA<Payment>().having((expense) => expense.id, 'id', 1),
        isA<RecurringOccurrence>()
            .having((expense) => expense.id, 'id', 1)
            .having(
              (expense) => expense.charge.kind,
              'kind',
              RecurringKind.payment,
            ),
      ]);
      expect(december.expenses.map(_civilDate), ['2026-12-05', '2026-12-05']);
      expect(december.preorders, isEmpty);
      expect(december.totalCents(includePreorders: true), BigInt.from(1500));

      final preorder = await store!.addPayment(
        name: 'Précommande décembre',
        amountCents: 799,
        date: DateTime.utc(2026, 12, 12),
        isPreorder: true,
      );
      await store!.setLedgerPreferences((
        includePreorders: false,
        splitTotal: false,
      ));

      await store!.close();
      store = null;
      store = await openLegacy();

      expect(await store!.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: false,
      ));

      final reopened = await store!.readMonth(DateTime.utc(2026, 12));
      expect(reopened.expenses.map((expense) => expense.id), <int>[1, 1]);
      expect(reopened.preorders.single.id, preorder.id);
      expect(reopened.preorders.single.name, 'Précommande décembre');
      expect(reopened.preorders.single.isPreorder, isTrue);
      expect(_civilDate(reopened.preorders.single), '2026-12-12');
      expect(reopened.totalCents(includePreorders: false), BigInt.from(1500));
      expect(reopened.totalCents(includePreorders: true), BigInt.from(2299));
    },
  );

  test('defaults to the system theme and persists each choice', () async {
    expect(await store!.readThemeMode(), ThemeMode.system);

    for (final mode in ThemeMode.values) {
      await store!.setThemeMode(mode);
      expect(await store!.readThemeMode(), mode);

      await store!.close();
      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
      );
      expect(await store!.readThemeMode(), mode);
    }
  });

  test('persists the add button side independently on reopen', () async {
    expect(await store!.readAddOnLeft(), isFalse);

    for (final onLeft in [true, false]) {
      await store!.setAddOnLeft(onLeft);
      await store!.setThemeMode(ThemeMode.light);
      await store!.setLedgerPreferences((
        includePreorders: false,
        splitTotal: false,
      ));
      await store!.close();
      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
        now: () => clock,
      );

      expect(await store!.readAddOnLeft(), onLeft);
      expect(await store!.readThemeMode(), ThemeMode.light);
      expect(await store!.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: false,
      ));
    }
  });

  test('v14 upgrade preserves amounts and defaults to EUR', () async {
    await store!.setLanguage(AppLanguage.en);
    await store!.setSpendingLimit(4000);
    await store!.addRecurringCharge(
      kind: RecurringKind.payment,
      name: 'Rent',
      amountCents: 500,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime.utc(2026, 11, 3),
    );
    await store!.addInstallmentPurchase(
      name: 'Lamp',
      schedule: InstallmentSchedule(
        totalCents: 301,
        count: 3,
        firstPaymentOn: DateTime.utc(2026, 10, 31),
      ),
    );
    await store!.close();
    await _withRawLedger(databasePath, (raw) async {
      await _restoreV14(raw);
      await raw.execute('PRAGMA user_version = 14');
    }, readOnly: false);

    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
      now: () => clock,
    );
    expect(await store!.readCurrency(), LedgerCurrency.eur);
    expect(await store!.readLanguage(), AppLanguage.en);
    final month = await store!.readMonth(clock);
    expect(month.limitCents, 4000);
    expect(month.expenses.map((entry) => entry.amountCents), [500, 101]);
    await _withRawLedger(databasePath, (raw) async {
      expect(await raw.getVersion(), 15);
      expect(await raw.query('currency_conversions'), isEmpty);
      expect(await _postedDues(raw), [
        (1, '2026-11-03', 500, null),
        (1, '2026-12-03', 500, null),
      ]);
    });
  });

  test(
    'v13 upgrade adds spending limits without rewriting entries or preferences',
    () async {
      const preferences = (includePreorders: false, splitTotal: true);
      await store!.setLedgerPreferences(preferences);
      await store!.addPayment(name: 'Café', amountCents: 160, date: clock);
      await store!.close();
      await _withRawLedger(databasePath, (raw) async {
        await _restoreV14(raw);
        await raw.execute('DROP TABLE spending_limits');
        await raw.execute('PRAGMA user_version = 13');
      }, readOnly: false);

      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
        now: () => clock,
      );
      final month = await store!.readMonth(clock);
      expect(month.expenses.single.name, 'Café');
      expect(month.limitCents, isNull);
      expect(await store!.readLedgerPreferences(), preferences);
      await store!.setSpendingLimit(200);
      expect((await store!.readMonth(clock)).limitCents, 200);
      await _withRawLedger(databasePath, (raw) async {
        expect(await raw.getVersion(), 15);
      });
    },
  );

  test(
    'spending limits persist by civil month, falling back to the live default',
    () async {
      Future<void> reopen() async {
        await store!.close();
        store = await PaymentStore.open(
          factory: databaseFactoryFfi,
          path: databasePath,
          now: () => clock,
        );
      }

      Future<int?> limit(DateTime month) async =>
          (await store!.readMonth(month)).limitCents;

      final december = DateTime.utc(2026, 12, 31);
      final january = DateTime.utc(2027, 1);
      expect(await limit(clock), isNull);
      await store!.setSpendingLimit(100, month: december);
      expect(await limit(january), isNull);
      await store!.setSpendingLimit(200);
      await store!.setSpendingLimit(300, month: clock);
      await store!.setLedgerPreferences((
        includePreorders: false,
        splitTotal: true,
      ));
      await reopen();
      await expectLater(store!.setSpendingLimit(0), throwsArgumentError);
      await expectLater(
        store!.setSpendingLimit(-1, month: clock),
        throwsArgumentError,
      );
      expect(await limit(december), 300);
      expect(await limit(january), 200);
      expect(await limit(DateTime(2027, 12)), 200);
      await store!.setSpendingLimit(null);
      expect(await limit(clock), 300);
      expect(await limit(january), isNull);
      await store!.setSpendingLimit(400);
      await store!.setSpendingLimit(null, month: december);
      await reopen();
      expect(await limit(clock), 400);
      await store!.setSpendingLimit(500);
      expect(await limit(clock), 500);
      await store!.setSpendingLimit(null);
      await reopen();
      expect(await limit(clock), isNull);
      expect(await limit(january), isNull);
    },
  );

  test('v12 ledgers migrate each ledger preference, then persist all four '
      'combinations independently', () async {
    for (final (legacyInclude, expectedInclude) in <(int?, bool)>[
      (null, true),
      (0, false),
      (1, true),
    ]) {
      final path = '${tempDirectory.path}/v12_${legacyInclude ?? 'absent'}.db';
      Future<PaymentStore> openMigrated() => PaymentStore.open(
        factory: databaseFactoryFfi,
        path: path,
        now: () => clock,
      );

      var migrated = await openMigrated();
      await migrated.setThemeMode(ThemeMode.dark);
      await migrated.setAddOnLeft(true);
      await migrated.setLanguage(AppLanguage.en);
      final purchase = await migrated.addInstallmentPurchase(
        name: 'Etalon',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime.utc(2027, 1, 31),
        ),
      );
      await migrated.addPayment(
        name: 'Ordinaire',
        amountCents: 250,
        date: DateTime.utc(2026, 12, 5),
      );
      final preorder = await migrated.addPayment(
        name: 'Précommande',
        amountCents: 800,
        date: DateTime.utc(2026, 12, 20),
        isPreorder: true,
      );
      await migrated.close();

      // Simulate a v12 file: installments and language are present, the
      // ledger preferences keep their v3 shape (no split_total yet).
      await _withRawLedger(path, (raw) async {
        await _restoreV14(raw);
        await _restoreLegacyLedgerPreferences(raw);
        if (legacyInclude == null) {
          await raw.delete('ledger_preferences');
        } else {
          await raw.execute(
            'INSERT OR REPLACE INTO ledger_preferences(id, include_preorders) '
            'VALUES(1, ?)',
            <Object?>[legacyInclude],
          );
        }
        await raw.execute('PRAGMA user_version = 12');
      }, readOnly: false);

      migrated = await openMigrated();
      expect(await migrated.readLedgerPreferences(), (
        includePreorders: expectedInclude,
        splitTotal: false,
      ));
      expect(await migrated.readThemeMode(), ThemeMode.dark);
      expect(await migrated.readAddOnLeft(), isTrue);
      expect(await migrated.readLanguage(), AppLanguage.en);

      final december = await migrated.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses.single.name, 'Ordinaire');
      expect(december.preorders.single.id, preorder.id);
      expect(december.totalCents(includePreorders: false), BigInt.from(250));
      expect(december.totalCents(includePreorders: true), BigInt.from(1050));
      final january = await migrated.readMonth(DateTime.utc(2027, 1));
      expect(january.expenses.whereType<InstallmentOccurrence>().single.due, (
        number: 1,
        date: DateTime.utc(2027, 1, 31),
        amountCents: 3333,
      ));
      final march = await migrated.readMonth(DateTime.utc(2027, 3));
      expect(march.expenses.whereType<InstallmentOccurrence>().single.due, (
        number: 3,
        date: DateTime.utc(2027, 3, 31),
        amountCents: 3334,
      ));
      expect(
        march.expenses.whereType<InstallmentOccurrence>().single.purchase.id,
        purchase.id,
      );
      await migrated.close();
      await _withRawLedger(path, (raw) async {
        expect(await raw.getVersion(), 15);
      });

      migrated = await openMigrated();
      const combinations = <LedgerPreferences>[
        (includePreorders: true, splitTotal: false),
        (includePreorders: false, splitTotal: false),
        (includePreorders: true, splitTotal: true),
        (includePreorders: false, splitTotal: true),
      ];
      for (final preferences in combinations) {
        await migrated.setLedgerPreferences(preferences);
        expect(await migrated.readLedgerPreferences(), preferences);
        await migrated.close();
        migrated = await openMigrated();
        expect(await migrated.readLedgerPreferences(), preferences);
        expect(await migrated.readThemeMode(), ThemeMode.dark);
        expect(await migrated.readAddOnLeft(), isTrue);
        expect(await migrated.readLanguage(), AppLanguage.en);
        final reopenedDecember = await migrated.readMonth(
          DateTime.utc(2026, 12),
        );
        expect(
          reopenedDecember.totalCents(includePreorders: false),
          BigInt.from(250),
        );
        expect(
          reopenedDecember.totalCents(includePreorders: true),
          BigInt.from(1050),
        );
      }
      await migrated.close();
    }
  });

  test('v9 upgrade preserves data and defaults add button right', () async {
    await store!.setThemeMode(ThemeMode.dark);
    await store!.setLedgerPreferences((
      includePreorders: false,
      splitTotal: false,
    ));
    await store!.addPayment(
      name: 'Café',
      amountCents: 160,
      date: DateTime.utc(2026, 12, 4),
    );
    await store!.close();
    // Restore the complete v9 schema: v10 adds the add-button table,
    // v11 the language table and v12 the installment purchases.
    await _withRawLedger(databasePath, (raw) async {
      await _restoreV14(raw);
      await raw.execute('DROP TABLE installment_purchases');
      await raw.execute('DROP TABLE language_preferences');
      await raw.execute('DROP TABLE add_button_preferences');
      await _restoreLegacyLedgerPreferences(raw);
      await raw.execute('PRAGMA user_version = 9');
    }, readOnly: false);

    Future<PaymentStore> reopen() => PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
      now: () => clock,
    );
    store = await reopen();
    expect(await store!.readAddOnLeft(), isFalse);
    expect(await store!.readLanguage(), AppLanguage.system);
    await store!.setAddOnLeft(true);
    await store!.close();

    store = await reopen();
    expect(await store!.readAddOnLeft(), isTrue);
    expect(await store!.readThemeMode(), ThemeMode.dark);
    expect(await store!.readLedgerPreferences(), (
      includePreorders: false,
      splitTotal: false,
    ));
    final month = await store!.readMonth(DateTime.utc(2026, 12));
    expect(month.expenses.single.name, 'Café');

    final purchase = await store!.addInstallmentPurchase(
      name: 'Casque',
      schedule: InstallmentSchedule(
        totalCents: 10000,
        count: 3,
        firstPaymentOn: DateTime.utc(2027, 1, 31),
      ),
    );
    final january = await store!.readMonth(DateTime.utc(2027, 1));
    expect(january.expenses.whereType<InstallmentOccurrence>().single.due, (
      number: 1,
      date: DateTime.utc(2027, 1, 31),
      amountCents: 3333,
    ));
    final march = await store!.readMonth(DateTime.utc(2027, 3));
    expect(march.expenses.whereType<InstallmentOccurrence>().single.due, (
      number: 3,
      date: DateTime.utc(2027, 3, 31),
      amountCents: 3334,
    ));
    await store!.close();
    store = null;
    await _withRawLedger(databasePath, (raw) async {
      expect(await raw.getVersion(), 15);
      expect(await _installmentRows(raw), [
        (
          purchase.id,
          'Casque',
          10000,
          3,
          '2027-01-31',
          '2027-03-31',
          null,
          null,
        ),
      ]);
      expect(await _languagePreferences(raw), isEmpty);
    });
  });

  test('upgrades v10 and v11 ledgers preserving data and language', () async {
    for (final version in <int>[10, 11]) {
      final path = '${tempDirectory.path}/legacy_v$version.db';
      Future<PaymentStore> openLegacy() => PaymentStore.open(
        factory: databaseFactoryFfi,
        path: path,
        now: () => clock,
      );

      var legacy = await openLegacy();
      await legacy.setThemeMode(ThemeMode.dark);
      await legacy.setLedgerPreferences((
        includePreorders: false,
        splitTotal: false,
      ));
      await legacy.setAddOnLeft(true);
      await legacy.addPayment(
        name: 'Ordinaire',
        amountCents: 250,
        date: DateTime.utc(2026, 12, 5),
      );
      await legacy.close();

      // Restore the complete schema of the simulated version.
      await _withRawLedger(path, (raw) async {
        await _restoreV14(raw);
        await raw.execute('DROP TABLE installment_purchases');
        if (version == 10) {
          await raw.execute('DROP TABLE language_preferences');
        } else {
          await raw.insert('language_preferences', <String, Object?>{
            'id': 1,
            'language': 'en',
          });
        }
        await _restoreLegacyLedgerPreferences(raw);
        await raw.execute('PRAGMA user_version = $version');
      }, readOnly: false);

      legacy = await openLegacy();
      expect(
        await legacy.readLanguage(),
        version == 11 ? AppLanguage.en : AppLanguage.system,
      );
      expect(await legacy.readThemeMode(), ThemeMode.dark);
      expect(await legacy.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: false,
      ));
      expect(await legacy.readAddOnLeft(), isTrue);
      final december = await legacy.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses.single.name, 'Ordinaire');
      expect(december.totalCents(includePreorders: true), BigInt.from(250));

      final purchase = await legacy.addInstallmentPurchase(
        name: 'Après v$version',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime.utc(2027, 1, 31),
        ),
      );
      final march = await legacy.readMonth(DateTime.utc(2027, 3));
      final migrated = march.expenses.whereType<InstallmentOccurrence>().single;
      expect(migrated.purchase.id, purchase.id);
      expect(migrated.due.number, 3);
      expect(migrated.amountCents, 3334);
      expect(march.totalCents(includePreorders: false), BigInt.from(3334));
      await legacy.close();

      await _withRawLedger(path, (raw) async {
        expect(await raw.getVersion(), 15);
        expect(await _installmentRows(raw), [
          (
            purchase.id,
            'Après v$version',
            10000,
            3,
            '2027-01-31',
            '2027-03-31',
            null,
            null,
          ),
        ]);
        expect(
          await _languagePreferences(raw),
          version == 11 ? <String>['en'] : isEmpty,
        );
        final payments = await raw.query(
          'payments',
          columns: const <String>['name'],
          orderBy: 'id',
        );
        expect(payments.map((row) => row['name']), <String>['Ordinaire']);
      });
    }
  });

  test('persists each language choice independently of the theme', () async {
    expect(await store!.readLanguage(), AppLanguage.system);
    await store!.setLedgerPreferences((
      includePreorders: false,
      splitTotal: false,
    ));
    await store!.setAddOnLeft(true);

    Future<PaymentStore> reopen() => PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
      now: () => clock,
    );

    var theme = ThemeMode.dark;
    for (final language in AppLanguage.values) {
      await store!.setLanguage(language);
      expect(await store!.readLanguage(), language);

      // A theme write between two language reads must not clobber it.
      await store!.setThemeMode(theme);
      expect(await store!.readLanguage(), language);
      expect(await store!.readThemeMode(), theme);

      await store!.close();
      store = await reopen();
      expect(await store!.readLanguage(), language);
      expect(await store!.readThemeMode(), theme);
      expect(await store!.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: false,
      ));
      expect(await store!.readAddOnLeft(), isTrue);

      // And a language write must not clobber the theme either.
      theme = theme == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
      await store!.setThemeMode(theme);
      await store!.close();
      store = await reopen();
      expect(await store!.readLanguage(), language);
      expect(await store!.readThemeMode(), theme);
    }
  });

  test('keeps the theme and preorder preferences independent', () async {
    await store!.setThemeMode(ThemeMode.dark);
    await store!.setLedgerPreferences((
      includePreorders: false,
      splitTotal: false,
    ));
    expect(await store!.readThemeMode(), ThemeMode.dark);
    expect(await store!.readLedgerPreferences(), (
      includePreorders: false,
      splitTotal: false,
    ));

    await store!.setThemeMode(ThemeMode.light);
    expect(await store!.readLedgerPreferences(), (
      includePreorders: false,
      splitTotal: false,
    ));

    await store!.setLedgerPreferences(defaultLedgerPreferences);
    expect(await store!.readThemeMode(), ThemeMode.light);
    expect(await store!.readLedgerPreferences(), defaultLedgerPreferences);

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    expect(await store!.readThemeMode(), ThemeMode.light);
    expect(await store!.readLedgerPreferences(), defaultLedgerPreferences);
  });

  test(
    'upgrades a populated v3 ledger and keeps theme and preorders apart',
    () async {
      final legacyPath = '${tempDirectory.path}/legacy_v3.db';
      await _createLegacyDatabase(
        path: legacyPath,
        schemaVersion: 3,
        includePreorders: false,
        payments: <Map<String, Object?>>[
          <String, Object?>{
            'id': 1,
            'name': 'Ordinaire',
            'amount_cents': 250,
            'paid_on': '2026-12-05',
          },
          <String, Object?>{
            'id': 2,
            'name': 'Précommande',
            'amount_cents': 800,
            'paid_on': '2026-12-20',
            'is_preorder': 1,
          },
        ],
      );

      await store!.close();
      store = null;
      Future<PaymentStore> openLegacy() =>
          PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
      store = await openLegacy();

      expect(await store!.readThemeMode(), ThemeMode.system);
      expect(await store!.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: false,
      ));

      final december = await store!.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses.single.id, 1);
      expect(december.expenses.single.name, 'Ordinaire');
      expect(december.expenses.single.amountCents, 250);
      expect(december.preorders.single.id, 2);
      expect(december.preorders.single.name, 'Précommande');
      expect(december.preorders.single.amountCents, 800);
      expect(december.totalCents(includePreorders: false), BigInt.from(250));
      expect(december.totalCents(includePreorders: true), BigInt.from(1050));

      await store!.setThemeMode(ThemeMode.dark);
      await store!.close();
      store = null;
      store = await openLegacy();

      expect(await store!.readThemeMode(), ThemeMode.dark);
      expect(await store!.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: false,
      ));
      final reopened = await store!.readMonth(DateTime.utc(2026, 12));
      expect(reopened.expenses.single.amountCents, 250);
      expect(reopened.preorders.single.amountCents, 800);
      expect(reopened.totalCents(includePreorders: false), BigInt.from(250));
      expect(reopened.totalCents(includePreorders: true), BigInt.from(1050));
    },
  );

  test('upgrades a populated v4 ledger into a source-aware one', () async {
    final legacyPath = '${tempDirectory.path}/legacy_v4.db';
    await _createLegacyDatabase(
      path: legacyPath,
      schemaVersion: 4,
      includePreorders: false,
      themeMode: ThemeMode.dark,
      payments: <Map<String, Object?>>[
        <String, Object?>{
          'id': 1,
          'name': 'Netflix',
          'amount_cents': 1000,
          'paid_on': '2026-12-05',
        },
        <String, Object?>{
          'id': 2,
          'name': 'Netflix',
          'amount_cents': 2000,
          'paid_on': '2026-12-20',
          'is_preorder': 1,
        },
      ],
      recurring: <Map<String, Object?>>[
        <String, Object?>{
          'id': 1,
          'kind': 'subscription',
          'name': 'Netflix',
          'amount_cents': 500,
          'cadence': 'monthly',
          'first_charge_on': '2026-11-05',
        },
      ],
    );

    await store!.close();
    store = null;
    Future<PaymentStore> openLegacy() =>
        PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
    store = await openLegacy();

    expect(await store!.readThemeMode(), ThemeMode.dark);
    expect(await store!.readLedgerPreferences(), (
      includePreorders: false,
      splitTotal: false,
    ));
    expect(await _customSources(store!), isEmpty);

    Future<void> expectUnassociatedLedger() async {
      final december = await store!.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses, hasLength(2));
      expect(december.expenses.map((expense) => expense.name), <String>[
        'Netflix',
        'Netflix',
      ]);
      expect(december.totalCents(includePreorders: false), BigInt.from(1500));
      expect(december.totalCents(includePreorders: true), BigInt.from(3500));
      expect(december.preorders.single.id, 2);
      expect(december.preorders.single.sourceId, isNull);
      expect(december.preorders.single.sourceName, isNull);
      for (final expense in december.expenses) {
        if (expense is Payment) {
          expect(expense.sourceId, isNull);
          expect(expense.sourceName, isNull);
        } else if (expense is RecurringOccurrence) {
          expect(expense.charge.sourceId, isNull);
          expect(expense.sourceName, isNull);
        }
      }
    }

    await expectUnassociatedLedger();

    final created = await store!.createSource('Fnac');
    expect(created.id, greaterThan(3));
    expect((await _customSources(store!)).single.id, created.id);

    await store!.close();
    store = null;
    store = await openLegacy();

    expect(await store!.readThemeMode(), ThemeMode.dark);
    expect(await store!.readLedgerPreferences(), (
      includePreorders: false,
      splitTotal: false,
    ));
    expect((await _customSources(store!)).single.id, created.id);
    await expectUnassociatedLedger();
  });

  test('persists a logo on a freshly created source across reopen', () async {
    final created = await store!.createSource(
      '  Mon serveur  ',
      logoId: 'jellyfin-mark',
    );
    expect(created.id, greaterThan(3));
    expect(created.name, 'Mon serveur');
    expect(created.logoId, 'jellyfin-mark');
    expect((await _customSources(store!)).single.logoId, 'jellyfin-mark');

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    final reloaded = (await _customSources(store!)).single;
    expect(reloaded.id, created.id);
    expect(reloaded.name, 'Mon serveur');
    expect(reloaded.logoId, 'jellyfin-mark');
  });

  test('shares logos until the last source drops them', () async {
    const shared = 'dashboard-icons:home-assistant';
    const replacement = 'dashboard-icons:jellyfin';
    final sharedBytes = Uint8List.fromList([1, 2, 3]);
    final replacementBytes = Uint8List.fromList([4, 5, 6]);
    final first = await store!.createSource(
      'Serveur',
      logoId: shared,
      logoBytes: sharedBytes,
    );
    final second = await store!.createSource(
      'Domotique',
      logoId: shared,
      logoBytes: replacementBytes,
    );

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );
    expect((await _customSources(store!)).map((source) => source.logoId), [
      shared,
      shared,
    ]);
    expect(await store!.loadSourceLogo(shared), sharedBytes);
    expect(
      await store!.updateCustomSourceLogo(first.id, logoId: shared),
      isTrue,
    );
    expect(await store!.loadSourceLogo(shared), sharedBytes);

    expect(
      await store!.updateCustomSourceLogo(
        first.id,
        logoId: replacement,
        logoBytes: replacementBytes,
      ),
      isTrue,
    );
    expect(await store!.loadSourceLogo(shared), sharedBytes);
    expect(await store!.loadSourceLogo(replacement), replacementBytes);
    expect(await store!.deleteCustomSource(second.id), isTrue);
    expect(await store!.loadSourceLogo(shared), isNull);

    expect(await store!.updateCustomSourceLogo(first.id, logoId: null), isTrue);
    expect(await store!.loadSourceLogo(replacement), isNull);
    expect((await _customSources(store!)).single.logoId, isNull);
  });

  test('rejects invalid logo saves atomically', () async {
    const logoId = 'dashboard-icons:home-assistant';
    final bytes = Uint8List.fromList([1, 2, 3]);
    final source = await store!.createSource('Serveur');
    final duplicate = isA<SourceNameException>().having(
      (error) => error.problem,
      'problem',
      SourceNameProblem.duplicate,
    );
    await expectLater(
      store!.createSource(' Serveur ', logoId: logoId, logoBytes: bytes),
      throwsA(duplicate),
    );
    for (final id in [BuiltInExpenseSource.values.first.id, source.id + 1]) {
      expect(
        await store!.updateCustomSourceLogo(
          id,
          logoId: logoId,
          logoBytes: bytes,
        ),
        isFalse,
      );
    }

    await expectLater(
      store!.createSource('Sans fichier', logoId: logoId),
      throwsArgumentError,
    );
    await expectLater(
      store!.createSource('Sans identifiant', logoBytes: bytes),
      throwsArgumentError,
    );
    await expectLater(
      store!.updateCustomSourceLogo(
        source.id,
        logoId: 'dashboard-icons:../home-assistant',
        logoBytes: bytes,
      ),
      throwsArgumentError,
    );
    await expectLater(
      store!.updateCustomSourceLogo(source.id, logoId: logoId),
      throwsArgumentError,
    );
    expect(await store!.loadSourceLogo(logoId), isNull);
    final remaining = (await _customSources(store!)).single;
    expect((remaining.id, remaining.logoId), (source.id, null));
  });

  test('rolls back replacement and cleanup after a failed BLOB save', () async {
    const original = 'dashboard-icons:home-assistant';
    const rejected = 'dashboard-icons:jellyfin';
    final bytes = Uint8List.fromList([1, 2, 3]);
    final source = await store!.createSource(
      'Serveur',
      logoId: original,
      logoBytes: bytes,
    );
    final raw = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await raw.execute('''
CREATE TRIGGER reject_source_logo
BEFORE INSERT ON selected_source_logos
WHEN NEW.id = '$rejected'
BEGIN
  SELECT RAISE(ABORT, 'logo write failed');
END
''');
    } finally {
      await raw.close();
    }

    await expectLater(
      store!.updateCustomSourceLogo(
        source.id,
        logoId: rejected,
        logoBytes: bytes,
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect((await _customSources(store!)).single.logoId, original);
    expect(await store!.loadSourceLogo(original), bytes);
    expect(await store!.loadSourceLogo(rejected), isNull);
  });

  test('upgrades a populated v5 ledger and manages source logos', () async {
    final legacyPath = '${tempDirectory.path}/legacy_v5.db';
    await _createLegacyDatabase(
      path: legacyPath,
      schemaVersion: 5,
      payments: <Map<String, Object?>>[
        <String, Object?>{
          'id': 1,
          'name': 'Hébergement décembre',
          'amount_cents': 1200,
          'paid_on': '2026-12-03',
          'source_id': 4,
          'source_name': 'Hébergement',
        },
        <String, Object?>{
          'id': 2,
          'name': 'Précommande janvier',
          'amount_cents': 800,
          'paid_on': '2027-01-10',
          'is_preorder': 1,
          'source_id': 4,
          'source_name': 'Hébergement',
        },
      ],
      recurring: <Map<String, Object?>>[
        <String, Object?>{
          'id': 1,
          'kind': 'subscription',
          'name': 'Hébergement',
          'amount_cents': 300,
          'cadence': 'monthly',
          'first_charge_on': '2026-11-03',
          'source_id': 4,
          'source_name': 'Hébergement',
        },
      ],
      sources: <Map<String, Object?>>[
        <String, Object?>{
          'id': 4,
          'name': 'Hébergement',
          'name_key': 'hébergement',
          'is_builtin': 0,
        },
      ],
    );

    await store!.close();
    store = null;
    Future<PaymentStore> openLegacy() =>
        PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
    store = await openLegacy();

    final upgraded = (await _customSources(store!)).single;
    expect(upgraded.id, 4);
    expect(upgraded.name, 'Hébergement');
    expect(upgraded.logoId, isNull);

    Future<void> expectLedger() async {
      final december = await store!.readMonth(DateTime.utc(2026, 12));
      expect(december.expenses, hasLength(2));
      expect(december.expenses.map((expense) => expense.name), <String>[
        'Hébergement décembre',
        'Hébergement',
      ]);
      expect(december.totalCents(includePreorders: false), BigInt.from(1500));
      for (final expense in december.expenses) {
        if (expense is Payment) {
          expect(expense.sourceId, 4);
          expect(expense.sourceName, 'Hébergement');
        } else if (expense is RecurringOccurrence) {
          expect(expense.charge.sourceId, 4);
          expect(expense.sourceName, 'Hébergement');
        }
      }
      final january = await store!.readMonth(DateTime.utc(2027, 1));
      expect(january.preorders.single.name, 'Précommande janvier');
      expect(january.preorders.single.sourceId, 4);
      expect(january.preorders.single.sourceName, 'Hébergement');
      expect(january.totalCents(includePreorders: true), BigInt.from(1100));
    }

    Future<void> expectStoredLogo(String? logoId) async {
      final source = (await _customSources(store!)).single;
      expect(
        (source.id, source.name, source.logoId),
        (4, 'Hébergement', logoId),
      );
    }

    await expectLedger();

    const downloaded = 'dashboard-icons:jellyfin';
    final bytes = Uint8List.fromList([1, 2, 3]);

    expect(
      await store!.updateCustomSourceLogo(
        4,
        logoId: downloaded,
        logoBytes: bytes,
      ),
      isTrue,
    );
    await expectStoredLogo(downloaded);

    await store!.close();
    store = null;
    store = await openLegacy();
    await expectStoredLogo(downloaded);
    expect(await store!.loadSourceLogo(downloaded), bytes);
    await expectLedger();

    expect(
      await store!.updateCustomSourceLogo(4, logoId: 'debian-open-logo'),
      isTrue,
    );
    await expectStoredLogo('debian-open-logo');
    expect(await store!.loadSourceLogo(downloaded), isNull);

    await store!.close();
    store = null;
    store = await openLegacy();
    await expectStoredLogo('debian-open-logo');

    expect(await store!.updateCustomSourceLogo(4, logoId: null), isTrue);
    await expectStoredLogo(null);

    await store!.close();
    store = null;
    store = await openLegacy();
    await expectStoredLogo(null);
    await expectLedger();

    expect(
      await store!.updateCustomSourceLogo(1, logoId: 'jellyfin-mark'),
      isFalse,
    );
    expect(
      await store!.updateCustomSourceLogo(99, logoId: 'jellyfin-mark'),
      isFalse,
    );
    await expectStoredLogo(null);
    await expectLedger();
  });

  test('retains the bundled logo ID of a populated v6 source', () async {
    final legacyPath = '${tempDirectory.path}/legacy_v6.db';
    await _createLegacyDatabase(
      path: legacyPath,
      schemaVersion: 6,
      payments: [],
      sources: [
        {
          'id': 4,
          'name': 'Serveur',
          'name_key': 'serveur',
          'is_builtin': 0,
          'logo_id': 'jellyfin-mark',
        },
      ],
    );
    await store!.close();
    store = null;
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: legacyPath,
    );

    final source = (await _customSources(store!)).single;
    expect((source.id, source.logoId), (4, 'jellyfin-mark'));
    expect(await store!.loadSourceLogo('jellyfin-mark'), isNull);
    expect(
      await store!.updateCustomSourceLogo(
        source.id,
        logoId: 'debian-open-logo',
      ),
      isTrue,
    );
    expect((await _customSources(store!)).single.logoId, 'debian-open-logo');
  });

  test(
    'upgrades a populated v7 ledger keeping logo bytes and snapshots',
    () async {
      const logoId = 'dashboard-icons:jellyfin';
      final bytes = Uint8List.fromList([9, 8, 7]);
      final legacyPath = '${tempDirectory.path}/legacy_v7.db';
      await _createLegacyDatabase(
        path: legacyPath,
        schemaVersion: 7,
        payments: <Map<String, Object?>>[
          <String, Object?>{
            'id': 1,
            'name': 'Hébergement décembre',
            'amount_cents': 1200,
            'paid_on': '2026-12-03',
            'source_id': 4,
            'source_name': 'Hébergement',
          },
          <String, Object?>{
            'id': 2,
            'name': 'Précommande janvier',
            'amount_cents': 800,
            'paid_on': '2027-01-10',
            'is_preorder': 1,
            'source_id': 4,
            'source_name': 'Hébergement',
          },
        ],
        recurring: <Map<String, Object?>>[
          <String, Object?>{
            'id': 1,
            'kind': 'subscription',
            'name': 'Hébergement',
            'amount_cents': 300,
            'cadence': 'monthly',
            'first_charge_on': '2026-11-03',
            'source_id': 4,
            'source_name': 'Hébergement',
          },
        ],
        sources: <Map<String, Object?>>[
          <String, Object?>{
            'id': 4,
            'name': 'Hébergement',
            'name_key': 'hébergement',
            'is_builtin': 0,
            'logo_id': logoId,
          },
        ],
        logos: <Map<String, Object?>>[
          <String, Object?>{'id': logoId, 'png': bytes},
        ],
      );

      await store!.close();
      store = null;
      Future<PaymentStore> openLegacy() =>
          PaymentStore.open(factory: databaseFactoryFfi, path: legacyPath);
      store = await openLegacy();

      final sources = await store!.listSources();
      expect(sources.map((source) => source.id), <int>[4, 1, 2, 3]);
      expect(sources.every((source) => !source.isFavorite), isTrue);
      final custom = sources.singleWhere((source) => !source.isBuiltIn);
      expect(
        (custom.id, custom.name, custom.logoId),
        (4, 'Hébergement', logoId),
      );
      expect(await store!.loadSourceLogo(logoId), bytes);

      Future<void> expectLedger() async {
        final december = await store!.readMonth(DateTime.utc(2026, 12));
        expect(december.expenses, hasLength(2));
        expect(december.expenses.map((expense) => expense.name), <String>[
          'Hébergement décembre',
          'Hébergement',
        ]);
        expect(december.totalCents(includePreorders: false), BigInt.from(1500));
        for (final expense in december.expenses) {
          if (expense is Payment) {
            expect(expense.sourceId, 4);
            expect(expense.sourceName, 'Hébergement');
          } else if (expense is RecurringOccurrence) {
            expect(expense.charge.sourceId, 4);
            expect(expense.sourceName, 'Hébergement');
          }
        }
        final january = await store!.readMonth(DateTime.utc(2027, 1));
        expect(january.preorders.single.name, 'Précommande janvier');
        expect(january.preorders.single.sourceId, 4);
        expect(january.preorders.single.sourceName, 'Hébergement');
        expect(january.totalCents(includePreorders: true), BigInt.from(1100));
      }

      await expectLedger();

      expect(await store!.setSourceFavorite(4, isFavorite: true), isTrue);
      await store!.close();
      store = null;
      store = await openLegacy();

      final reopened = await store!.listSources();
      expect(reopened.first.id, 4);
      expect(reopened.first.isFavorite, isTrue);
      expect(await store!.loadSourceLogo(logoId), bytes);
      await expectLedger();
    },
  );

  test('upgrading v8 preserves dated history through recurring changes and relaunch', () async {
    final legacyPath = '${tempDirectory.path}/legacy_v8.db';
    await _createLegacyDatabase(
      path: legacyPath,
      schemaVersion: 8,
      payments: [
        {
          'id': 42,
          'name': 'Poste',
          'amount_cents': 200,
          'paid_on': '2027-02-28',
        },
      ],
      recurring: [
        {
          'id': 17,
          'kind': 'subscription',
          'name': 'Hébergement',
          'amount_cents': 1000,
          'cadence': 'monthly',
          'first_charge_on': '2027-01-31',
          'source_id': 4,
          'source_name': 'Atelier',
        },
      ],
      sources: [
        {
          'id': 4,
          'name': 'Atelier',
          'name_key': 'atelier',
          'is_builtin': 0,
          'is_favorite': 1,
        },
      ],
      includePreorders: false,
      themeMode: ThemeMode.dark,
    );
    clock = DateTime(2027, 2, 28, 23, 59);
    Future<PaymentStore> openLegacy() => PaymentStore.open(
      factory: databaseFactoryFfi,
      path: legacyPath,
      now: () => clock,
    );
    await store!.close();
    store = await openLegacy();

    final february = await store!.readMonth(DateTime.utc(2027, 2));
    expect(february.expenses.map((expense) => expense.id), [42, 17]);
    expect(february.totalCents(includePreorders: false), BigInt.from(1200));
    expect(await store!.readLedgerPreferences(), (
      includePreorders: false,
      splitTotal: false,
    ));
    expect(await store!.readThemeMode(), ThemeMode.dark);
    expect((await _customSources(store!)).single.isFavorite, isTrue);
    await _withRawLedger(legacyPath, (raw) async {
      expect(await _postedDues(raw), [(17, '2027-01-31', 1000, 'Atelier')]);
      expect(await _postingCursors(raw), [(17, '2027-02-28')]);
    });

    await store!.changeRecurringAmount(
      seriesId: 17,
      effectiveOn: DateTime(2027, 4, 1),
      amountCents: 1500,
    );
    final februaryDue = DateTime(2027, 2, 28, 12);
    await store!.changeRecurringAmount(
      seriesId: 17,
      effectiveOn: februaryDue,
      amountCents: 1100,
    );
    await store!.changeRecurringAmount(
      seriesId: 17,
      effectiveOn: februaryDue,
      amountCents: 1200,
    );

    Future<void> expectMonth(
      int month,
      int day,
      int amount, {
      required int? sourceId,
    }) async {
      final ledger = await store!.readMonth(DateTime.utc(2027, month));
      final occurrence = ledger.expenses
          .whereType<RecurringOccurrence>()
          .single;
      expect(occurrence.date, DateTime.utc(2027, month, day));
      expect(occurrence.amountCents, amount);
      expect(occurrence.sourceName, 'Atelier');
      expect(occurrence.charge.sourceId, sourceId);
      expect(
        ledger.totalCents(includePreorders: false),
        BigInt.from(amount + (month == 2 ? 200 : 0)),
      );
    }

    await expectMonth(1, 31, 1000, sourceId: 4);
    await expectMonth(2, 28, 1200, sourceId: 4);
    await expectMonth(3, 31, 1200, sourceId: 4);
    await expectMonth(4, 30, 1500, sourceId: 4);
    final end = DateTime(2027, 4, 30);
    for (final (effectiveOn, amountCents) in [
      (end, 1800),
      (DateTime(2027, 5, 1), 2000),
    ]) {
      await store!.changeRecurringAmount(
        seriesId: 17,
        effectiveOn: effectiveOn,
        amountCents: amountCents,
      );
    }
    await store!.endRecurringCharge(seriesId: 17, effectiveOn: end);
    await expectMonth(3, 31, 1200, sourceId: 4);
    for (final month in [4, 5]) {
      expect((await store!.readMonth(DateTime(2027, month))).expenses, isEmpty);
    }
    await expectLater(
      store!.endRecurringCharge(seriesId: 17, effectiveOn: end),
      throwsStateError,
    );
    // The chosen date precedes the stop, but its next due is excluded.
    await expectLater(
      store!.changeRecurringAmount(
        seriesId: 17,
        effectiveOn: DateTime(2027, 4, 29),
        amountCents: 1700,
      ),
      throwsArgumentError,
    );
    await expectLater(
      store!.correctRecurringOccurrenceAmount(
        seriesId: 17,
        dueOn: februaryDue,
        amountCents: 900,
      ),
      throwsArgumentError,
    );
    await expectLater(
      store!.changeRecurringAmount(
        seriesId: 17,
        effectiveOn: DateTime(2027, 1, 31),
        amountCents: 900,
      ),
      throwsArgumentError,
    );
    await store!.correctRecurringOccurrenceAmount(
      seriesId: 17,
      dueOn: DateTime(2027, 1, 31),
      amountCents: 900,
    );
    await expectMonth(1, 31, 900, sourceId: 4);
    await expectMonth(2, 28, 1200, sourceId: 4);
    await _withRawLedger(legacyPath, (raw) async {
      expect(await _postedDues(raw), [(17, '2027-01-31', 900, 'Atelier')]);
      expect(await _scheduledPrices(raw), [
        (17, '2027-02-28', 1200),
        (17, '2027-04-01', 1500),
      ]);
    });

    expect(await store!.deleteCustomSource(4), isTrue);
    expect((await store!.createSource('atelier')).id, isNot(4));
    await store!.close();
    clock = DateTime(2027, 3, 1);
    store = await openLegacy();
    for (var pass = 0; pass < 2; pass++) {
      expect((await store!.readMonth(DateTime(2027, 4))).expenses, isEmpty);
      await expectMonth(2, 28, 1200, sourceId: null);
      await expectMonth(1, 31, 900, sourceId: null);
      await expectMonth(3, 31, 1200, sourceId: null);
      expect((await store!.readMonth(DateTime(2027, 5))).expenses, isEmpty);
    }
    // Moving the clock back cannot project a second copy of a booked due or
    // make its historical amount eligible for a series-wide change.
    clock = DateTime(2027, 1, 30);
    await expectLater(
      store!.changeRecurringAmount(
        seriesId: 17,
        effectiveOn: februaryDue,
        amountCents: 500,
      ),
      throwsArgumentError,
    );
    await expectMonth(2, 28, 1200, sourceId: null);
    await _withRawLedger(legacyPath, (raw) async {
      expect(await _postedDues(raw), [
        (17, '2027-01-31', 900, 'Atelier'),
        (17, '2027-02-28', 1200, 'Atelier'),
      ]);
      expect(await _postingCursors(raw), [(17, '2027-03-31')]);
    });
  });

  test(
    'adding a backdated series books its past dues before a ledger read',
    () async {
      clock = DateTime(2027, 3, 31, 23, 59);
      await store!.readMonth(clock);
      final charge = await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Internet',
        amountCents: 1600,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 1, 31, 23),
      );
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), [
          (charge.id, '2027-01-31', 1600, null),
          (charge.id, '2027-02-28', 1600, null),
        ]);
        expect(await _postingCursors(raw), [(charge.id, '2027-03-31')]);
      });
      final today = await store!.readMonth(clock);
      expect(_civilDate(today.expenses.single), '2027-03-31');
      expect(today.totalCents(includePreorders: true), BigInt.from(1600));
    },
  );

  test(
    'yearly projection applies a price and end to the actual clamped date',
    () async {
      clock = DateTime(2027, 2, 28);
      final charge = await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Anniversaire',
        amountCents: 1000,
        cadence: RecurrenceCadence.yearly,
        firstChargeOn: DateTime.utc(2024, 2, 29),
      );
      await store!.changeRecurringAmount(
        seriesId: charge.id,
        effectiveOn: DateTime(2027, 3, 1),
        amountCents: 1200,
      );
      await store!.endRecurringCharge(
        seriesId: charge.id,
        effectiveOn: DateTime(2032, 2, 29),
      );

      final clamped = await store!.readMonth(DateTime.utc(2027, 2));
      expect(_civilDate(clamped.expenses.single), '2027-02-28');
      expect(clamped.expenses.single.amountCents, 1000);
      final anniversary = await store!.readMonth(DateTime.utc(2028, 2));
      expect(_civilDate(anniversary.expenses.single), '2028-02-29');
      expect(anniversary.expenses.single.amountCents, 1200);
      final endMonth = DateTime.utc(2032, 2);
      expect((await store!.readMonth(endMonth)).expenses, isEmpty);

      clock = DateTime(2032, 3, 1);
      expect((await store!.readMonth(endMonth)).expenses, isEmpty);
      final booked = await store!.readMonth(DateTime.utc(2027, 2));
      expect(booked.expenses.single.amountCents, 1000);
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postingCursors(raw), [(charge.id, null)]);
        expect((await _postedDues(raw)).last, (
          charge.id,
          '2031-02-28',
          1200,
          null,
        ));
      });
    },
  );

  test(
    'stopping before the first due clears the cursor without posting a due',
    () async {
      clock = DateTime(2027, 1, 1);
      final charge = await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Report',
        amountCents: 1000,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 2, 28),
      );
      await store!.endRecurringCharge(seriesId: charge.id, effectiveOn: clock);

      clock = DateTime(2027, 3, 1);
      expect((await store!.readMonth(DateTime(2027, 2))).expenses, isEmpty);
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), isEmpty);
        expect(await _postingCursors(raw), [(charge.id, null)]);
      });
    },
  );

  test(
    'a stop cannot include a booked due even when the clock moves back',
    () async {
      clock = DateTime(2027, 3, 1);
      final charge = await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Internet',
        amountCents: 1000,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 1, 31),
      );
      clock = DateTime(2027, 2, 27);
      await expectLater(
        store!.endRecurringCharge(
          seriesId: charge.id,
          effectiveOn: DateTime(2027, 2, 28),
        ),
        throwsArgumentError,
      );
      final month = await store!.readMonth(clock);
      final occurrence = month.expenses.single as RecurringOccurrence;
      expect(occurrence.charge.endsOn, isNull);
      expect(occurrence.amountCents, 1000);
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postingCursors(raw), [(charge.id, '2027-03-31')]);
      });
    },
  );

  test(
    'catch-up during a correction changes only the matching series and date',
    () async {
      clock = DateTime(2027, 1, 1);
      Future<RecurringCharge> addSeries(String name) =>
          store!.addRecurringCharge(
            kind: RecurringKind.payment,
            name: name,
            amountCents: 1000,
            cadence: RecurrenceCadence.monthly,
            firstChargeOn: DateTime(2027, 1, 31),
          );
      final first = await addSeries('Internet');
      final second = await addSeries('Électricité');
      clock = DateTime(2027, 3, 1);
      await store!.correctRecurringOccurrenceAmount(
        seriesId: first.id,
        dueOn: DateTime(2027, 1, 31),
        amountCents: 900,
      );
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), [
          (first.id, '2027-01-31', 900, null),
          (first.id, '2027-02-28', 1000, null),
        ]);
        expect(await _postingCursors(raw), [
          (first.id, '2027-03-31'),
          (second.id, '2027-01-31'),
        ]);
      });
      final january = await store!.readMonth(DateTime(2027, 1));
      expect(
        january.expenses.map((expense) => (expense.id, expense.amountCents)),
        [(first.id, 900), (second.id, 1000)],
      );
    },
  );

  test(
    'recurring mutations reject invalid inputs and missing records',
    () async {
      clock = DateTime(2027, 2, 28);
      final charge = await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Internet',
        amountCents: 1000,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 1, 31),
      );
      final pastDue = DateTime(2027, 1, 31);
      final missingSeries = charge.id + 1;
      await expectLater(
        store!.changeRecurringAmount(
          seriesId: charge.id,
          effectiveOn: clock,
          amountCents: 0,
        ),
        throwsArgumentError,
      );
      await expectLater(
        store!.correctRecurringOccurrenceAmount(
          seriesId: charge.id,
          dueOn: pastDue,
          amountCents: -1,
        ),
        throwsArgumentError,
      );
      await expectLater(
        store!.endRecurringCharge(seriesId: charge.id, effectiveOn: pastDue),
        throwsArgumentError,
      );
      await expectLater(
        store!.endRecurringCharge(
          seriesId: charge.id,
          effectiveOn: DateTime(10000),
        ),
        throwsArgumentError,
      );
      await expectLater(
        store!.changeRecurringAmount(
          seriesId: missingSeries,
          effectiveOn: clock,
          amountCents: 1200,
        ),
        throwsStateError,
      );
      await expectLater(
        store!.endRecurringCharge(seriesId: missingSeries, effectiveOn: clock),
        throwsStateError,
      );
      await expectLater(
        store!.correctRecurringOccurrenceAmount(
          seriesId: missingSeries,
          dueOn: pastDue,
          amountCents: 900,
        ),
        throwsStateError,
      );
      await expectLater(
        store!.correctRecurringOccurrenceAmount(
          seriesId: charge.id,
          dueOn: DateTime(2027, 1, 30),
          amountCents: 900,
        ),
        throwsStateError,
      );
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), [(charge.id, '2027-01-31', 1000, null)]);
        expect(await _scheduledPrices(raw), isEmpty);
        expect(await _postingCursors(raw), [(charge.id, '2027-02-28')]);
      });
    },
  );

  test(
    'a mutation failure after catch-up rolls back dues, cursor and prices',
    () async {
      clock = DateTime(2027, 1, 31);
      final charge = await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Internet',
        amountCents: 1000,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: clock,
      );
      await store!.changeRecurringAmount(
        seriesId: charge.id,
        effectiveOn: DateTime(2027, 2, 28),
        amountCents: 1200,
      );
      await _withRawLedger(databasePath, readOnly: false, (raw) async {
        await raw.execute('''
CREATE TRIGGER fail_price_after_posting
BEFORE INSERT ON recurring_charge_prices
WHEN EXISTS (
  SELECT 1 FROM recurring_occurrences
  WHERE series_id = NEW.series_id AND due_on = '2027-02-28'
) AND EXISTS (
  SELECT 1 FROM recurring_charges
  WHERE id = NEW.series_id AND next_due_on = '2027-03-31'
)
BEGIN
  SELECT RAISE(ABORT, 'price write failed after posting');
END
''');
      });

      clock = DateTime(2027, 3, 1);
      Future<void> changePrice() => store!.changeRecurringAmount(
        seriesId: charge.id,
        effectiveOn: clock,
        amountCents: 1500,
      );
      await expectLater(
        changePrice(),
        throwsA(
          isA<DatabaseException>().having(
            (error) => error.toString(),
            'message',
            contains('price write failed after posting'),
          ),
        ),
      );
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), isEmpty);
        expect(await _postingCursors(raw), [(charge.id, '2027-01-31')]);
        expect(await _scheduledPrices(raw), [(charge.id, '2027-02-28', 1200)]);
      });
      await _withRawLedger(databasePath, readOnly: false, (raw) async {
        await raw.execute('DROP TRIGGER fail_price_after_posting');
      });
      await changePrice();
      final march = await store!.readMonth(DateTime(2027, 3));
      expect(march.expenses.single.amountCents, 1500);
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), [
          (charge.id, '2027-01-31', 1000, null),
          (charge.id, '2027-02-28', 1200, null),
        ]);
        expect(await _postingCursors(raw), [(charge.id, '2027-03-31')]);
        expect(await _scheduledPrices(raw), [
          (charge.id, '2027-02-28', 1200),
          (charge.id, '2027-03-01', 1500),
        ]);
      });
    },
  );

  test(
    'a later catch-up failure rolls back posted dues and cursors together',
    () async {
      clock = DateTime(2000, 1, 1);
      final first = await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Premier',
        amountCents: 1000,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2000, 1, 31),
      );
      final second = await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Deuxième',
        amountCents: 500,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2022, 1, 31),
      );
      await _withRawLedger(databasePath, readOnly: false, (raw) async {
        await raw.insert('recurring_charge_prices', {
          'series_id': first.id,
          'effective_on': '2022-02-28',
          'amount_cents': 1200,
        });
        await raw.execute('''
CREATE TRIGGER fail_second_cursor
BEFORE UPDATE OF next_due_on ON recurring_charges
WHEN OLD.id = ${second.id}
BEGIN
  SELECT RAISE(ABORT, 'cursor write failed');
END
''');
      });

      clock = DateTime(2022, 3, 1);
      final month = DateTime.utc(2022, 2);
      await expectLater(
        store!.readMonth(month),
        throwsA(isA<DatabaseException>()),
      );
      await _withRawLedger(databasePath, (raw) async {
        expect(await _postedDues(raw), isEmpty);
        expect(await _postingCursors(raw), [
          (first.id, '2000-01-31'),
          (second.id, '2022-01-31'),
        ]);
      });
      await _withRawLedger(databasePath, readOnly: false, (raw) async {
        await raw.execute('DROP TRIGGER fail_second_cursor');
      });
      final retried = await store!.readMonth(month);
      expect(retried.expenses.map((expense) => expense.amountCents), [
        1200,
        500,
      ]);
      expect(retried.totalCents(includePreorders: false), BigInt.from(1700));
      await _withRawLedger(databasePath, (raw) async {
        final rows = await _postedDues(raw);
        expect(rows, hasLength(268));
        expect(rows.first, (first.id, '2000-01-31', 1000, null));
        expect(rows, contains((first.id, '2022-02-28', 1200, null)));
        expect(await _postingCursors(raw), [
          (first.id, '2022-03-31'),
          (second.id, '2022-03-31'),
        ]);
      });
    },
  );

  test('pins logo-free and built-in sources until unpinned', () async {
    final zulu = await store!.createSource('Zulu');
    final alfa = await store!.createSource('Alfa');
    final marche = await store!.createSource('Marché');
    expect((await store!.listSources()).map((source) => source.name), <String>[
      'Alfa',
      'Marché',
      'Zulu',
      'Netflix',
      'Spotify',
      'YouTube Premium',
    ]);

    expect(await store!.setSourceFavorite(zulu.id, isFavorite: true), isTrue);
    expect(
      await store!.setSourceFavorite(
        BuiltInExpenseSource.spotify.id,
        isFavorite: true,
      ),
      isTrue,
    );
    var sources = await store!.listSources();
    expect(sources.map((source) => source.name), <String>[
      'Zulu',
      'Spotify',
      'Alfa',
      'Marché',
      'Netflix',
      'YouTube Premium',
    ]);
    expect(sources.take(2).every((source) => source.isFavorite), isTrue);
    expect(sources.skip(2).every((source) => !source.isFavorite), isTrue);
    expect(
      sources.singleWhere((source) => source.name == 'Zulu').isFavorite,
      isTrue,
    );
    expect(
      sources.singleWhere((source) => source.name == 'Spotify').isBuiltIn,
      isTrue,
    );

    final catalogBeforeMissingWrite = <(int, String, bool, bool)>[
      for (final source in sources)
        (source.id, source.name, source.isBuiltIn, source.isFavorite),
    ];
    expect(await store!.setSourceFavorite(999, isFavorite: true), isFalse);
    expect(<(int, String, bool, bool)>[
      for (final source in await store!.listSources())
        (source.id, source.name, source.isBuiltIn, source.isFavorite),
    ], catalogBeforeMissingWrite);

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    sources = await store!.listSources();
    expect(sources.map((source) => source.name), <String>[
      'Zulu',
      'Spotify',
      'Alfa',
      'Marché',
      'Netflix',
      'YouTube Premium',
    ]);
    expect(sources.first.isFavorite, isTrue);

    expect(
      await store!.setSourceFavorite(
        BuiltInExpenseSource.spotify.id,
        isFavorite: false,
      ),
      isTrue,
    );
    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
    );

    sources = await store!.listSources();
    expect(sources.map((source) => source.name), <String>[
      'Zulu',
      'Alfa',
      'Marché',
      'Netflix',
      'Spotify',
      'YouTube Premium',
    ]);
    expect(sources.first.id, zulu.id);
    expect(
      sources.singleWhere((source) => source.id == alfa.id).isFavorite,
      isFalse,
    );
    expect(
      sources
          .singleWhere((source) => source.id == BuiltInExpenseSource.spotify.id)
          .isFavorite,
      isFalse,
    );
    expect(
      sources.singleWhere((source) => source.id == marche.id).isBuiltIn,
      isFalse,
    );
  });

  test('stores a purchase as one raw row and deletes only it', () async {
    final fnac = await store!.createSource('Fnac');
    final kept = await store!.addPayment(
      name: 'Ordinaire',
      amountCents: 100,
      date: DateTime.utc(2026, 12, 5),
    );
    final schedule = InstallmentSchedule(
      totalCents: 10000,
      count: 3,
      firstPaymentOn: DateTime.utc(2027, 1, 31),
    );
    final casque = await store!.addInstallmentPurchase(
      name: 'Casque',
      schedule: schedule,
      source: fnac,
    );
    expect(casque.id, greaterThan(0));
    expect(casque.name, 'Casque');
    expect(identical(casque.schedule, schedule), isTrue);
    expect(casque.schedule.totalCents, 10000);
    expect(casque.schedule.count, 3);
    expect(casque.schedule.firstPaymentOn, DateTime.utc(2027, 1, 31));
    expect(casque.schedule.lastPaymentOn, DateTime.utc(2027, 3, 31));
    expect(casque.sourceId, fnac.id);
    expect(casque.sourceName, 'Fnac');

    final velo = await store!.addInstallmentPurchase(
      name: 'Vélo',
      schedule: InstallmentSchedule(
        totalCents: 1200,
        count: 2,
        firstPaymentOn: DateTime.utc(2027, 2, 28),
      ),
    );
    expect(velo.sourceId, isNull);
    expect(velo.sourceName, isNull);

    // A source that does not exist in the catalog is refused by the
    // foreign key and leaves no row behind.
    await expectLater(
      store!.addInstallmentPurchase(
        name: 'Fantôme',
        schedule: schedule,
        source: const ExpenseSource(id: 999, name: 'Fantôme', isBuiltIn: false),
      ),
      throwsA(isA<DatabaseException>()),
    );

    Future<void> expectRowsAfterReopen() async {
      await _withRawLedger(databasePath, (raw) async {
        expect(await _installmentRows(raw), [
          (
            casque.id,
            'Casque',
            10000,
            3,
            '2027-01-31',
            '2027-03-31',
            fnac.id,
            'Fnac',
          ),
          (velo.id, 'Vélo', 1200, 2, '2027-02-28', '2027-03-28', null, null),
        ]);
        // The purchase writes no expense, series or dated occurrence.
        final payments = await raw.query(
          'payments',
          columns: const <String>['id', 'name'],
          orderBy: 'id',
        );
        expect(payments, [
          <String, Object?>{'id': kept.id, 'name': 'Ordinaire'},
        ]);
        expect(await raw.query('recurring_charges'), isEmpty);
        expect(await raw.query('recurring_occurrences'), isEmpty);
        final indexes = await raw.query(
          'sqlite_master',
          columns: const <String>['name'],
          where: "type = 'index' AND tbl_name = 'installment_purchases'",
          orderBy: 'name',
        );
        expect(indexes.map((row) => row['name']), <String>[
          'installment_purchases_dates',
          'installment_purchases_source_id',
        ]);
      });
    }

    await expectRowsAfterReopen();

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
      now: () => clock,
    );
    await expectRowsAfterReopen();

    // Deleting the source clears the link but keeps the frozen name.
    expect(await store!.deleteCustomSource(fnac.id), isTrue);
    await _withRawLedger(databasePath, (raw) async {
      expect(await _installmentRows(raw), [
        (
          casque.id,
          'Casque',
          10000,
          3,
          '2027-01-31',
          '2027-03-31',
          null,
          'Fnac',
        ),
        (velo.id, 'Vélo', 1200, 2, '2027-02-28', '2027-03-28', null, null),
      ]);
    });

    await store!.deleteInstallmentPurchase(casque.id);
    await _withRawLedger(databasePath, (raw) async {
      expect(await _installmentRows(raw), [
        (velo.id, 'Vélo', 1200, 2, '2027-02-28', '2027-03-28', null, null),
      ]);
      final payments = await raw.query('payments', orderBy: 'id');
      expect(payments.single['name'], 'Ordinaire');
    });

    await expectLater(
      store!.deleteInstallmentPurchase(casque.id),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'Installment purchase ${casque.id} does not exist.',
        ),
      ),
    );

    await store!.close();
    store = await PaymentStore.open(
      factory: databaseFactoryFfi,
      path: databasePath,
      now: () => clock,
    );
    await store!.deleteInstallmentPurchase(velo.id);
    await _withRawLedger(databasePath, (raw) async {
      expect(await _installmentRows(raw), isEmpty);
      final payments = await raw.query('payments', orderBy: 'id');
      expect(payments.single['name'], 'Ordinaire');
    });
  });

  test('a refused installment deletion keeps the row and can retry', () async {
    final purchase = await store!.addInstallmentPurchase(
      name: 'Casque',
      schedule: InstallmentSchedule(
        totalCents: 10000,
        count: 3,
        firstPaymentOn: DateTime.utc(2027, 1, 31),
      ),
    );
    await _withRawLedger(databasePath, readOnly: false, (raw) async {
      await raw.execute('''
CREATE TRIGGER fail_installment_delete
BEFORE DELETE ON installment_purchases
WHEN OLD.id = ${purchase.id}
BEGIN
  SELECT RAISE(ABORT, 'installment delete failed');
END
''');
    });

    await expectLater(
      store!.deleteInstallmentPurchase(purchase.id),
      throwsA(
        isA<DatabaseException>().having(
          (error) => error.toString(),
          'message',
          contains('installment delete failed'),
        ),
      ),
    );
    await _withRawLedger(databasePath, (raw) async {
      expect(await _installmentRows(raw), [
        (
          purchase.id,
          'Casque',
          10000,
          3,
          '2027-01-31',
          '2027-03-31',
          null,
          null,
        ),
      ]);
    });

    await _withRawLedger(databasePath, readOnly: false, (raw) async {
      await raw.execute('DROP TRIGGER fail_installment_delete');
    });
    await store!.deleteInstallmentPurchase(purchase.id);
    await _withRawLedger(databasePath, (raw) async {
      expect(await _installmentRows(raw), isEmpty);
    });
    await expectLater(
      store!.deleteInstallmentPurchase(purchase.id),
      throwsStateError,
    );
  });

  test(
    'projects one installment per month across reopen and deletion',
    () async {
      clock = DateTime(2027, 2, 15);
      final fnac = await store!.createSource('Fnac');
      final purchase = await store!.addInstallmentPurchase(
        name: 'Casque',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime.utc(2027, 1, 31),
        ),
        source: fnac,
      );
      await store!.close();
      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
        now: () => clock,
      );

      // Read out of order: only the displayed month's installment counts.
      final byMonth = <int, MonthExpenses>{};
      for (final month in [3, 12, 4, 1, 2]) {
        final year = month == 12 ? 2026 : 2027;
        byMonth[month] = await store!.readMonth(DateTime.utc(year, month));
      }
      expect(
        [
          for (final month in [12, 1, 2, 3, 4])
            byMonth[month]!.totalCents(includePreorders: false),
        ],
        [
          BigInt.zero,
          BigInt.from(3333),
          BigInt.from(3333),
          BigInt.from(3334),
          BigInt.zero,
        ],
      );
      for (final (month, number, day, amount) in [
        (1, 1, 31, 3333),
        (2, 2, 28, 3333),
        (3, 3, 31, 3334),
      ]) {
        final occurrence = byMonth[month]!.expenses
            .whereType<InstallmentOccurrence>()
            .single;
        expect(occurrence.purchase.id, purchase.id);
        expect(occurrence.id, purchase.id);
        expect(occurrence.name, 'Casque');
        expect(occurrence.purchase.sourceId, fnac.id);
        expect(occurrence.purchase.sourceName, 'Fnac');
        expect(occurrence.due, (
          number: number,
          date: DateTime.utc(2027, month, day),
          amountCents: amount,
        ));
        expect(occurrence.date, DateTime.utc(2027, month, day));
        expect(occurrence.amountCents, amount);
      }
      expect(byMonth[12]!.expenses, isEmpty);
      expect(byMonth[4]!.expenses, isEmpty);

      // Same-day order: payment, recurring occurrence, then installment.
      final february28 = DateTime.utc(2027, 2, 28);
      final payment = await store!.addPayment(
        name: 'Ordinaire',
        amountCents: 200,
        date: february28,
      );
      final series = await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Série',
        amountCents: 300,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: february28,
      );
      await store!.addPayment(
        name: 'Précommande',
        amountCents: 400,
        date: february28,
        isPreorder: true,
      );
      final february = await store!.readMonth(DateTime.utc(2027, 2));
      expect(february.expenses.map((expense) => expense.runtimeType), <Type>[
        Payment,
        RecurringOccurrence,
        InstallmentOccurrence,
      ]);
      // Equal ids across the three tables: rank, not id, decides this order.
      expect(payment.id, purchase.id);
      expect(series.id, purchase.id);
      expect(february.expenses.map((expense) => expense.id), <int>[
        payment.id,
        series.id,
        purchase.id,
      ]);
      expect(february.totalCents(includePreorders: false), BigInt.from(3833));
      expect(february.totalCents(includePreorders: true), BigInt.from(4233));
      expect(february.preorders.single.amountCents, 400);

      // Past months stay readable after the last installment and after the
      // linked source is deleted (frozen name, cleared link).
      clock = DateTime(2027, 4, 15);
      final marchAgain = await store!.readMonth(DateTime.utc(2027, 3));
      expect(
        marchAgain.expenses
            .whereType<InstallmentOccurrence>()
            .single
            .due
            .number,
        3,
      );
      expect(await store!.deleteCustomSource(fnac.id), isTrue);
      final unlinked = (await store!.readMonth(DateTime.utc(2027, 3))).expenses
          .whereType<InstallmentOccurrence>()
          .single;
      expect(unlinked.purchase.sourceId, isNull);
      expect(unlinked.purchase.sourceName, 'Fnac');
      expect(unlinked.name, 'Casque');

      await store!.deleteInstallmentPurchase(purchase.id);
      await store!.close();
      store = await PaymentStore.open(
        factory: databaseFactoryFfi,
        path: databasePath,
        now: () => clock,
      );
      for (final month in [1, 2, 3]) {
        expect(
          (await store!.readMonth(DateTime.utc(2027, month))).expenses
              .whereType<InstallmentOccurrence>(),
          isEmpty,
        );
      }
      final januaryAfter = await store!.readMonth(DateTime.utc(2027, 1));
      expect(januaryAfter.expenses, isEmpty);
      expect(januaryAfter.totalCents(includePreorders: false), BigInt.zero);
      final februaryAfter = await store!.readMonth(DateTime.utc(2027, 2));
      expect(
        februaryAfter.totalCents(includePreorders: false),
        BigInt.from(500),
      );
      expect(
        februaryAfter.totalCents(includePreorders: true),
        BigInt.from(900),
      );
      final marchAfter = await store!.readMonth(DateTime.utc(2027, 3));
      expect(marchAfter.expenses.map((expense) => expense.name), <String>[
        'Série',
      ]);
      expect(marchAfter.totalCents(includePreorders: false), BigInt.from(300));
      await expectLater(
        store!.deleteInstallmentPurchase(purchase.id),
        throwsStateError,
      );
    },
  );

  test(
    'fails a month whose stored installment bounds are inconsistent',
    () async {
      await _withRawLedger(databasePath, readOnly: false, (raw) async {
        await raw.insert('installment_purchases', <String, Object?>{
          'name': 'Bornes fausses',
          'total_cents': 10000,
          'installment_count': 2,
          'first_payment_on': '2027-01-31',
          // The schedule derives 2027-02-28; March matches only the stored end.
          'last_payment_on': '2027-04-30',
        });
      });
      await expectLater(
        store!.readMonth(DateTime.utc(2027, 3)),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('inconsistent dates'),
          ),
        ),
      );
    },
  );
}

Future<List<(int, String, int, int, String, String, int?, String?)>>
_installmentRows(Database raw) async {
  final rows = await raw.query(
    'installment_purchases',
    columns: const <String>[
      'id',
      'name',
      'total_cents',
      'installment_count',
      'first_payment_on',
      'last_payment_on',
      'source_id',
      'source_name',
    ],
    orderBy: 'id',
  );
  return <(int, String, int, int, String, String, int?, String?)>[
    for (final row in rows)
      (
        row['id'] as int,
        row['name'] as String,
        row['total_cents'] as int,
        row['installment_count'] as int,
        row['first_payment_on'] as String,
        row['last_payment_on'] as String,
        row['source_id'] as int?,
        row['source_name'] as String?,
      ),
  ];
}

Future<List<String>> _languagePreferences(Database raw) async {
  final rows = await raw.query(
    'language_preferences',
    columns: const <String>['language'],
    orderBy: 'id',
  );
  return <String>[for (final row in rows) row['language'] as String];
}

Future<void> _createLegacyDatabase({
  required String path,
  required int schemaVersion,
  required List<Map<String, Object?>> payments,
  List<Map<String, Object?>> recurring = const <Map<String, Object?>>[],
  List<Map<String, Object?>> sources = const <Map<String, Object?>>[],
  List<Map<String, Object?>> logos = const <Map<String, Object?>>[],
  bool? includePreorders,
  ThemeMode? themeMode,
}) async {
  final database = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: schemaVersion,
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
        if (schemaVersion < 2) return;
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
        if (schemaVersion < 3) return;
        await database.execute(
          'ALTER TABLE payments ADD COLUMN is_preorder '
          'INTEGER NOT NULL DEFAULT 0 CHECK(is_preorder IN (0, 1))',
        );
        await database.execute('''
CREATE TABLE ledger_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  include_preorders INTEGER NOT NULL CHECK(include_preorders IN (0, 1))
)
''');
        if (schemaVersion < 4) return;
        await database.execute('''
CREATE TABLE appearance_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  theme_mode TEXT NOT NULL CHECK(theme_mode IN ('system', 'light', 'dark'))
)
''');
        if (schemaVersion < 5) return;
        await database.execute('''
CREATE TABLE expense_sources(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL UNIQUE,
  is_builtin INTEGER NOT NULL CHECK(is_builtin IN (0, 1))
)
''');
        for (final builtIn in BuiltInExpenseSource.values) {
          await database.insert('expense_sources', <String, Object?>{
            'id': builtIn.id,
            'name': builtIn.label,
            'name_key': builtIn.label.toLowerCase(),
            'is_builtin': 1,
          });
        }
        for (final table in const <String>['payments', 'recurring_charges']) {
          await database.execute(
            'ALTER TABLE $table ADD COLUMN source_id INTEGER '
            'REFERENCES expense_sources(id) ON DELETE SET NULL',
          );
          await database.execute(
            'ALTER TABLE $table ADD COLUMN source_name TEXT',
          );
          await database.execute(
            'CREATE INDEX ${table}_source_id ON $table(source_id)',
          );
        }
        if (schemaVersion >= 6) {
          await database.execute(
            'ALTER TABLE expense_sources ADD COLUMN logo_id TEXT',
          );
        }
        if (schemaVersion >= 7) {
          await database.execute('''
CREATE TABLE selected_source_logos(
  id TEXT NOT NULL PRIMARY KEY,
  png BLOB NOT NULL
)
''');
          await database.execute(
            'CREATE INDEX expense_sources_logo_id '
            'ON expense_sources(logo_id)',
          );
          const pruneUnreferencedLogo = '''
  DELETE FROM selected_source_logos
  WHERE id = OLD.logo_id
    AND NOT EXISTS (
      SELECT 1 FROM expense_sources WHERE logo_id = OLD.logo_id
    );
''';
          await database.execute('''
CREATE TRIGGER prune_source_logo_after_update
AFTER UPDATE OF logo_id ON expense_sources
WHEN OLD.logo_id IS NOT NULL AND NEW.logo_id IS NOT OLD.logo_id
BEGIN
$pruneUnreferencedLogo
END
''');
          await database.execute('''
CREATE TRIGGER prune_source_logo_after_delete
AFTER DELETE ON expense_sources
WHEN OLD.logo_id IS NOT NULL
BEGIN
$pruneUnreferencedLogo
END
''');
        }
        if (schemaVersion >= 8) {
          await database.execute(
            'ALTER TABLE expense_sources ADD COLUMN is_favorite INTEGER '
            'NOT NULL DEFAULT 0 CHECK(is_favorite IN (0, 1))',
          );
        }
      },
    ),
  );
  try {
    for (final source in sources) {
      await database.insert('expense_sources', source);
    }
    for (final logo in logos) {
      await database.insert('selected_source_logos', logo);
    }
    for (final payment in payments) {
      await database.insert('payments', payment);
    }
    for (final charge in recurring) {
      await database.insert('recurring_charges', charge);
    }
    if (includePreorders != null) {
      await database.insert('ledger_preferences', <String, Object?>{
        'id': 1,
        'include_preorders': includePreorders ? 1 : 0,
      });
    }
    if (themeMode != null) {
      await database.insert('appearance_preferences', <String, Object?>{
        'id': 1,
        'theme_mode': themeMode.name,
      });
    }
  } finally {
    await database.close();
  }
}

Future<void> _restoreV14(Database raw) async {
  await raw.execute('DROP TABLE currency_conversions');
  await raw.execute(
    'ALTER TABLE recurring_charges DROP COLUMN next_due_amount',
  );
  await raw.execute(
    'ALTER TABLE installment_purchases DROP COLUMN due_amounts',
  );
}

Future<void> _restoreLegacyLedgerPreferences(Database raw) async {
  await raw.execute('DROP TABLE spending_limits');
  await raw.execute(
    'ALTER TABLE ledger_preferences RENAME TO ledger_preferences_v13',
  );
  await raw.execute('''
CREATE TABLE ledger_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  include_preorders INTEGER NOT NULL CHECK(include_preorders IN (0, 1))
)
''');
  await raw.execute(
    'INSERT INTO ledger_preferences(id, include_preorders) '
    'SELECT id, include_preorders FROM ledger_preferences_v13',
  );
  await raw.execute('DROP TABLE ledger_preferences_v13');
}

Future<void> _withRawLedger(
  String path,
  Future<void> Function(Database) readOrWrite, {
  bool readOnly = true,
}) async {
  final raw = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(singleInstance: false, readOnly: readOnly),
  );
  try {
    await readOrWrite(raw);
  } finally {
    await raw.close();
  }
}

Future<List<(int, String, int, String?)>> _postedDues(Database raw) async {
  final rows = await raw.query(
    'recurring_occurrences',
    orderBy: 'series_id, due_on',
  );
  return [
    for (final row in rows)
      (
        row['series_id'] as int,
        row['due_on'] as String,
        row['amount_cents'] as int,
        row['source_name'] as String?,
      ),
  ];
}

Future<List<(int, String?)>> _postingCursors(Database raw) async {
  final rows = await raw.query(
    'recurring_charges',
    columns: ['id', 'next_due_on'],
    orderBy: 'id',
  );
  return [
    for (final row in rows) (row['id'] as int, row['next_due_on'] as String?),
  ];
}

Future<List<(int, String, int)>> _scheduledPrices(Database raw) async {
  final rows = await raw.query(
    'recurring_charge_prices',
    orderBy: 'series_id, effective_on',
  );
  return [
    for (final row in rows)
      (
        row['series_id'] as int,
        row['effective_on'] as String,
        row['amount_cents'] as int,
      ),
  ];
}

Future<List<ExpenseSource>> _customSources(PaymentStore store) async {
  final sources = await store.listSources();
  return sources.where((source) => !source.isBuiltIn).toList();
}

void _expectSplit(
  MonthExpenses month,
  SplitTotal withPreorders,
  SplitTotal withoutPreorders,
) {
  final splitWith = month.splitCents(includePreorders: true);
  final splitWithout = month.splitCents(includePreorders: false);
  expect(splitWith, withPreorders);
  expect(splitWithout, withoutPreorders);
  expect(
    splitWith.toDateCents + splitWith.expectedCents,
    month.totalCents(includePreorders: true),
  );
  expect(
    splitWithout.toDateCents + splitWithout.expectedCents,
    month.totalCents(includePreorders: false),
  );
}

String _civilDate(LedgerExpense expense) {
  final date = expense.date;
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
