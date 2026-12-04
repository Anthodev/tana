import 'dart:math' as math;

enum RecurringKind { payment, subscription }

enum RecurrenceCadence { monthly, yearly }

class RecurringCharge {
  const RecurringCharge({
    required this.id,
    required this.kind,
    required this.name,
    required this.amountCents,
    required this.cadence,
    required this.firstChargeOn,
    this.sourceId,
    this.sourceName,
  });

  final int id;
  final RecurringKind kind;
  final String name;
  final int amountCents;
  final RecurrenceCadence cadence;
  final DateTime firstChargeOn;
  final int? sourceId;
  final String? sourceName;

  DateTime? dueOnIn(DateTime month) {
    final year = month.year;
    final monthNumber = month.month;
    if (year < firstChargeOn.year ||
        (year == firstChargeOn.year && monthNumber < firstChargeOn.month) ||
        (cadence == RecurrenceCadence.yearly &&
            monthNumber != firstChargeOn.month)) {
      return null;
    }

    return DateTime.utc(
      year,
      monthNumber,
      math.min(firstChargeOn.day, DateTime.utc(year, monthNumber + 1, 0).day),
    );
  }
}
