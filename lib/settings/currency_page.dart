import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import '../payments/currency.dart';
import '../payments/currency_scope.dart';
import '../payments/payment_format.dart';
import '../payments/payment_page_parts.dart';
import '../payments/payment_store.dart';

class CurrencyPage extends StatefulWidget {
  const CurrencyPage({super.key, required this.preview, required this.apply});

  final Future<CurrencyPreview> Function(LedgerCurrency) preview;
  final Future<void> Function(CurrencyPreview) apply;

  @override
  State<CurrencyPage> createState() => _CurrencyPageState();
}

enum _Failure { unavailable, range, save }

class _CurrencyPageState extends State<CurrencyPage> {
  LedgerCurrency? _target;
  CurrencyPreview? _preview;
  _Failure? _failure;
  bool _saving = false;

  bool get _active => mounted && ModalRoute.of(context)?.isCurrent == true;

  void _cancel() {
    if (_active && !_saving) Navigator.of(context).pop();
  }

  Future<void> _select(LedgerCurrency target) async {
    if (!_active || _saving || target == context.ledgerCurrency) return;
    if (_target != null && _failure == null) return;
    setState(() {
      _target = target;
      _failure = null;
    });
    try {
      final preview = await widget.preview(target);
      // Back can dismiss the route while rates or even the empty-ledger
      // check are pending. A popped route may still be mounted.
      if (!_active) return;
      if (preview.count == 0) {
        await _apply(preview);
      } else {
        setState(() => _preview = preview);
      }
    } catch (error) {
      if (_active) {
        setState(
          () => _failure = error is RangeError
              ? _Failure.range
              : _Failure.unavailable,
        );
      }
    }
  }

  Future<void> _apply(CurrencyPreview preview) async {
    if (!_active || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.apply(preview);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _preview = null;
          _failure = _Failure.save;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final colors = HaloColors.of(context);
    final target = _target;
    final preview = _preview;
    final failure = _failure;
    final note = TextStyle(color: colors.muted, height: 1.4);
    final cancel = HaloTextButton(
      label: strings.cancel,
      onPressed: _saving ? null : _cancel,
    );
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: PaymentPageLayout(
        onBack: _saving ? null : _cancel,
        contentKey: ValueKey((target, preview, failure)),
        sliverContent: preview != null,
        child: preview != null
            ? _review(preview, note, cancel)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PaymentHeading(
                    eyebrow: strings.settings,
                    title: strings.currency,
                  ),
                  const SizedBox(height: 16),
                  if (target == null) ...[
                    Text(strings.currencyHelp, style: note),
                    const SizedBox(height: 12),
                    for (final currency in LedgerCurrency.values)
                      PaymentChoice(
                        layout: PaymentChoiceLayout.line,
                        checked: currency == context.ledgerCurrency,
                        label: '${currency.code} · ${_name(currency, strings)}',
                        onPressed: () => _select(currency),
                      ),
                  ] else ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        switch (failure) {
                          null => strings.loading,
                          _Failure.range => strings.conversionRange,
                          _Failure.unavailable => strings.conversionUnavailable,
                          _Failure.save => strings.conversionFailed,
                        },
                        style: failure == null
                            ? note
                            : note.copyWith(color: colors.error),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (failure != null && failure != _Failure.range)
                      HaloPrimaryButton(
                        label: strings.retry,
                        onPressed: () => _select(target),
                        expand: true,
                      ),
                    cancel,
                  ],
                ],
              ),
      ),
    );
  }

  String _name(LedgerCurrency currency, AppLocalizations strings) =>
      switch (currency) {
        LedgerCurrency.eur => strings.currencyEur,
        LedgerCurrency.usd => strings.currencyUsd,
        LedgerCurrency.gbp => strings.currencyGbp,
        LedgerCurrency.jpy => strings.currencyJpy,
      };

  Widget _review(CurrencyPreview preview, TextStyle note, Widget cancel) {
    final strings = context.l10n;
    final colors = HaloColors.of(context);
    final locale = Localizations.localeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    PaymentHeading(
                      eyebrow: '${preview.from.code} → ${preview.to.code}',
                      title: strings.conversionPreview,
                    ),
                    Text(
                      '${strings.conversionCount} : ${preview.count}',
                      style: HaloTypography.fieldLabel(colors),
                    ),
                    Text(strings.conversionExpenses, style: note),
                    PaymentProperties(
                      rows: [
                        PaymentProperty(
                          label: preview.from.code,
                          value: formatPaymentAmount(
                            preview.before,
                            locale,
                            currency: preview.from,
                          ),
                        ),
                        PaymentProperty(
                          label: preview.to.code,
                          value: formatPaymentAmount(
                            preview.after,
                            locale,
                            currency: preview.to,
                          ),
                        ),
                      ],
                    ),
                    Text(strings.conversionSource, style: note),
                    Text(strings.conversionDates, style: note),
                    Semantics(
                      header: true,
                      child: Text(
                        strings.conversionRates,
                        style: HaloTypography.sectionTitle(colors),
                      ),
                    ),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: preview.rates.length,
                itemBuilder: (_, index) {
                  final rate = preview.rates[index];
                  // Show both published legs for a cross, not a rounded
                  // approximation of their ratio.
                  String decimal(String value) => locale.languageCode == 'fr'
                      ? value.replaceAll('.', ',')
                      : value;
                  final legs = [
                    '1 EUR',
                    if (preview.from != LedgerCurrency.eur)
                      '${decimal(rate.sourceRate)} ${preview.from.code}',
                    if (preview.to != LedgerCurrency.eur)
                      '${decimal(rate.targetRate)} ${preview.to.code}',
                  ];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),
                      Text(
                        formatPaymentLongDate(rate.date, locale),
                        style: note,
                      ),
                      Text(
                        legs.join(' = '),
                        style: HaloTypography.fieldLabel(colors),
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: colors.line),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        cancel,
        HaloPrimaryButton(
          label: strings.conversionConfirm,
          onPressed: _saving ? null : () => _apply(preview),
          expand: true,
        ),
      ],
    );
  }
}
