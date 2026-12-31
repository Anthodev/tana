import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'currency.dart';
import 'payment_format.dart';

/// One ledger currency for every route, independent of the UI locale.
class CurrencyScope extends InheritedWidget {
  const CurrencyScope({
    super.key,
    required this.currency,
    required super.child,
  });

  final LedgerCurrency currency;

  @override
  bool updateShouldNotify(CurrencyScope oldWidget) =>
      currency != oldWidget.currency;
}

extension LedgerAmounts on BuildContext {
  LedgerCurrency get ledgerCurrency =>
      dependOnInheritedWidgetOfExactType<CurrencyScope>()?.currency ??
      LedgerCurrency.eur;

  String money(BigInt amount, {bool compact = false}) => formatPaymentAmount(
    amount,
    Localizations.localeOf(this),
    currency: ledgerCurrency,
    compact: compact,
  );

  String editableAmount(int amount) => formatEditableAmount(
    amount,
    Localizations.localeOf(this),
    currency: ledgerCurrency,
  );

  int? parseAmount(String input) =>
      parsePaymentAmount(input, currency: ledgerCurrency);

  String get amountLabel => l10n.amountLabel(ledgerCurrency.symbol);
  String get amountHint => editableAmount(0);
  String get amountError =>
      ledgerCurrency.digits == 0 ? l10n.invalidWholeAmount : l10n.invalidAmount;
  TextInputType get amountKeyboard =>
      TextInputType.numberWithOptions(decimal: ledgerCurrency.digits != 0);
}
