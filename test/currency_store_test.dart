import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/payments/currency.dart';
import 'package:tana/payments/installment.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/recurrence.dart';

class _Feed implements FxProvider {
  _Feed(this.rates);

  final List<FxRate> rates;
  int calls = 0;
  Future<void> Function()? onFetch;

  @override
  Future<List<FxRate>> fetch(LedgerCurrency from, LedgerCurrency to) async {
    calls++;
    await onFetch?.call();
    return rates;
  }
}

FxRate _rate(DateTime date, String target) =>
    FxRate(date: date, sourceRate: '1', targetRate: target);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory directory;
  late String path;
  late PaymentStore store;
  late DateTime clock;
  late _Feed feed;

  Future<PaymentStore> open() => PaymentStore.open(
    factory: databaseFactoryFfi,
    path: path,
    now: () => clock,
  );

  Future<void> reopen() async {
    await store.close();
    store = await open();
  }

  Future<void> raw(Future<void> Function(Database) run) async {
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await run(db);
    } finally {
      await db.close();
    }
  }

  Future<CurrencyPreview> preview([LedgerCurrency to = LedgerCurrency.usd]) =>
      store.previewCurrency(to, provider: feed);

  Future<MonthExpenses> month(int number) =>
      store.readMonth(DateTime.utc(2027, number));

  Future<int> singleAmount(int number) async =>
      (await month(number)).expenses.single.amountCents;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('tana_fx_');
    path = '${directory.path}/ledger.db';
    clock = DateTime(2027, 3, 31, 23);
    feed = _Feed([
      _rate(DateTime.utc(2027, 1, 29), '1.5'),
      _rate(DateTime.utc(2027, 2, 26), '2'),
      _rate(DateTime.utc(2027, 3, 31), '3'),
      // Deliberately ahead of the device clock to distinguish today from latest.
      _rate(DateTime.utc(2027, 4, 1), '4'),
    ]);
    store = await open();
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test(
    'empty ledger changes offline independently of language and preferences',
    () async {
      await store.setLanguage(AppLanguage.fr);
      await store.setLedgerPreferences((
        includePreorders: false,
        splitTotal: true,
      ));
      expect(await store.readCurrency(), LedgerCurrency.eur);
      final plan = await preview(LedgerCurrency.jpy);
      expect(plan.count, 0);
      expect(plan.rates, isEmpty);
      expect(plan.before, BigInt.zero);
      expect(plan.after, BigInt.zero);
      expect(await store.readCurrency(), LedgerCurrency.eur);
      await store.applyCurrency(plan);
      await reopen();
      expect(await store.readCurrency(), LedgerCurrency.jpy);
      expect(await store.readLanguage(), AppLanguage.fr);
      expect(await store.readLedgerPreferences(), (
        includePreorders: false,
        splitTotal: true,
      ));
      expect(feed.calls, 0);
    },
  );

  test('dated payments use prior publication, inclusive today; latest for future and limits', () async {
    await store.addPayment(
      name: 'Weekend',
      amountCents: 101,
      date: DateTime(2027, 1, 31),
    );
    await store.addPayment(name: 'Today', amountCents: 20, date: clock);
    await store.addPayment(
      name: 'Preorder',
      amountCents: 30,
      date: DateTime(2027, 5),
      isPreorder: true,
    );
    await store.setSpendingLimit(130);
    await store.setSpendingLimit(170, month: DateTime(2027, 1));
    final plan = await preview();
    expect(plan.from, LedgerCurrency.eur);
    expect(plan.to, LedgerCurrency.usd);
    expect(plan.before, BigInt.from(151));
    expect(plan.after, BigInt.from(332));
    expect(plan.count, 5);
    expect(plan.rates.map((rate) => rate.date), [
      DateTime.utc(2027, 1, 29),
      DateTime.utc(2027, 3, 31),
      DateTime.utc(2027, 4, 1),
    ]);
    expect(plan.rates.clear, throwsUnsupportedError);
    feed.rates.clear();
    expect(await singleAmount(1), 101);
    expect(await store.readDefaultLimit(), 130);
    await store.applyCurrency(plan);
    await reopen();
    expect(await store.readCurrency(), LedgerCurrency.usd);
    expect(await singleAmount(1), 152);
    expect(await singleAmount(3), 60);
    expect((await month(5)).preorders.single.amountCents, 120);
    expect((await month(1)).overrideLimitCents, 680);
    expect(await store.readDefaultLimit(), 520);
    expect(feed.calls, 1);
    await raw((db) async {
      final log = (await db.query('currency_conversions')).single;
      expect(log['from_code'], 'EUR');
      expect(log['to_code'], 'USD');
      expect(log['source'], '_Feed');
      expect(log['converted_on'], '2027-03-31');
      expect(jsonDecode(log['rates'] as String), [
        {'date': '2027-01-29', 'sourceRate': '1', 'targetRate': '1.5'},
        {'date': '2027-03-31', 'sourceRate': '1', 'targetRate': '3'},
        {'date': '2027-04-01', 'sourceRate': '1', 'targetRate': '4'},
      ]);
    });
  });

  test('a limit alone requires a quote, but is not an expense', () async {
    await store.setSpendingLimit(300);
    final plan = await preview();
    expect(plan.count, 1);
    expect(plan.before, BigInt.zero);
    expect(plan.after, BigInt.zero);
    expect(plan.rates.single.date, DateTime.utc(2027, 4));
    feed.rates.clear();
    await expectLater(preview(), throwsStateError);
    expect(await store.readDefaultLimit(), 300);
    expect(await store.readCurrency(), LedgerCurrency.eur);
  });

  test('missing early rate and unrepresentable amounts leave the original ledger intact', () async {
    final payment = await store.addPayment(
      name: 'Old',
      amountCents: 1,
      date: DateTime(2027, 1, 28),
    );
    await expectLater(preview(), throwsStateError);
    expect(await singleAmount(1), 1);
    feed.rates.insert(0, _rate(DateTime.utc(2027, 1), '10'));
    await expectLater(preview(LedgerCurrency.jpy), throwsRangeError);
    expect(await store.readCurrency(), LedgerCurrency.eur);
    expect(await singleAmount(1), 1);
    await store.deletePayment(payment.id);
    // Each converted due fits an SQLite integer; their sum does not.
    await store.addInstallmentPurchase(
      name: 'Large',
      schedule: InstallmentSchedule(
        totalCents: 6000000000000000000,
        count: 2,
        firstPaymentOn: DateTime(2027, 2, 28),
      ),
    );
    await expectLater(preview(), throwsRangeError);
    expect(await singleAmount(2), 3000000000000000000);
    expect(await store.readCurrency(), LedgerCurrency.eur);
  });

  test(
    'rounds each component in destination units before computing totals',
    () async {
      feed = _Feed([_rate(DateTime.utc(2027, 1), '150')]);
      for (final name in ['A', 'B']) {
        await store.addPayment(name: name, amountCents: 1, date: clock);
      }
      final plan = await preview(LedgerCurrency.jpy);
      expect(plan.after, BigInt.from(4));
      await store.applyCurrency(plan);
      final march = await month(3);
      expect(march.expenses.map((entry) => entry.amountCents), [2, 2]);
      expect(march.totalCents(includePreorders: true), BigInt.from(4));
    },
  );

  test('converted installments retain each due, total and source through reconversion and deletion', () async {
    final source = await store.createSource('Vendor');
    final purchase = await store.addInstallmentPurchase(
      name: 'Chair',
      schedule: InstallmentSchedule(
        totalCents: 403,
        count: 4,
        firstPaymentOn: DateTime(2027, 1, 31),
      ),
      source: source,
    );
    final plan = await preview();
    expect(plan.before, BigInt.from(403));
    expect(plan.count, 4);
    expect(plan.after, BigInt.from(1062));
    await store.applyCurrency(plan);
    await store.deleteCustomSource(source.id);
    await reopen();
    final feb = (await month(2)).expenses.single as InstallmentOccurrence;
    expect(feb.date, DateTime.utc(2027, 2, 28));
    expect(feb.purchase.sourceName, 'Vendor');
    expect(feb.purchase.schedule.totalCents, 1062);
    expect(feb.purchase.schedule.amounts, [150, 200, 300, 412]);
    expect(() => feb.purchase.schedule.amounts![0] = 0, throwsUnsupportedError);
    for (var i = 0; i < 4; i++) {
      expect(
        await singleAmount(i + 1),
        feb.purchase.schedule.dueAt(i).amountCents,
      );
    }
    final second = await preview(LedgerCurrency.gbp);
    expect(second.before, plan.after);
    await store.applyCurrency(second);
    await reopen();
    for (var i = 0; i < 4; i++) {
      expect(await singleAmount(i + 1), [225, 400, 900, 1648][i]);
    }
    await store.deleteInstallmentPurchase(purchase.id);
    await reopen();
    for (var i = 1; i <= 4; i++) {
      expect((await month(i)).expenses, isEmpty);
    }
    await raw((db) async {
      expect(await db.query('currency_conversions'), hasLength(2));
    });
  });

  test('posted corrections, unposted dues and today use dated rates, not the converted prices', () async {
    clock = DateTime(2027, 2, 1);
    final charge = await store.addRecurringCharge(
      kind: RecurringKind.subscription,
      name: 'Service',
      amountCents: 100,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: DateTime(2027, 1, 31),
    );
    await store.correctRecurringOccurrenceAmount(
      seriesId: charge.id,
      dueOn: DateTime(2027, 1, 31),
      amountCents: 51,
    );
    await store.changeRecurringAmount(
      seriesId: charge.id,
      amountCents: 201,
      effectiveOn: DateTime(2027, 3),
    );
    await store.changeRecurringAmount(
      seriesId: charge.id,
      amountCents: 101,
      effectiveOn: clock,
    );
    clock = DateTime(2027, 3, 31);
    final plan = await preview();
    expect(plan.count, 6);
    expect(plan.before, BigInt.from(353));
    expect(plan.after, BigInt.from(882));
    await raw((db) async {
      expect(await db.query('recurring_occurrences'), hasLength(1));
      expect(
        (await db.query('recurring_charges')).single['next_due_on'],
        '2027-02-28',
      );
    });
    await store.applyCurrency(plan);
    await reopen();
    expect(await singleAmount(1), 77);
    expect(await singleAmount(2), 202);
    expect(await singleAmount(3), 603);
    expect(await singleAmount(4), 804);
    final current = (await month(3)).expenses.single as RecurringOccurrence;
    expect(current.charge.amountCents, 400);
    await store.changeRecurringAmount(
      seriesId: charge.id,
      amountCents: 17,
      effectiveOn: DateTime(2027, 5),
    );
    expect(await singleAmount(3), 603);
    clock = DateTime(2027, 4);
    expect(await singleAmount(3), 603);
    expect(await singleAmount(4), 804);
    expect(await singleAmount(5), 17);
    await reopen();
    expect(await singleAmount(3), 603);
  });

  test(
    'clock rollback: only the governing price replaces a converted due',
    () async {
      clock = DateTime(2027, 3, 29);
      final charge = await store.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Rent',
        amountCents: 100,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 3, 31),
      );
      final governing = DateTime(2027, 3, 30);
      await store.changeRecurringAmount(
        seriesId: charge.id,
        amountCents: 201,
        effectiveOn: governing,
      );
      clock = DateTime(2027, 3, 31);
      await store.applyCurrency(await preview());
      expect(await singleAmount(3), 603); // March 31 rate: 3
      expect(await singleAmount(4), 804); // Latest rate: 4

      clock = DateTime(2027, 3, 29);
      await store.changeRecurringAmount(
        seriesId: charge.id,
        amountCents: 12,
        effectiveOn: clock,
      );
      await reopen();
      expect(await singleAmount(3), 603);
      expect(await singleAmount(4), 804);
      await store.changeRecurringAmount(
        seriesId: charge.id,
        amountCents: 45,
        effectiveOn: governing,
      );
      expect(await singleAmount(3), 45);
      expect(await singleAmount(4), 45);
    },
  );

  test(
    'today remains editable, stoppable and independent of the next price',
    () async {
      final charge = await store.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Rent',
        amountCents: 100,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: clock,
      );
      await store.applyCurrency(await preview());
      await store.applyCurrency(await preview(LedgerCurrency.gbp));
      expect(await singleAmount(3), 900);
      expect(await singleAmount(4), 1600);
      await store.changeRecurringAmount(
        seriesId: charge.id,
        amountCents: 123,
        effectiveOn: clock,
      );
      expect(await singleAmount(3), 123);
      expect(await singleAmount(4), 123);
      await store.applyCurrency(await preview());
      await store.endRecurringCharge(seriesId: charge.id, effectiveOn: clock);
      expect((await month(3)).expenses, isEmpty);
      expect((await month(4)).expenses, isEmpty);
    },
  );

  test(
    'an edit during fetch is not blocked or overwritten by confirmation',
    () async {
      await store.setSpendingLimit(50);
      feed.onFetch = () => store.setSpendingLimit(70);
      final plan = await preview();
      await expectLater(store.applyCurrency(plan), throwsStateError);
      expect(await store.readCurrency(), LedgerCurrency.eur);
      expect(await store.readDefaultLimit(), 70);
    },
  );

  test(
    'rejects changed dates, ledger identity, day rollover and reused previews',
    () async {
      final empty = await preview();
      final entry = await store.addPayment(
        name: 'Book',
        amountCents: 8,
        date: clock,
      );
      await expectLater(store.applyCurrency(empty), throwsStateError);
      final moved = await preview();
      await store.updatePayment(
        payment: entry,
        name: entry.name,
        amountCents: 8,
        date: DateTime(2027, 1, 30),
      );
      await expectLater(store.applyCurrency(moved), throwsStateError);
      final addedLimit = await preview();
      await store.setSpendingLimit(80);
      await expectLater(store.applyCurrency(addedLimit), throwsStateError);
      final rollover = await preview();
      clock = DateTime(2027, 4);
      await expectLater(store.applyCurrency(rollover), throwsStateError);
      final priorStore = await preview();
      await reopen();
      await expectLater(store.applyCurrency(priorStore), throwsStateError);
      expect(await store.readCurrency(), LedgerCurrency.eur);
      expect(await singleAmount(1), 8);
      final accepted = await preview();
      await store.setLanguage(AppLanguage.en);
      await store.applyCurrency(accepted);
      await expectLater(store.applyCurrency(accepted), throwsStateError);
      expect(await singleAmount(1), 12);
      expect(await store.readDefaultLimit(), 320);
    },
  );

  test(
    'skipped cursor advancement rolls back catch-up and conversion',
    () async {
      clock = DateTime(2027, 1, 31);
      await store.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Rent',
        amountCents: 100,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: clock,
      );
      clock = DateTime(2027, 3, 31);
      final plan = await preview();
      await raw((db) async {
        await db.execute('''
CREATE TRIGGER skip_cursor BEFORE UPDATE OF next_due_on ON recurring_charges
BEGIN
  SELECT RAISE(IGNORE);
END
''');
      });
      await expectLater(store.applyCurrency(plan), throwsStateError);
      expect(await store.readCurrency(), LedgerCurrency.eur);
      await raw((db) async {
        expect(await db.query('currency_conversions'), isEmpty);
        expect(await db.query('recurring_occurrences'), isEmpty);
        final row = (await db.query('recurring_charges')).single;
        expect(row['next_due_on'], '2027-01-31');
        expect(row['amount_cents'], 100);
        await db.execute('DROP TRIGGER skip_cursor');
      });
      await store.applyCurrency(plan);
      await reopen();
      expect(await singleAmount(1), 150);
      expect(await singleAmount(2), 200);
      expect(await singleAmount(3), 300);
    },
  );

  test(
    'skipped occurrence insert rolls back catch-up instead of losing a due',
    () async {
      clock = DateTime(2027, 1, 31);
      await store.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Rent',
        amountCents: 100,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: clock,
      );
      clock = DateTime(2027, 3, 31);
      await raw((db) async {
        await db.execute('''
CREATE TRIGGER skip_due BEFORE INSERT ON recurring_occurrences
WHEN NEW.due_on = '2027-02-28'
BEGIN
  SELECT RAISE(IGNORE);
END
''');
      });
      await expectLater(month(2), throwsStateError);
      await raw((db) async {
        expect(await db.query('recurring_occurrences'), isEmpty);
        expect(
          (await db.query('recurring_charges')).single['next_due_on'],
          '2027-01-31',
        );
        await db.execute('DROP TRIGGER skip_due');
      });
      expect(await singleAmount(1), 100);
      expect(await singleAmount(2), 100);
    },
  );

  test(
    'a skipped installment update cannot silently relabel a purchase',
    () async {
      await store.addInstallmentPurchase(
        name: 'Chair',
        schedule: InstallmentSchedule(
          totalCents: 501,
          count: 2,
          firstPaymentOn: clock,
        ),
      );
      await store.setSpendingLimit(50);
      final plan = await preview();
      await raw((db) async {
        await db.execute('''
CREATE TRIGGER skip_purchase BEFORE UPDATE ON installment_purchases
BEGIN
  SELECT RAISE(IGNORE);
END
''');
      });
      await expectLater(store.applyCurrency(plan), throwsStateError);
      expect(await store.readCurrency(), LedgerCurrency.eur);
      expect(await store.readDefaultLimit(), 50);
      expect(await singleAmount(3), 250);
      expect(await singleAmount(4), 251);
    },
  );

  test('interruption after multiple batches rolls back amounts, history, cursor and currency', () async {
    clock = DateTime(2000, 1);
    feed = _Feed([_rate(DateTime.utc(2000, 1), '2')]);
    await store.addRecurringCharge(
      kind: RecurringKind.payment,
      name: 'Service',
      amountCents: 10,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: clock,
    );
    await store.addPayment(name: 'Book', amountCents: 100, date: clock);
    await store.setSpendingLimit(300);
    clock = DateTime(2027, 3, 31);
    final plan = await preview();
    await raw((db) async {
      await db.execute('''
CREATE TRIGGER interrupt_conversion BEFORE INSERT ON currency_conversions
WHEN (SELECT amount_cents FROM payments) = 200
 AND (SELECT COUNT(*) FROM recurring_occurrences WHERE amount_cents = 20) > 256
BEGIN
  SELECT RAISE(ABORT, 'interrupted');
END
''');
    });
    await expectLater(
      store.applyCurrency(plan),
      throwsA(isA<DatabaseException>()),
    );
    await reopen();
    expect(await store.readCurrency(), LedgerCurrency.eur);
    expect(await store.readDefaultLimit(), 300);
    await raw((db) async {
      expect(await db.query('currency_conversions'), isEmpty);
      expect(await db.query('recurring_occurrences'), isEmpty);
      expect(
        (await db.query('recurring_charges')).single['next_due_on'],
        '2000-01-01',
      );
      expect((await db.query('recurring_charges')).single['amount_cents'], 10);
      expect((await db.query('payments')).single['amount_cents'], 100);
    });
  });
}
