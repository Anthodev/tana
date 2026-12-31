import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';

/// Edits just one scope; a month may inherit a value without owning it.
class SpendingLimitPage extends StatefulWidget {
  const SpendingLimitPage({
    super.key,
    required this.savedCents,
    required this.onCommit,
    this.month,
    this.fallbackCents,
  });

  final int? savedCents;
  final Future<void> Function(int?) onCommit;
  final DateTime? month;
  final int? fallbackCents;

  @override
  State<SpendingLimitPage> createState() => _SpendingLimitPageState();
}

class _SpendingLimitPageState extends State<SpendingLimitPage> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  bool _edited = false;
  bool _invalid = false;
  bool _saving = false;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final amount = widget.savedCents ?? widget.fallbackCents;
    if (amount == null || _edited || !_input.value.composing.isCollapsed) {
      return;
    }
    final text = formatEditableAmount(amount, Localizations.localeOf(context));
    if (_input.text != text) _input.text = text;
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _back() {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop();
  }

  Future<void> _save({bool remove = false}) async {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    final cents = remove ? null : parsePaymentAmount(_input.text);
    if (!remove && cents == null) {
      setState(() {
        _invalid = true;
        _failed = false;
      });
      _focus.requestFocus();
      return;
    }
    setState(() {
      _invalid = false;
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onCommit(cents);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final colors = HaloColors.of(context);
    final locale = Localizations.localeOf(context);
    final month = widget.month;
    final fallback = widget.fallbackCents;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PaymentPageLayout(
        onBack: _saving ? null : _back,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            PaymentHeading(
              eyebrow: month == null
                  ? strings.settings
                  : formatPaymentMonth(month, locale),
              title: month == null ? strings.defaultLimit : strings.monthLimit,
              focusTitle: false,
            ),
            Text(
              '${month == null ? strings.defaultLimitHelp : strings.monthLimitHelp} ${strings.limitHelp}',
              style: TextStyle(color: colors.muted, height: 1.4),
            ),
            if (fallback != null)
              Text(
                '${strings.defaultLimit} · ${formatPaymentAmount(BigInt.from(fallback), locale)}',
                style: TextStyle(
                  color: colors.ink,
                  fontFeatures: HaloTypography.tabularFigures,
                ),
              ),
            HaloTextField(
              controller: _input,
              focusNode: _focus,
              autofocus: true,
              readOnly: _saving,
              label: strings.amountLabel,
              errorText: _invalid ? strings.invalidAmount : null,
              hintText: strings.amountHint,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: (_) {
                _edited = true;
                if (_invalid) setState(() => _invalid = false);
              },
            ),
            if (_failed)
              Semantics(
                liveRegion: true,
                child: Text(
                  strings.preferenceSaveError,
                  style: TextStyle(color: colors.error),
                ),
              ),
            HaloPrimaryButton(
              label: strings.save,
              onPressed: _saving ? null : _save,
              expand: true,
            ),
            if (widget.savedCents != null)
              TextButton(
                style: paymentActionStyle(
                  context,
                  destructive: fallback == null,
                ),
                onPressed: _saving ? null : () => _save(remove: true),
                child: Text(
                  fallback == null
                      ? strings.removeLimit
                      : strings.restoreDefaultLimit,
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
