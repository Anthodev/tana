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
    final charge = _charge(RecurrenceCadence.monthly, DateTime.utc(2026, 12, 31));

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
}

RecurringCharge _charge(RecurrenceCadence cadence, DateTime firstChargeOn) =>
    RecurringCharge(
      id: 1,
      kind: RecurringKind.subscription,
      name: 'Abonnement',
      amountCents: 1250,
      cadence: cadence,
      firstChargeOn: firstChargeOn,
    );
