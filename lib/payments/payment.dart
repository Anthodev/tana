/// A one-off payment committed to the local ledger.
///
/// [paidOn] is a timezone-neutral civil-date carrier: its `year`, `month` and
/// `day` are the original local calendar components, held in a UTC
/// [DateTime] so host zone rules can never shift them. Never call
/// [DateTime.toLocal] or [DateTime.toUtc] on it; format or compare its
/// components directly. The date is persisted as `yyyy-MM-dd`, never as a
/// timestamp.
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

  /// Local civil date carried in UTC; only year/month/day are meaningful.
  final DateTime paidOn;
}

/// The payments of one civil month together with their exact total.
class MonthPayments {
  MonthPayments({
    required List<Payment> payments,
    required this.totalCents,
  }) : payments = List<Payment>.unmodifiable(payments);

  final List<Payment> payments;
  final BigInt totalCents;
}
