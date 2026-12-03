class Payment {
  const Payment({
    required this.id,
    required this.name,
    required this.amountCents,
    required this.paidOn,
  });

  final int id;
  final String name;
  final int amountCents;

  /// UTC carries the local calendar components without time-zone shifts.
  /// Use them directly: converting to local time can change the date.
  final DateTime paidOn;
}

class MonthPayments {
  MonthPayments({
    required List<Payment> payments,
    required this.totalCents,
  }) : payments = List<Payment>.unmodifiable(payments);

  final List<Payment> payments;
  final BigInt totalCents;
}
