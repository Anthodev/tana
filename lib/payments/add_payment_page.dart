import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import '../settings/sources_page.dart' show showCreateSourceDialog;
import 'dashboard_icons.dart';
import 'expense_icon.dart';
import 'expense_source.dart';
import 'installment.dart';
import 'installment_schedule_view.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';
import 'source_choices.dart';

enum _PaymentPattern { once, monthly, yearly, installments }

enum _Step {
  type,
  service,
  nameEntry,
  amount,
  recurrence,
  installmentCount,
  date,
  recap;

  String label(AppLocalizations strings) => switch (this) {
    type => strings.entryType,
    service => strings.service,
    nameEntry => strings.name,
    amount => strings.amount,
    recurrence => strings.recurrence,
    installmentCount => strings.installments,
    date => strings.date,
    recap => strings.summary,
  };

  bool get isInput =>
      this == _Step.nameEntry ||
      this == _Step.amount ||
      this == _Step.installmentCount;
}

class AddPaymentPage extends StatefulWidget {
  const AddPaymentPage({
    super.key,
    required this.store,
    required this.now,
    this.dashboardIconsClient,
  });

  final PaymentStore store;
  final DateTime Function() now;
  final DashboardIconsClient? dashboardIconsClient;

  @override
  State<AddPaymentPage> createState() => _AddPaymentPageState();
}

class _AddPaymentPageState extends State<AddPaymentPage> {
  final _nameInput = TextEditingController();
  final _amountInput = TextEditingController();
  final _countInput = TextEditingController(
    text: InstallmentSchedule.defaultCount.toString(),
  );
  final _sourceFocus = FocusNode(debugLabel: 'payment-source');
  final _dateFocus = FocusNode(debugLabel: 'payment-date');
  final _stepFocusNodes = [
    for (final step in _Step.values) FocusNode(debugLabel: step.name),
  ];
  _Step _step = _Step.type;
  RecurringKind? _kind;
  ExpenseSource? _source;
  _PaymentPattern _pattern = _PaymentPattern.once;
  int _installmentCount = InstallmentSchedule.defaultCount;
  DateTime? _firstInstallmentOn;
  InstallmentSchedule? _schedule;
  bool _isPreorder = false;
  String? _name;
  int? _amountCents;
  DateTime? _oneOffDate;
  DateTime? _firstChargeOn;
  bool _invalidInput = false;
  bool _saving = false;
  bool _saveFailed = false;
  bool _sourceOverlayOpen = false;

  bool get _isSubscription => _kind == RecurringKind.subscription;
  String _typeLabel(AppLocalizations strings) =>
      _isSubscription ? strings.subscription : strings.payment;
  bool get _isInstallment => _pattern == _PaymentPattern.installments;
  RecurrenceCadence? get _cadence => switch (_pattern) {
    _PaymentPattern.monthly => RecurrenceCadence.monthly,
    _PaymentPattern.yearly => RecurrenceCadence.yearly,
    _PaymentPattern.once || _PaymentPattern.installments => null,
  };
  DateTime? get _selectedDate => switch (_pattern) {
    _PaymentPattern.once => _oneOffDate,
    _PaymentPattern.installments => _firstInstallmentOn,
    _PaymentPattern.monthly || _PaymentPattern.yearly => _firstChargeOn,
  };
  DateTime get _latestFirstInstallment =>
      DateTime(9999, 13 - (_installmentCount - 1), 0);
  String _dateLabel(AppLocalizations strings) => switch (_pattern) {
    _PaymentPattern.once =>
      _isPreorder ? strings.releaseDate : strings.paymentDate,
    _PaymentPattern.installments => strings.firstInstallmentDate,
    _PaymentPattern.monthly || _PaymentPattern.yearly => strings.firstChargeDate,
  };
  String get _resolvedName =>
      (_isSubscription ? _source?.name : null) ?? _name!;
  bool get _canInteract =>
      !_saving &&
      !_sourceOverlayOpen &&
      ModalRoute.of(context)?.isCurrent == true;

  List<_Step> get _path => [
    _Step.type,
    if (_isSubscription) _Step.service,
    if (!_isSubscription || _source == null) _Step.nameEntry,
    _Step.amount,
    _Step.recurrence,
    if (_isInstallment) _Step.installmentCount,
    if (_isPreorder || _pattern != _PaymentPattern.once) _Step.date,
    _Step.recap,
  ];

  FocusNode get _currentFocus => _stepFocusNodes[_step.index];

  @override
  void initState() {
    super.initState();
    _currentFocus.requestFocus();
  }

  @override
  void dispose() {
    _nameInput.dispose();
    _amountInput.dispose();
    _countInput.dispose();
    _sourceFocus.dispose();
    _dateFocus.dispose();
    for (final node in _stepFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _goTo(_Step step) {
    setState(() {
      _step = step;
      if (step != _Step.recap) _schedule = null;
      _invalidInput = false;
      _saveFailed = false;
    });
    // The node takes focus when the keyed content attaches to the route.
    _currentFocus.requestFocus();
  }

  void _advance() {
    final path = _path;
    _goTo(path[path.indexOf(_step) + 1]);
  }

  void _back() {
    if (!_canInteract) return;
    if (_step == _Step.type) {
      Navigator.of(context).pop<bool>();
    } else {
      final path = _path;
      _goTo(path[path.indexOf(_step) - 1]);
    }
  }

  void _clearDraft() {
    _nameInput.clear();
    _amountInput.clear();
    _name = null;
    _amountCents = null;
    _isPreorder = false;
    _resetPattern();
  }

  void _resetPattern() {
    _pattern = _PaymentPattern.once;
    _installmentCount = InstallmentSchedule.defaultCount;
    _countInput.text = _installmentCount.toString();
    _firstInstallmentOn = null;
    _schedule = null;
    _oneOffDate = null;
    _firstChargeOn = null;
  }

  void _selectKind(RecurringKind kind) {
    if (_step != _Step.type || !_canInteract) return;
    if (kind != _kind) {
      _kind = kind;
      _source = null;
      _clearDraft();
    }
    _advance();
  }

  void _selectService(ExpenseSource? source) {
    if (_step != _Step.service || !_canInteract) return;
    _applyService(source);
  }

  void _applyService(ExpenseSource? source) {
    if (source?.id != _source?.id) {
      _source = source;
      _clearDraft();
    }
    _goTo(source == null ? _Step.nameEntry : _Step.amount);
  }

  bool get _canChangePaymentSource =>
      _step == _Step.nameEntry && !_isSubscription && _canInteract;

  Future<void> _pickSource() async {
    if (!_canChangePaymentSource) return;
    _sourceFocus.requestFocus();
    final picker = MaterialPageRoute<({ExpenseSource? source})>(
      builder: (context) {
        void close([({ExpenseSource? source})? result]) {
          if (ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).pop(result);
          }
        }

        return PaymentPageLayout(
          onBack: close,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PaymentHeading(
                eyebrow: context.l10n.payment,
                title: context.l10n.chooseSource,
              ),
              const SizedBox(height: 17),
              SourceChoices(
                store: widget.store,
                onSelected: (source) => close((source: source)),
                onManual: () => close((source: null)),
              ),
            ],
          ),
        );
      },
    );
    _sourceOverlayOpen = true;
    final result = await Navigator.of(context).push(picker);
    await picker.completed;
    _sourceOverlayOpen = false;
    if (!mounted || !_canChangePaymentSource) return;
    _sourceFocus.requestFocus();
    if (result == null) return;
    final source = result.source;
    if (source == null) {
      _removeSource();
      return;
    }
    final title = _nameInput.text;
    setState(() {
      if (title.trim().isEmpty || title == _source?.name) {
        _nameInput.text = source.name;
        _invalidInput = false;
      }
      _source = source;
    });
  }

  void _removeSource() {
    if (!_canChangePaymentSource || _source == null) return;
    setState(() => _source = null);
    _sourceFocus.requestFocus();
  }

  bool get _canCreateSubscriptionSource =>
      _step == _Step.nameEntry && _isSubscription && _canInteract;

  Future<void> _createSubscriptionSource() async {
    if (!_canCreateSubscriptionSource) return;
    _sourceOverlayOpen = true;
    final source = await showCreateSourceDialog(
      context,
      store: widget.store,
      initialName: _nameInput.text.trim(),
      dashboardIconsClient: widget.dashboardIconsClient,
    );
    _sourceOverlayOpen = false;
    if (!mounted || !_canCreateSubscriptionSource) return;
    if (source == null) {
      _currentFocus.requestFocus();
      return;
    }
    _applyService(source);
  }

  void _clearFieldError(String _) {
    if (_invalidInput) setState(() => _invalidInput = false);
  }

  void _togglePreorder() {
    if (_step != _Step.nameEntry ||
        _kind != RecurringKind.payment ||
        !_canInteract) {
      return;
    }
    setState(() {
      _isPreorder = !_isPreorder;
      _resetPattern();
    });
  }

  void _submitName() {
    if (_step != _Step.nameEntry || !_canInteract) return;
    final name = _nameInput.text.trim();
    if (name.isEmpty) {
      setState(() => _invalidInput = true);
      return;
    }
    _name = name;
    _advance();
  }

  void _submitAmount() {
    if (_step != _Step.amount || !_canInteract) return;
    final amountCents = parsePaymentAmount(_amountInput.text);
    if (amountCents == null) {
      setState(() => _invalidInput = true);
      return;
    }
    _amountCents = amountCents;
    _advance();
  }

  void _selectPattern(_PaymentPattern pattern) {
    if (_step != _Step.recurrence ||
        !_canInteract ||
        (_isPreorder && pattern != _PaymentPattern.once)) {
      return;
    }
    _pattern = pattern;
    if (_isInstallment) {
      _firstInstallmentOn ??= DateUtils.dateOnly(widget.now());
    } else if (_cadence != null) {
      _firstChargeOn ??= DateUtils.dateOnly(widget.now());
    } else if (!_isPreorder) {
      _oneOffDate ??= DateUtils.dateOnly(widget.now());
    }
    _advance();
  }

  void _submitCount() {
    if (_step != _Step.installmentCount || !_canInteract) return;
    final text = _countInput.text.trim();
    final count = RegExp(r'^[0-9]+$').hasMatch(text) ? int.tryParse(text) : null;
    if (count == null ||
        count < InstallmentSchedule.minCount ||
        count > InstallmentSchedule.maxCount ||
        count > _amountCents!) {
      setState(() => _invalidInput = true);
      _currentFocus.requestFocus();
      return;
    }
    _installmentCount = count;
    _advance();
  }

  void _confirmDate() {
    final date = _selectedDate;
    if (_step != _Step.date || date == null || !_canInteract) return;
    if (_isInstallment) {
      if (date.isAfter(_latestFirstInstallment)) {
        setState(() => _invalidInput = true);
        _dateFocus.requestFocus();
        return;
      }
      _schedule = InstallmentSchedule(
        totalCents: _amountCents!,
        count: _installmentCount,
        firstPaymentOn: date,
      );
    }
    _advance();
  }

  Future<void> _pickDate(_Step step) async {
    if (step != _step || !_canInteract) return;
    final now = widget.now();
    final selected = _selectedDate ?? now;
    final lastOn = _isInstallment ? _latestFirstInstallment : null;
    final date = await pickEntryDate(
      context,
      selectedOn: lastOn != null && selected.isAfter(lastOn) ? lastOn : selected,
      lastOn: lastOn,
      now: now,
    );
    if (date == null || !mounted || step != _step || !_canInteract) return;
    setState(() {
      _invalidInput = false;
      if (_isInstallment) {
        _firstInstallmentOn = date;
      } else if (_cadence != null) {
        _firstChargeOn = date;
      } else {
        _oneOffDate = date;
      }
    });
  }

  Future<void> _save() async {
    if (_step != _Step.recap || !_canInteract) return;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });

    final cadence = _cadence;
    try {
      if (_isInstallment) {
        await widget.store.addInstallmentPurchase(
          name: _resolvedName,
          schedule: _schedule!,
          source: _source,
        );
      } else if (cadence == null) {
        await widget.store.addPayment(
          name: _resolvedName,
          amountCents: _amountCents!,
          date: _oneOffDate!,
          isPreorder: _isPreorder,
          source: _source,
        );
      } else {
        await widget.store.addRecurringCharge(
          kind: _kind!,
          name: _resolvedName,
          amountCents: _amountCents!,
          cadence: cadence,
          firstChargeOn: _firstChargeOn!,
          source: _source,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop<bool>(true);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final stepLabel = _step.label(strings);
    final (eyebrow, title) = switch (_step) {
      _Step.type => (strings.newEntry, strings.expenseType),
      _Step.service => (_typeLabel(strings), stepLabel),
      _Step.nameEntry => (
        _typeLabel(strings),
        _isSubscription ? strings.serviceName : strings.expenseName,
      ),
      _Step.date => (_resolvedName, _dateLabel(strings)),
      _ => (_resolvedName, stepLabel),
    };
    final stepNumber = (_path.indexOf(_step) + 1).toString().padLeft(2, '0');
    final glyph = _isSubscription
        ? ExpenseGlyphKind.subscription
        : _isPreorder
        ? ExpenseGlyphKind.preorder
        : ExpenseGlyphKind.payment;
    final choiceStep = _step == _Step.type || _step == _Step.recurrence;
    final schedule = _schedule;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (choiceStep)
          SizedBox(
            height: (MediaQuery.sizeOf(context).height * .38 - 162).clamp(
              12.0,
              168.0,
            ),
          ),
        PaymentHeading(
          composer: _step == _Step.type
              ? null
              : _step == _Step.nameEntry ||
                    _step == _Step.service ||
                    _source?.logoId == null
              ? ExpenseGlyph(kind: glyph, size: 24)
              : SourceTile(
                  store: widget.store,
                  logoId: _source!.logoId,
                  kind: glyph,
                ),
          eyebrow: eyebrow,
          title: title,
          focusTitle: !_step.isInput,
          focusNode: _step.isInput ? null : _currentFocus,
        ),
        const SizedBox(height: 20),
        _buildStep(context),
      ],
    );
    return PopScope<bool>(
      // Back must see the new step even before the next build registers it.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PaymentPageLayout(
        onBack: _saving ? null : _back,
        stepLabel: strings.stepLabel(stepNumber, stepLabel),
        contentKey: ValueKey(_step),
        sliverContent: schedule != null,
        child: schedule == null
            ? content
            : InstallmentScheduleView(
                schedule: schedule,
                header: content,
                footer: _saveFooter(context),
              ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    final strings = context.l10n;
    final selectedDate = _selectedDate;
    return switch (_step) {
      _Step.type => Column(
        children: [
          PaymentChoice(
            label: strings.subscription,
            image: const ExpenseGlyph(
              kind: ExpenseGlyphKind.subscription,
              size: 24,
            ),
            onPressed: () => _selectKind(RecurringKind.subscription),
          ),
          const SizedBox(height: 13),
          PaymentChoice(
            label: strings.payment,
            image: const ExpenseGlyph(kind: ExpenseGlyphKind.payment, size: 24),
            onPressed: () => _selectKind(RecurringKind.payment),
          ),
        ],
      ),
      _Step.service => SourceChoices(
        store: widget.store,
        onSelected: _selectService,
        onManual: () => _selectService(null),
      ),
      _Step.nameEntry => _inputStep(
        controller: _nameInput,
        label: strings.name,
        errorText: _invalidInput ? strings.invalidName : null,
        onNext: _submitName,
        extra: _kind == RecurringKind.payment
            ? Column(
                children: [
                  PaymentChoice(
                    label: _source == null
                        ? strings.chooseSource
                        : strings.selectedSource(_source!.name),
                    layout: PaymentChoiceLayout.line,
                    image: _source == null
                        ? null
                        : SourceTile.forSource(
                            store: widget.store,
                            source: _source!,
                          ),
                    focusNode: _sourceFocus,
                    onPressed: _pickSource,
                  ),
                  if (_source != null)
                    HaloTextButton(
                      label: strings.removeSource,
                      onPressed: _removeSource,
                    ),
                  const SizedBox(height: 10),
                  PaymentChoice(
                    label: strings.preorder,
                    layout: PaymentChoiceLayout.line,
                    checked: _isPreorder,
                    onPressed: _togglePreorder,
                  ),
                ],
              )
            : SizedBox(
                width: double.infinity,
                child: TextButton(
                  style: paymentActionStyle(context),
                  onPressed: _createSubscriptionSource,
                  child: Text(strings.createSource),
                ),
              ),
      ),
      _Step.amount => _inputStep(
        controller: _amountInput,
        label: strings.amountLabel,
        errorText: _invalidInput ? strings.invalidAmount : null,
        hintText: strings.amountHint,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onNext: _submitAmount,
      ),
      _Step.recurrence => Column(
        children: [
          if (!_isSubscription)
            PaymentChoice(
              label: strings.once,
              image: const ExpenseGlyph(
                kind: ExpenseGlyphKind.payment,
                size: 24,
              ),
              onPressed: () => _selectPattern(_PaymentPattern.once),
            ),
          if (!_isPreorder) ...[
            if (!_isSubscription) const SizedBox(height: 13),
            PaymentChoice(
              label: strings.everyMonth,
              image: const ExpenseGlyph(
                kind: ExpenseGlyphKind.subscription,
                size: 24,
              ),
              onPressed: () => _selectPattern(_PaymentPattern.monthly),
            ),
            const SizedBox(height: 13),
            PaymentChoice(
              label: strings.everyYear,
              image: const ExpenseGlyph(
                kind: ExpenseGlyphKind.subscription,
                size: 24,
              ),
              onPressed: () => _selectPattern(_PaymentPattern.yearly),
            ),
            if (!_isSubscription) ...[
              const SizedBox(height: 13),
              PaymentChoice(
                label: strings.installments,
                image: const ExpenseGlyph(
                  kind: ExpenseGlyphKind.payment,
                  size: 24,
                ),
                onPressed: () => _selectPattern(_PaymentPattern.installments),
              ),
            ],
          ],
        ],
      ),
      _Step.installmentCount => _inputStep(
        controller: _countInput,
        label: strings.installmentCount,
        errorText: _invalidInput ? strings.invalidInstallmentCount : null,
        keyboardType: TextInputType.number,
        onNext: _submitCount,
        extra: PaymentProperty(
          label: strings.purchaseTotal,
          value: formatPaymentAmount(
            BigInt.from(_amountCents!),
            Localizations.localeOf(context),
          ),
        ),
      ),
      _Step.date => Column(
        children: [
          PaymentProperty(
            label: strings.date,
            value: selectedDate == null
                ? strings.chooseDate
                : formatPaymentLongDate(
                    selectedDate,
                    Localizations.localeOf(context),
                  ),
            onPressed: () => _pickDate(_Step.date),
            focusNode: _dateFocus,
            invalid: _invalidInput,
          ),
          if (_invalidInput) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                strings.invalidInstallmentDate,
                style: TextStyle(color: HaloColors.of(context).error),
              ),
            ),
          ],
          const SizedBox(height: 14),
          HaloPrimaryButton(
            label: strings.next,
            onPressed: selectedDate == null ? null : _confirmDate,
            expand: true,
          ),
        ],
      ),
      _Step.recap => _buildRecap(context),
    };
  }

  Widget _inputStep({
    required TextEditingController controller,
    required String label,
    required String? errorText,
    required VoidCallback onNext,
    String? hintText,
    TextInputType? keyboardType,
    Widget? extra,
  }) {
    return Column(
      children: [
        HaloTextField(
          label: label,
          controller: controller,
          hintText: hintText,
          errorText: errorText,
          keyboardType: keyboardType,
          textInputAction: TextInputAction.done,
          focusNode: _currentFocus,
          onChanged: _clearFieldError,
          // Validate before the default Done behavior can dismiss the keyboard.
          onEditingComplete: onNext,
        ),
        const SizedBox(height: 14),
        if (extra != null) ...[extra, const SizedBox(height: 14)],
        HaloPrimaryButton(
          label: context.l10n.next,
          onPressed: onNext,
          expand: true,
        ),
      ],
    );
  }

  Widget _buildRecap(BuildContext context) {
    final strings = context.l10n;
    final locale = Localizations.localeOf(context);
    final cadence = _cadence;
    final name = _resolvedName;
    final sourceName = _source?.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentProperties(
          rows: [
            PaymentProperty(
              label: strings.entryType,
              value: _isPreorder ? strings.preorder : _typeLabel(strings),
            ),
            PaymentProperty(label: strings.name, value: name),
            if (sourceName != null && sourceName != name)
              PaymentProperty(label: strings.source, value: sourceName),
            PaymentProperty(
              label: _isInstallment ? strings.purchaseTotal : strings.amount,
              value: formatPaymentAmount(BigInt.from(_amountCents!), locale),
            ),
            PaymentProperty(
              label: strings.recurrence,
              value: _isInstallment
                  ? strings.installments
                  : cadence == null
                  ? strings.oneOff
                  : formatRecurringCadence(cadence, strings),
            ),
            if (_isInstallment)
              PaymentProperty(
                label: strings.installmentCount,
                value: _installmentCount.toString(),
              ),
            PaymentProperty(
              label: _dateLabel(strings),
              value: formatPaymentLongDate(_selectedDate!, locale),
              onPressed: _pattern == _PaymentPattern.once
                  ? () => _pickDate(_Step.recap)
                  : null,
              enabled: !_saving,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!_isInstallment) _saveFooter(context),
      ],
    );
  }

  Widget _saveFooter(BuildContext context) {
    final strings = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_saveFailed) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _isSubscription
                  ? strings.subscriptionSaveError
                  : strings.paymentSaveError,
              style: TextStyle(color: HaloColors.of(context).error),
            ),
          ),
          const SizedBox(height: 10),
        ],
        HaloPrimaryButton(
          label: strings.save,
          onPressed: _saving ? null : _save,
          expand: true,
        ),
      ],
    );
  }
}
