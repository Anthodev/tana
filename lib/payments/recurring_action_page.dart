import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';

final _lastEntryDate = DateTime.utc(9999, 12, 31);

enum RecurringAction { changeAmount, end, correctAmount }

class RecurringActionPage extends StatefulWidget {
  const RecurringActionPage({
    super.key,
    required this.occurrence,
    required this.action,
    required this.store,
    required this.now,
  });

  final RecurringOccurrence occurrence;
  final RecurringAction action;
  final PaymentStore store;
  final DateTime Function() now;

  @override
  State<RecurringActionPage> createState() => _RecurringActionPageState();
}

class _RecurringActionPageState extends State<RecurringActionPage> {
  final _statusKey = GlobalKey();
  TextEditingController? _amountInput;
  DateTime? _effectiveOn;
  bool _amountEdited = false;
  bool _invalidAmount = false;
  bool _dateError = false;
  bool _saving = false;
  bool _saveFailed = false;

  bool get _isCorrection => widget.action == RecurringAction.correctAmount;

  DateTime get _lastEffectiveDate {
    final endsOn = widget.occurrence.charge.endsOn;
    if (widget.action == RecurringAction.changeAmount && endsOn != null) {
      return DateTime.utc(endsOn.year, endsOn.month, endsOn.day - 1);
    }
    return _lastEntryDate;
  }

  @override
  void initState() {
    super.initState();
    if (widget.action != RecurringAction.end) {
      _amountInput = TextEditingController();
    }
    if (!_isCorrection) {
      _effectiveOn = widget.occurrence.charge.nextDueOnOrAfter(widget.now());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isCorrection || _amountEdited) return;
    final input = _amountInput!;
    final value = input.value;
    if (!value.composing.isCollapsed) return;
    final text = formatEditableAmount(
      widget.occurrence.amountCents,
      Localizations.localeOf(context),
    );
    if (text != value.text) input.value = value.copyWith(text: text);
  }

  @override
  void dispose() {
    _amountInput?.dispose();
    super.dispose();
  }

  bool get _canInteract =>
      !_saving && ModalRoute.of(context)?.isCurrent == true;

  void _back() {
    if (!_canInteract) return;
    Navigator.of(context).pop<({int? correctedAmountCents})>();
  }

  Future<void> _pickDate() async {
    if (!_canInteract) return;
    final now = widget.now();
    final today = _civilDate(now);
    final last = _lastEffectiveDate;
    if (last.isBefore(today)) return;
    final selected = _effectiveOn ?? today;
    final date = await pickEntryDate(
      context,
      selectedOn: selected.isBefore(today)
          ? today
          : selected.isAfter(last)
          ? last
          : selected,
      now: now,
      firstOn: today,
      lastOn: last,
    );
    if (mounted && date != null) {
      setState(() {
        _effectiveOn = _civilDate(date);
        _dateError = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_canInteract) return;
    final occurrence = widget.occurrence;
    final today = _civilDate(widget.now());
    final effectiveOn = _effectiveOn;
    final amountInput = _amountInput;
    final amountCents = amountInput == null
        ? null
        : parsePaymentAmount(amountInput.text);
    final invalidAmount = amountInput != null && amountCents == null;
    final invalidEffectiveDate =
        !_isCorrection &&
        (effectiveOn == null ||
            effectiveOn.isBefore(today) ||
            effectiveOn.isAfter(_lastEffectiveDate) ||
            (widget.action == RecurringAction.changeAmount &&
                occurrence.charge.nextDueOnOrAfter(effectiveOn) == null));
    final invalidCorrection = _isCorrection && !occurrence.date.isBefore(today);
    setState(() {
      _invalidAmount = invalidAmount;
      _dateError = invalidEffectiveDate;
      _saveFailed = invalidCorrection;
      _saving = !invalidAmount && !invalidEffectiveDate && !invalidCorrection;
    });
    if (!_saving) {
      if (invalidEffectiveDate || invalidCorrection) _revealStatus();
      return;
    }

    FocusScope.of(context).unfocus();
    try {
      switch (widget.action) {
        case RecurringAction.changeAmount:
          await widget.store.changeRecurringAmount(
            seriesId: occurrence.id,
            amountCents: amountCents!,
            effectiveOn: effectiveOn!,
          );
        case RecurringAction.end:
          await widget.store.endRecurringCharge(
            seriesId: occurrence.id,
            effectiveOn: effectiveOn!,
          );
        case RecurringAction.correctAmount:
          await widget.store.correctRecurringOccurrenceAmount(
            seriesId: occurrence.id,
            dueOn: occurrence.date,
            amountCents: amountCents!,
          );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _dateError = !_isCorrection && error is ArgumentError;
          _saveFailed = !_dateError;
        });
        _revealStatus();
      }
      return;
    }
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop<({int? correctedAmountCents})>((
        correctedAmountCents: _isCorrection ? amountCents : null,
      ));
    }
  }

  void _revealStatus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final statusContext = _statusKey.currentContext;
      if (statusContext != null &&
          ModalRoute.of(statusContext)?.isCurrent == true) {
        Scrollable.ensureVisible(
          statusContext,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  static DateTime _civilDate(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  @override
  Widget build(BuildContext context) => PopScope<({int? correctedAmountCents})>(
    // Block a Back event that arrives before the first frame of a save.
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: _buildForm(context),
  );

  Widget _buildForm(BuildContext context) {
    final strings = context.l10n;
    final locale = Localizations.localeOf(context);
    final colors = HaloColors.of(context);
    final occurrence = widget.occurrence;
    final amountInput = _amountInput;
    final effectiveOn = _effectiveOn;
    final (title, help, submitLabel) = switch (widget.action) {
      RecurringAction.changeAmount => (
        strings.changeAmount,
        strings.changeAmountHelp,
        strings.saveAmount,
      ),
      RecurringAction.end => (
        strings.stopRecurrence,
        strings.stopRecurrenceHelp,
        strings.confirmStop,
      ),
      RecurringAction.correctAmount => (
        strings.correctAmount,
        strings.correctAmountHelp,
        strings.saveCorrection,
      ),
    };
    return PaymentPageLayout(
      onBack: _saving ? null : _back,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PaymentHeading(
            eyebrow: occurrence.charge.kind == RecurringKind.subscription
                ? strings.subscription
                : strings.payment,
            title: title,
          ),
          const SizedBox(height: 17),
          if (_isCorrection) ...[
            PaymentProperties(
              rows: [
                PaymentProperty(
                  label: strings.dueDate,
                  value: formatPaymentLongDate(occurrence.date, locale),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (amountInput != null) ...[
            ExcludeFocus(
              excluding: _saving,
              child: IgnorePointer(
                ignoring: _saving,
                child: HaloTextField(
                  label: strings.amountLabel,
                  controller: amountInput,
                  hintText: strings.amountHint,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  errorText: _invalidAmount ? strings.invalidAmount : null,
                  onChanged: (_) {
                    _amountEdited = true;
                    if (_invalidAmount) setState(() => _invalidAmount = false);
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (!_isCorrection)
            PaymentProperties(
              rows: [
                PaymentProperty(
                  label: strings.effectiveDate,
                  value: effectiveOn == null
                      ? strings.dateNotChosen
                      : formatPaymentLongDate(effectiveOn, locale),
                  enabled: !_saving,
                  onPressed: _pickDate,
                ),
              ],
            ),
          Text(help, style: HaloTypography.summaryNote(colors)),
          const SizedBox(height: 17),
          if (_dateError || _saveFailed) ...[
            Semantics(
              key: _statusKey,
              container: true,
              liveRegion: true,
              child: Text(
                _dateError
                    ? strings.invalidEffectiveDate
                    : strings.changeSaveError,
                style: TextStyle(color: colors.error),
              ),
            ),
            const SizedBox(height: 10),
          ],
          HaloPrimaryButton(
            label: submitLabel,
            onPressed: _saving ? null : _save,
            expand: true,
          ),
        ],
      ),
    );
  }
}
