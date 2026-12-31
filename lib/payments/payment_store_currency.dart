part of 'payment_store.dart';

const _conversions = 'currency_conversions';
const _moneyTables = [
  PaymentStore._table,
  PaymentStore._recurringTable,
  PaymentStore._recurringPricesTable,
  PaymentStore._occurrencesTable,
  PaymentStore._installmentTable,
  PaymentStore._limitsTable,
];

Future<void> _createCurrencyStorage(Database database) async {
  // A converted schedule has at most 120 individually rounded amounts. Keep
  // them with their purchase so reads and deletion remain a single operation.
  await database.execute(
    'ALTER TABLE installment_purchases ADD COLUMN due_amounts TEXT',
  );
  await database.execute('''
ALTER TABLE recurring_charges ADD COLUMN next_due_amount INTEGER
CHECK(next_due_amount IS NULL OR
      (typeof(next_due_amount) = 'integer' AND next_due_amount > 0 AND next_due_on IS NOT NULL))
''');
  // The last committed conversion is also the active currency preference.
  // Existing ledgers have always been EUR and need no rewrite.
  await database.execute('''
CREATE TABLE $_conversions(
  id INTEGER PRIMARY KEY,
  from_code TEXT NOT NULL,
  to_code TEXT NOT NULL,
  converted_on TEXT NOT NULL,
  source TEXT NOT NULL,
  rates TEXT NOT NULL
)
''');
}

typedef _CurrencyState = ({int id, LedgerCurrency currency});

Future<_CurrencyState> _readCurrencyState(DatabaseExecutor db) async {
  final rows = await db.query(
    _conversions,
    columns: ['id', 'to_code'],
    orderBy: 'id DESC',
    limit: 1,
  );
  if (rows.isEmpty) return (id: 0, currency: LedgerCurrency.eur);
  return (
    id: rows.single['id'] as int,
    currency: LedgerCurrency.values.singleWhere(
      (currency) => currency.code == rows.single['to_code'],
    ),
  );
}

typedef _LedgerRows = Map<String, List<Map<String, Object?>>>;

Future<_LedgerRows> _readLedger(DatabaseExecutor db) async => {
  for (final table in _moneyTables)
    table: await db.query(table, orderBy: 'rowid'),
};

/// The plan is private, store-bound and single-use. No provider or mutable UI
/// state is consulted during confirmation.
final class CurrencyPreview {
  CurrencyPreview._({
    required this.from,
    required this.to,
    required this.before,
    required this.after,
    required this.count,
    required this.rates,
    required this._store,
    required this._revision,
    required this._today,
    required this._source,
    required this._rows,
    required this._writes,
  });

  final LedgerCurrency from;
  final LedgerCurrency to;

  /// Dated components only, including each installment and each accrued due.
  final BigInt before;
  final BigInt after;

  /// Also counts monetary values outside those totals: prices, templates and limits.
  final int count;

  /// Only the publications actually used, in ascending date order.
  final List<FxRate> rates;

  final PaymentStore _store;
  final int _revision;
  final DateTime _today;
  final String _source;
  final _LedgerRows _rows;
  final List<void Function(Batch)> _writes;
}

Future<CurrencyPreview> _previewCurrency(
  PaymentStore store,
  LedgerCurrency target,
  FxProvider provider,
) async {
  // Release SQLite before fetching. In particular, do not advance recurring
  // cursors or post history just to show a preview that may be cancelled.
  final (state, today, rows) = await store._database.transaction((txn) async {
    return (
      await _readCurrencyState(txn),
      PaymentStore._civilDate(store._now()),
      await _readLedger(txn),
    );
  });
  if (state.currency == target) {
    throw ArgumentError.value(target, 'target', 'Already active.');
  }

  final series = rows.values.every((table) => table.isEmpty)
      ? const <FxRate>[]
      : await provider.fetch(state.currency, target);
  final used = <DateTime, FxRate>{};
  var before = BigInt.zero;
  var after = BigInt.zero;
  var count = 0;
  int convert(int amount, [DateTime? date]) {
    final rate = _rateFor(
      series,
      date != null && !date.isAfter(today) ? date : null,
    );
    final converted = rate.convert(amount, state.currency, target);
    used[rate.date] = rate;
    count++;
    if (date != null) {
      before += BigInt.from(amount);
      after += BigInt.from(converted);
    }
    return converted;
  }

  final writes = <void Function(Batch)>[];
  void update(
    String table,
    Map<String, Object?> values,
    String where,
    List<Object?> args,
  ) {
    writes.add(
      (batch) => batch.update(table, values, where: where, whereArgs: args),
    );
  }

  for (final row in rows[PaymentStore._table]!) {
    final date = PaymentStore._dateFromKey(row['paid_on'] as String);
    update(
      PaymentStore._table,
      {'amount_cents': convert(row['amount_cents'] as int, date)},
      'id = ?',
      [row['id']],
    );
  }
  for (final row in rows[PaymentStore._limitsTable]!) {
    update(
      PaymentStore._limitsTable,
      {'amount_cents': convert(row['amount_cents'] as int)},
      'scope = ?',
      [row['scope']],
    );
  }
  for (final row in rows[PaymentStore._installmentTable]!) {
    final schedule = PaymentStore._scheduleFromRow(row);
    final amounts = <int>[];
    var total = BigInt.zero;
    for (var index = 0; index < schedule.count; index++) {
      final due = schedule.dueAt(index);
      final amount = convert(due.amountCents, due.date);
      amounts.add(amount);
      total += BigInt.from(amount);
    }
    if (!total.isValidInt) throw RangeError('Installment total overflow.');
    update(
      PaymentStore._installmentTable,
      {'total_cents': total.toInt(), 'due_amounts': jsonEncode(amounts)},
      'id = ?',
      [row['id']],
    );
  }

  void occurrence(int id, DateTime date, int amount) {
    update(
      PaymentStore._occurrencesTable,
      {'amount_cents': convert(amount, date)},
      'series_id = ? AND due_on = ?',
      [id, PaymentStore._dateKey(date)],
    );
  }

  for (final row in rows[PaymentStore._occurrencesTable]!) {
    occurrence(
      row['series_id'] as int,
      PaymentStore._dateFromKey(row['due_on'] as String),
      row['amount_cents'] as int,
    );
  }
  final prices = <int, List<_DatedPrice>>{};
  for (final row in rows[PaymentStore._recurringPricesTable]!) {
    final id = row['series_id'] as int;
    final effective = row['effective_on'] as String;
    final amount = row['amount_cents'] as int;
    prices.putIfAbsent(id, () => []).add((
      effectiveOn: effective,
      amountCents: amount,
    ));
    update(
      PaymentStore._recurringPricesTable,
      {'amount_cents': convert(amount)},
      'series_id = ? AND effective_on = ?',
      [id, effective],
    );
  }
  for (final row in rows[PaymentStore._recurringTable]!) {
    final charge = PaymentStore._chargeFromRow(row);
    final scheduled = prices[charge.id] ?? [];
    scheduled.sort((a, b) => a.effectiveOn.compareTo(b.effectiveOn));
    int? override;
    for (final due in PaymentStore._pendingDues(row, charge, scheduled)) {
      if (due.date.isBefore(today)) {
        occurrence(charge.id, due.date, due.amount);
        continue;
      }
      // Today's due stays editable. A clock rollback can also move an existing
      // override into the future; keep that separate from the template.
      if (due.date == today ||
          (row['next_due_amount'] != null &&
              row['next_due_on'] == PaymentStore._dateKey(due.date))) {
        override = convert(due.amount, due.date);
      }
      break;
    }
    update(
      PaymentStore._recurringTable,
      {
        'amount_cents': convert(charge.amountCents),
        'next_due_amount': override,
      },
      'id = ?',
      [charge.id],
    );
  }

  return CurrencyPreview._(
    from: state.currency,
    to: target,
    before: before,
    after: after,
    count: count,
    rates: List.unmodifiable(
      used.values.toList()..sort((a, b) => a.date.compareTo(b.date)),
    ),
    store: store,
    revision: state.id,
    today: today,
    source: count == 0
        ? 'none'
        : provider is EcbProvider
        ? 'ECB'
        : provider.runtimeType.toString(),
    rows: rows,
    writes: List.unmodifiable(writes),
  );
}

// Rates are ascending. Find the first publication after the expense and take
// its predecessor; never fill a missing early date with a later publication.
FxRate _rateFor(List<FxRate> series, DateTime? date) {
  var low = 0;
  var high = series.length;
  if (date != null) {
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (series[mid].date.isAfter(date)) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
  }
  if (high == 0) throw StateError('Missing reference rate for $date.');
  return series[high - 1];
}

Future<void> _applyCurrency(PaymentStore store, CurrencyPreview preview) {
  return store._database.transaction((txn) async {
    final state = await _readCurrencyState(txn);
    if (!identical(store, preview._store) ||
        state.id != preview._revision ||
        state.currency != preview.from ||
        PaymentStore._civilDate(store._now()) != preview._today) {
      throw StateError('Stale currency preview.');
    }
    // Compare the entire monetary snapshot (including date, cursor, schedule
    // and identity changes), not just totals. Preferences are independent.
    for (final table in _moneyTables) {
      final old = preview._rows[table]!;
      final now = await txn.query(table, orderBy: 'rowid');
      if (now.length != old.length) throw StateError('Ledger changed.');
      for (var i = 0; i < old.length; i++) {
        if (!mapEquals(old[i], now[i])) throw StateError('Ledger changed.');
      }
    }

    await PaymentStore._postPastDues(txn, preview._today);
    var batch = txn.batch();
    Future<void> flush() async {
      final results = await batch.commit();
      if (results.any((changed) => changed != 1)) {
        throw StateError('Expected exactly one row per converted amount.');
      }
      batch = txn.batch();
    }

    for (final write in preview._writes) {
      write(batch);
      if (batch.length >= PaymentStore._postingWriteBatchSize) await flush();
    }
    if (batch.length > 0) await flush();
    await txn.insert(_conversions, {
      'from_code': preview.from.code,
      'to_code': preview.to.code,
      'converted_on': PaymentStore._dateKey(preview._today),
      'source': preview._source,
      'rates': jsonEncode([
        for (final rate in preview.rates)
          {
            'date': PaymentStore._dateKey(rate.date),
            'sourceRate': rate.sourceRate,
            'targetRate': rate.targetRate,
          },
      ]),
    });
    final applied = await _readCurrencyState(txn);
    if (applied.id <= state.id || applied.currency != preview.to) {
      throw StateError('Currency change was not recorded.');
    }
    if (PaymentStore._civilDate(store._now()) != preview._today) {
      throw StateError('Date changed during conversion.');
    }
  });
}
