import 'package:flutter_test/flutter_test.dart';
import 'package:tana/payments/recurrence.dart';

void main() {
  test('monthly dues clamp short months without moving the anchor', () {
    final charge = _charge(RecurrenceCadence.monthly, DateTime(2027, 1, 31));

    expect(charge.dueOnIn(DateTime(2026, 12, 31)), isNull);
    expect(charge.dueOnIn(DateTime(2027, 1, 2, 23)), DateTime.utc(2027, 1, 31));
    expect(charge.dueOnIn(DateTime(2027, 2, 12)), DateTime.utc(2027, 2, 28));
    expect(charge.dueOnIn(DateTime(2027, 3)), DateTime.utc(2027, 3, 31));
    expect(charge.dueOnIn(DateTime(2027, 4)), DateTime.utc(2027, 4, 30));
    expect(charge.dueOnIn(DateTime(2027, 5)), DateTime.utc(2027, 5, 31));
    expect(charge.dueOnIn(DateTime(2027, 2, 12))!.isUtc, isTrue);
  });

  test('monthly dues continue across the year boundary', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2026, 12, 31),
    );

    expect(charge.dueOnIn(DateTime.utc(2026, 12)), DateTime.utc(2026, 12, 31));
    expect(charge.dueOnIn(DateTime.utc(2027, 1)), DateTime.utc(2027, 1, 31));
  });

  test('yearly leap-day dues stay in February and regain the leap day', () {
    final charge = _charge(RecurrenceCadence.yearly, DateTime.utc(2024, 2, 29));

    expect(charge.dueOnIn(DateTime.utc(2023, 2)), isNull);
    expect(charge.dueOnIn(DateTime.utc(2025, 1)), isNull);
    expect(charge.dueOnIn(DateTime.utc(2025, 3)), isNull);
    expect(charge.dueOnIn(DateTime.utc(2024, 2)), DateTime.utc(2024, 2, 29));
    expect(charge.dueOnIn(DateTime.utc(2025, 2)), DateTime.utc(2025, 2, 28));
    expect(charge.dueOnIn(DateTime.utc(2028, 2)), DateTime.utc(2028, 2, 29));
  });

  test('an end excludes the boundary day and every later due', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2027, 1, 31),
      endsOn: DateTime.utc(2027, 3, 31),
    );

    expect(charge.dueOnIn(DateTime.utc(2027, 1)), DateTime.utc(2027, 1, 31));
    expect(charge.dueOnIn(DateTime.utc(2027, 2)), DateTime.utc(2027, 2, 28));
    expect(charge.dueOnIn(DateTime.utc(2027, 3)), isNull);
    expect(charge.dueOnIn(DateTime.utc(2027, 4)), isNull);
  });

  test('an end on a clamped due excludes that short-month due', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2027, 1, 31),
      endsOn: DateTime.utc(2027, 2, 28),
    );

    expect(charge.dueOnIn(DateTime.utc(2027, 1)), DateTime.utc(2027, 1, 31));
    expect(charge.dueOnIn(DateTime.utc(2027, 2)), isNull);
  });

  test('an end before the first charge suppresses the whole series', () {
    final charge = _charge(
      RecurrenceCadence.yearly,
      DateTime.utc(2026, 7, 4),
      endsOn: DateTime.utc(2026, 7, 4),
    );

    expect(charge.dueOnIn(DateTime.utc(2026, 7)), isNull);
    expect(charge.dueOnIn(DateTime.utc(2027, 7)), isNull);
  });

  test('a leap-day stop excludes 29 February of the stop year', () {
    final charge = _charge(
      RecurrenceCadence.yearly,
      DateTime.utc(2024, 2, 29),
      endsOn: DateTime.utc(2028, 2, 29),
    );

    expect(charge.dueOnIn(DateTime.utc(2024, 2)), DateTime.utc(2024, 2, 29));
    expect(charge.dueOnIn(DateTime.utc(2025, 2)), DateTime.utc(2025, 2, 28));
    expect(charge.dueOnIn(DateTime.utc(2027, 2)), DateTime.utc(2027, 2, 28));
    expect(charge.dueOnIn(DateTime.utc(2028, 2)), isNull);
  });

  test('next due returns the first charge when the date is earlier', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2027, 1, 31),
    );

    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2026, 12, 31)),
      DateTime.utc(2027, 1, 31),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime(2027, 1, 1, 9)),
      DateTime.utc(2027, 1, 31),
    );
  });

  test('next due keeps the selected due on its clamped day', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2027, 1, 31),
    );

    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 1, 30)),
      DateTime.utc(2027, 1, 31),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 1, 31)),
      DateTime.utc(2027, 1, 31),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 2, 28)),
      DateTime.utc(2027, 2, 28),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 3, 1)),
      DateTime.utc(2027, 3, 31),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime(2027, 2, 28, 23, 59)),
      DateTime.utc(2027, 2, 28),
    );
  });

  test('next due crosses the year boundary', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2026, 12, 31),
    );

    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 1, 1)),
      DateTime.utc(2027, 1, 31),
    );
    expect(charge.dueOnIn(DateTime.utc(2027, 1))!.isUtc, isTrue);
  });

  test('yearly next due jumps to the anniversary and recovers leap days', () {
    final charge = _charge(RecurrenceCadence.yearly, DateTime.utc(2024, 2, 29));

    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2024, 1, 1)),
      DateTime.utc(2024, 2, 29),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2025, 1, 15)),
      DateTime.utc(2025, 2, 28),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2025, 3, 1)),
      DateTime.utc(2026, 2, 28),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 3, 1)),
      DateTime.utc(2028, 2, 29),
    );
  });

  test('next due stops at the first excluded day', () {
    final charge = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2027, 1, 31),
      endsOn: DateTime.utc(2027, 3, 1),
    );

    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 1, 1)),
      DateTime.utc(2027, 1, 31),
    );
    expect(
      charge.nextDueOnOrAfter(DateTime.utc(2027, 2, 1)),
      DateTime.utc(2027, 2, 28),
    );
    expect(charge.nextDueOnOrAfter(DateTime.utc(2027, 3, 1)), isNull);
  });

  test('next due stops at the last supported year', () {
    final monthly = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2020, 1, 31),
    );
    final earlyMonthly = _charge(
      RecurrenceCadence.monthly,
      DateTime.utc(2020, 1, 30),
    );
    final yearly = _charge(RecurrenceCadence.yearly, DateTime.utc(2024, 2, 29));

    expect(
      monthly.nextDueOnOrAfter(DateTime.utc(9999, 12, 1)),
      DateTime.utc(9999, 12, 31),
    );
    expect(
      monthly.nextDueOnOrAfter(DateTime.utc(9999, 12, 31)),
      DateTime.utc(9999, 12, 31),
    );
    expect(earlyMonthly.nextDueOnOrAfter(DateTime.utc(9999, 12, 31)), isNull);
    expect(
      yearly.nextDueOnOrAfter(DateTime.utc(9999, 2, 28)),
      DateTime.utc(9999, 2, 28),
    );
    expect(yearly.nextDueOnOrAfter(DateTime.utc(9999, 3, 1)), isNull);
  });
}

RecurringCharge _charge(
  RecurrenceCadence cadence,
  DateTime firstChargeOn, {
  DateTime? endsOn,
}) => RecurringCharge(
  id: 1,
  kind: RecurringKind.subscription,
  name: 'Abonnement',
  amountCents: 1250,
  cadence: cadence,
  firstChargeOn: firstChargeOn,
  endsOn: endsOn,
);
