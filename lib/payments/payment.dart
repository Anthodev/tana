import 'recurrence.dart';

sealed class LedgerExpense {
  const LedgerExpense();

  int get id;
  String get name;
  int get amountCents;
  DateTime get date;
}

class Payment extends LedgerExpense {
  const Payment({
    required this.id,
    required this.name,
    required this.amountCents,
    required this.date,
    this.isPreorder = false,
    this.sourceId,
    this.sourceName,
  });

  @override
  final int id;
  @override
  final String name;
  @override
  final int amountCents;

  /// UTC carries the local calendar components without time-zone shifts.
  /// Use them directly: converting to local time can change the date.
  @override
  final DateTime date;

  final bool isPreorder;
  final int? sourceId;
  final String? sourceName;
}

class RecurringOccurrence extends LedgerExpense {
  const RecurringOccurrence({
    required this.charge,
    required this.date,
    required this.amountCents,
    required this.sourceName,
  });

  /// Series metadata; the live catalog link is optional.
  final RecurringCharge charge;
  @override
  final DateTime date;
  @override
  final int amountCents;

  /// Saved label for this dated row, not the series' current name.
  final String? sourceName;

  @override
  int get id => charge.id;
  @override
  String get name => charge.name;
}

class MonthExpenses {
  MonthExpenses({
    required List<LedgerExpense> expenses,
    required List<Payment> preorders,
    required this._expenseTotalCents,
    required this._preorderTotalCents,
  }) : expenses = List<LedgerExpense>.unmodifiable(expenses),
       preorders = List<Payment>.unmodifiable(preorders);

  final List<LedgerExpense> expenses;
  final List<Payment> preorders;
  final BigInt _expenseTotalCents;
  final BigInt _preorderTotalCents;

  BigInt totalCents({required bool includePreorders}) => includePreorders
      ? _expenseTotalCents + _preorderTotalCents
      : _expenseTotalCents;
}
