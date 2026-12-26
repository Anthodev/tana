import 'dart:math' as math;

/// The [anchorDay] clamped to the last day of the given month.
///
/// [month] may be outside 1–12; [DateTime.utc] normalizes it, so callers can
/// pass a month offset from an initial month.
DateTime anchoredDateInMonth(int year, int month, int anchorDay) {
  return DateTime.utc(
    year,
    month,
    math.min(anchorDay, DateTime.utc(year, month + 1, 0).day),
  );
}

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
    this.endsOn,
    this.sourceId,
    this.sourceName,
  });

  final int id;
  final RecurringKind kind;
  final String name;
  final int amountCents;
  final RecurrenceCadence cadence;
  final DateTime firstChargeOn;

  /// First excluded day: dues on or after it no longer occur.
  final DateTime? endsOn;
  final int? sourceId;
  final String? sourceName;

  DateTime? dueOnIn(DateTime month) {
    final due = _candidateInMonth(month.year, month.month);
    if (due == null) {
      return null;
    }
    final end = _civilDate(endsOn);
    if (end != null && !due.isBefore(end)) {
      return null;
    }
    return due;
  }

  /// First due on or after [date], or null once the series has ended or would
  /// move past year 9999.
  DateTime? nextDueOnOrAfter(DateTime date) {
    final target = DateTime.utc(date.year, date.month, date.day);
    var year = target.year;
    var monthNumber = target.month;
    if (year < firstChargeOn.year ||
        (year == firstChargeOn.year && monthNumber < firstChargeOn.month)) {
      year = firstChargeOn.year;
      monthNumber = firstChargeOn.month;
    }
    if (cadence == RecurrenceCadence.yearly) {
      if (monthNumber < firstChargeOn.month) {
        monthNumber = firstChargeOn.month;
      } else if (monthNumber > firstChargeOn.month) {
        monthNumber = firstChargeOn.month;
        year += 1;
      }
    }

    final end = _civilDate(endsOn);
    while (year <= 9999) {
      final due = _candidateInMonth(year, monthNumber);
      if (due == null) {
        return null;
      }
      if (end != null && !due.isBefore(end)) {
        return null;
      }
      if (!due.isBefore(target)) {
        return due;
      }
      if (cadence == RecurrenceCadence.monthly) {
        if (monthNumber == 12) {
          monthNumber = 1;
          year += 1;
        } else {
          monthNumber += 1;
        }
      } else {
        year += 1;
      }
    }
    return null;
  }

  DateTime? _candidateInMonth(int year, int monthNumber) {
    if (year < firstChargeOn.year ||
        (year == firstChargeOn.year && monthNumber < firstChargeOn.month) ||
        (cadence == RecurrenceCadence.yearly &&
            monthNumber != firstChargeOn.month)) {
      return null;
    }

    return anchoredDateInMonth(year, monthNumber, firstChargeOn.day);
  }

  static DateTime? _civilDate(DateTime? date) =>
      date == null ? null : DateTime.utc(date.year, date.month, date.day);
}
