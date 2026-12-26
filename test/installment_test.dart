import 'package:flutter_test/flutter_test.dart';
import 'package:tana/payments/installment.dart';
import 'package:tana/payments/recurrence.dart';

void main() {
  InstallmentSchedule schedule({
    int totalCents = 10000,
    int count = 3,
    DateTime? firstPaymentOn,
  }) => InstallmentSchedule(
    totalCents: totalCents,
    count: count,
    firstPaymentOn: firstPaymentOn ?? DateTime(2027, 1, 31),
  );

  List<int> amounts(InstallmentSchedule value) => [
    for (var i = 0; i < value.count; i++) value.dueAt(i).amountCents,
  ];

  List<DateTime> dates(InstallmentSchedule value) => [
    for (var i = 0; i < value.count; i++) value.dueAt(i).date,
  ];

  test('splits 100,00 € in 3 from 31/01/2027 with the remainder last', () {
    final value = schedule();

    expect(amounts(value), [3333, 3333, 3334]);
    expect(dates(value), [
      DateTime.utc(2027, 1, 31),
      DateTime.utc(2027, 2, 28),
      DateTime.utc(2027, 3, 31),
    ]);
    expect([for (var i = 0; i < 3; i++) value.dueAt(i).number], [1, 2, 3]);
    expect(value.lastPaymentOn, DateTime.utc(2027, 3, 31));
    expect(value.firstPaymentOn, DateTime.utc(2027, 1, 31));
    expect(value.totalCents, 10000);
    expect(value.count, 3);
  });

  test('puts the whole cent remainder on the last installment only', () {
    expect(amounts(schedule(totalCents: 10001)), [3333, 3333, 3335]);
  });

  test('supports 120 installments of one cent', () {
    final value = schedule(
      totalCents: 120,
      count: InstallmentSchedule.maxCount,
    );

    expect(amounts(value), List<int>.filled(120, 1));
    expect(value.dueAt(0).date, DateTime.utc(2027, 1, 31));
    expect(value.dueAt(119).number, 120);
    expect(value.dueAt(119).date, DateTime.utc(2036, 12, 31));
    expect(value.lastPaymentOn, DateTime.utc(2036, 12, 31));
  });

  test('keeps the exact sum for the largest int total', () {
    const total = 9223372036854775807;
    final value = schedule(totalCents: total);

    expect(amounts(value), [
      3074457345618258602,
      3074457345618258602,
      3074457345618258603,
    ]);
    expect(amounts(value).fold<int>(0, (sum, amount) => sum + amount), total);
  });

  test('regains 31 January after a clamped 29 February in a leap year', () {
    final value = schedule(
      totalCents: 300,
      firstPaymentOn: DateTime(2028, 1, 31),
    );

    expect(dates(value), [
      DateTime.utc(2028, 1, 31),
      DateTime.utc(2028, 2, 29),
      DateTime.utc(2028, 3, 31),
    ]);
  });

  test('crosses December into January', () {
    final value = schedule(
      totalCents: 200,
      count: 2,
      firstPaymentOn: DateTime(2027, 12, 31),
    );

    expect(dates(value), [
      DateTime.utc(2027, 12, 31),
      DateTime.utc(2028, 1, 31),
    ]);
  });

  test('allows a schedule ending in December 9999', () {
    final value = schedule(
      totalCents: 200,
      count: 2,
      firstPaymentOn: DateTime(9999, 11, 30),
    );

    expect(value.lastPaymentOn, DateTime.utc(9999, 12, 30));
    expect(value.dueIn(DateTime(9999, 12))?.number, 2);
    expect(value.dueIn(DateTime(10000, 1)), isNull);
  });

  test('dueIn agrees with dueAt and is empty in neighbouring months', () {
    final value = schedule();

    expect(value.dueIn(DateTime(2026, 12)), isNull);
    for (var i = 0; i < value.count; i++) {
      final due = value.dueAt(i);
      expect(value.dueIn(due.date), due);
      // Day and time components of the queried month are ignored.
      expect(value.dueIn(DateTime(due.date.year, due.date.month, 1)), due);
    }
    expect(value.dueIn(DateTime(2027, 4)), isNull);
    expect(value.dueIn(DateTime(2028, 1)), isNull);
  });

  test('normalizes civil components without timezone shifting', () {
    final value = schedule(firstPaymentOn: DateTime(2027, 1, 31, 23, 59));

    expect(value.firstPaymentOn, DateTime.utc(2027, 1, 31));
    expect(value.firstPaymentOn.isUtc, isTrue);
  });

  test('rejects counts outside 2 to 120', () {
    expect(() => schedule(count: 1, totalCents: 100), throwsArgumentError);
    expect(() => schedule(count: 121, totalCents: 10000), throwsArgumentError);
    expect(() => schedule(count: 0, totalCents: 100), throwsArgumentError);
  });

  test('rejects a total below one cent per installment', () {
    expect(() => schedule(count: 3, totalCents: 2), throwsArgumentError);
    expect(() => schedule(count: 2, totalCents: 0), throwsArgumentError);
    expect(() => schedule(count: 2, totalCents: -5), throwsArgumentError);
  });

  test('rejects a final installment in year 10000 or later', () {
    expect(
      () => schedule(
        count: 2,
        totalCents: 200,
        firstPaymentOn: DateTime(9999, 12, 1),
      ),
      throwsArgumentError,
    );
    expect(
      () => schedule(
        count: 2,
        totalCents: 200,
        firstPaymentOn: DateTime(10000, 1, 1),
      ),
      throwsArgumentError,
    );
    expect(
      () => schedule(
        count: 2,
        totalCents: 200,
        firstPaymentOn: DateTime(0, 1, 1),
      ),
      throwsArgumentError,
    );
  });

  test('dueAt rejects indices outside the schedule', () {
    final value = schedule();

    expect(() => value.dueAt(-1), throwsRangeError);
    expect(() => value.dueAt(3), throwsRangeError);
    expect(() => value.dueAt(120), throwsRangeError);
  });

  test('anchoredDateInMonth clamps and normalizes month offsets', () {
    expect(anchoredDateInMonth(2027, 2, 31), DateTime.utc(2027, 2, 28));
    expect(anchoredDateInMonth(2028, 2, 31), DateTime.utc(2028, 2, 29));
    expect(anchoredDateInMonth(2027, 14, 31), DateTime.utc(2028, 2, 29));
    expect(anchoredDateInMonth(2027, 1, 15), DateTime.utc(2027, 1, 15));
  });

  test('exposes the documented bounds and default count', () {
    expect(InstallmentSchedule.minCount, 2);
    expect(InstallmentSchedule.maxCount, 120);
    expect(InstallmentSchedule.defaultCount, 3);
  });

  test('purchase carries its identity and frozen source', () {
    final purchase = InstallmentPurchase(
      id: 7,
      name: 'Casque',
      schedule: schedule(),
      sourceId: 4,
      sourceName: 'Magasin',
    );

    expect(purchase.id, 7);
    expect(purchase.name, 'Casque');
    expect(purchase.schedule.totalCents, 10000);
    expect(purchase.sourceId, 4);
    expect(purchase.sourceName, 'Magasin');

    final noSource = InstallmentPurchase(
      id: 8,
      name: 'Autre',
      schedule: _fixedSchedule,
    );
    expect(noSource.sourceId, isNull);
    expect(noSource.sourceName, isNull);
  });
}

final _fixedSchedule = InstallmentSchedule(
  totalCents: 200,
  count: 2,
  firstPaymentOn: DateTime.utc(2027, 1, 31),
);
