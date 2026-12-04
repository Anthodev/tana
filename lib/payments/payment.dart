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
    required this.paidOn,
  });

  @override
  final int id;
  @override
  final String name;
  @override
  final int amountCents;

  /// UTC carries the local calendar components without time-zone shifts.
  /// Use them directly: converting to local time can change the date.
  final DateTime paidOn;

  @override
  DateTime get date => paidOn;
}

class RecurringOccurrence extends LedgerExpense {
  const RecurringOccurrence({required this.charge, required this.date});

  final RecurringCharge charge;
  @override
  final DateTime date;

  @override
  int get id => charge.id;
  @override
  String get name => charge.name;
  @override
  int get amountCents => charge.amountCents;
}

class MonthExpenses {
  MonthExpenses({
    required List<LedgerExpense> expenses,
    required this.totalCents,
  }) : expenses = List<LedgerExpense>.unmodifiable(expenses);

  final List<LedgerExpense> expenses;
  final BigInt totalCents;
}
