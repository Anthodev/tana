import 'installment.dart';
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

final class InstallmentOccurrence extends LedgerExpense {
  const InstallmentOccurrence({required this.purchase, required this.due});

  final InstallmentPurchase purchase;
  final InstallmentDue due;

  @override
  int get id => purchase.id;
  @override
  String get name => purchase.name;
  @override
  DateTime get date => due.date;
  @override
  int get amountCents => due.amountCents;
}

/// Orders by date, then Payment (preorders included), RecurringOccurrence,
/// InstallmentOccurrence, then id.
int compareLedgerExpenses(LedgerExpense a, LedgerExpense b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final byType = _ledgerTypeRank(a).compareTo(_ledgerTypeRank(b));
  if (byType != 0) return byType;
  return a.id.compareTo(b.id);
}

int _ledgerTypeRank(LedgerExpense expense) => switch (expense) {
  Payment() => 0,
  RecurringOccurrence() => 1,
  InstallmentOccurrence() => 2,
};

typedef SplitTotal = ({BigInt toDateCents, BigInt expectedCents});

typedef LedgerPreferences = ({bool includePreorders, bool splitTotal});

const LedgerPreferences defaultLedgerPreferences = (
  includePreorders: true,
  splitTotal: false,
);

class MonthExpenses {
  MonthExpenses({
    required List<LedgerExpense> expenses,
    required List<Payment> preorders,
    required this.defaultLimitCents,
    required this.overrideLimitCents,
    required this._expenseSplit,
    required this._preorderSplit,
  }) : expenses = List<LedgerExpense>.unmodifiable(expenses),
       preorders = List<Payment>.unmodifiable(preorders);

  final List<LedgerExpense> expenses;
  final List<Payment> preorders;
  final int? defaultLimitCents;
  final int? overrideLimitCents;
  int? get limitCents => overrideLimitCents ?? defaultLimitCents;

  final SplitTotal _expenseSplit;
  final SplitTotal _preorderSplit;

  SplitTotal splitCents({required bool includePreorders}) => includePreorders
      ? (
          toDateCents: _expenseSplit.toDateCents + _preorderSplit.toDateCents,
          expectedCents:
              _expenseSplit.expectedCents + _preorderSplit.expectedCents,
        )
      : _expenseSplit;

  BigInt totalCents({required bool includePreorders}) {
    final split = splitCents(includePreorders: includePreorders);
    return split.toDateCents + split.expectedCents;
  }
}
