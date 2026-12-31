import 'recurrence.dart';

typedef InstallmentDue = ({int number, DateTime date, int amountCents});

final class InstallmentSchedule {
  InstallmentSchedule({
    required int totalCents,
    required int count,
    required DateTime firstPaymentOn,
    List<int>? amounts,
  }) : amounts = _validatedAmounts(amounts, count, totalCents),
       totalCents = _validatedTotalCents(totalCents, count),
       count = _validatedCount(count),
       firstPaymentOn = _validatedFirstPaymentOn(firstPaymentOn, count);

  static const minCount = 2;
  static const maxCount = 120;
  static const defaultCount = 3;

  final int totalCents;
  final int count;
  final DateTime firstPaymentOn;

  /// Converted dues have individual rates and cannot be split from the total.
  /// Null preserves the original even split with the remainder on the last due.
  final List<int>? amounts;

  DateTime get lastPaymentOn => dueAt(count - 1).date;

  InstallmentDue dueAt(int index) {
    if (index < 0 || index >= count) {
      throw RangeError.range(index, 0, count - 1, 'index');
    }
    final baseAmount = totalCents ~/ count;
    final amountCents =
        amounts?[index] ??
        (index == count - 1 ? baseAmount + totalCents % count : baseAmount);
    return (
      number: index + 1,
      date: anchoredDateInMonth(
        firstPaymentOn.year,
        firstPaymentOn.month + index,
        firstPaymentOn.day,
      ),
      amountCents: amountCents,
    );
  }

  InstallmentDue? dueIn(DateTime month) {
    final index =
        (month.year - firstPaymentOn.year) * 12 +
        month.month -
        firstPaymentOn.month;
    if (index < 0 || index >= count) {
      return null;
    }
    return dueAt(index);
  }

  static List<int>? _validatedAmounts(
    List<int>? amounts,
    int count,
    int total,
  ) {
    if (amounts == null) return null;
    final dues = List<int>.unmodifiable(amounts);
    if (dues.length != count ||
        dues.any((amount) => amount <= 0) ||
        dues.fold(BigInt.zero, (sum, amount) => sum + BigInt.from(amount)) !=
            BigInt.from(total)) {
      throw ArgumentError('Installment amounts do not match the purchase.');
    }
    return dues;
  }

  static int _validatedCount(int count) {
    if (count < minCount || count > maxCount) {
      throw ArgumentError.value(
        count,
        'count',
        'Must be between $minCount and $maxCount.',
      );
    }
    return count;
  }

  static int _validatedTotalCents(int totalCents, int count) {
    // Validate count first so an out-of-range count is reported as such.
    _validatedCount(count);
    if (totalCents < count) {
      throw ArgumentError.value(
        totalCents,
        'totalCents',
        'Must be at least one cent per installment.',
      );
    }
    return totalCents;
  }

  static DateTime _validatedFirstPaymentOn(DateTime firstPaymentOn, int count) {
    _validatedCount(count);
    final normalized = DateTime.utc(
      firstPaymentOn.year,
      firstPaymentOn.month,
      firstPaymentOn.day,
    );
    if (normalized.year < 1 || normalized.year > 9999) {
      throw ArgumentError.value(
        firstPaymentOn,
        'firstPaymentOn',
        'Year must be between 1 and 9999.',
      );
    }
    final last = anchoredDateInMonth(
      normalized.year,
      normalized.month + _validatedCount(count) - 1,
      normalized.day,
    );
    if (last.year < 1 || last.year > 9999) {
      throw ArgumentError.value(
        firstPaymentOn,
        'firstPaymentOn',
        'The final installment must be before the year 10000.',
      );
    }
    return normalized;
  }
}

final class InstallmentPurchase {
  const InstallmentPurchase({
    required this.id,
    required this.name,
    required this.schedule,
    this.sourceId,
    this.sourceName,
  });

  final int id;
  final String name;
  final InstallmentSchedule schedule;
  final int? sourceId;
  final String? sourceName;
}
