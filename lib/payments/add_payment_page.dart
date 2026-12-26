import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../settings/sources_page.dart' show showCreateSourceDialog;
import 'dashboard_icons.dart';
import 'expense_icon.dart';
import 'expense_source.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';
import 'source_choices.dart';

enum _Step {
  type('Type'),
  service('Service'),
  nameEntry('Nom'),
  amount('Montant'),
  recurrence(paymentRecurrenceLabel),
  date('Date'),
  recap('Récapitulatif');

  const _Step(this.label);

  final String label;

  bool get isInput => this == _Step.nameEntry || this == _Step.amount;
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
  final _sourceFocus = FocusNode(debugLabel: 'payment-source');
  final _stepFocusNodes = [
    for (final step in _Step.values) FocusNode(debugLabel: step.label),
  ];
  _Step _step = _Step.type;
  RecurringKind? _kind;
  ExpenseSource? _source;
  RecurrenceCadence? _cadence;
  bool _isPreorder = false;
  String? _name;
  int? _amountCents;
  DateTime? _oneOffDate;
  DateTime? _firstChargeOn;
  String? _fieldError;
  bool _saving = false;
  bool _saveFailed = false;
  bool _sourceOverlayOpen = false;

  bool get _isSubscription => _kind == RecurringKind.subscription;
  String get _typeLabel =>
      _isSubscription ? kSubscriptionTypeLabel : kPaymentTypeLabel;
  String get _oneOffDateLabel =>
      _isPreorder ? preorderReleaseDateLabel : paymentDateLabel;
  DateTime? get _selectedDate =>
      _cadence == null ? _oneOffDate : _firstChargeOn;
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
    if (_isPreorder || _cadence != null) _Step.date,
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
    _sourceFocus.dispose();
    for (final node in _stepFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _goTo(_Step step) {
    setState(() {
      _step = step;
      _fieldError = null;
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
    _cadence = null;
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
              const PaymentHeading(
                eyebrow: kPaymentTypeLabel,
                title: 'Choisir une source',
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
        _fieldError = null;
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
    if (_fieldError != null) setState(() => _fieldError = null);
  }

  void _togglePreorder() {
    if (_step != _Step.nameEntry ||
        _kind != RecurringKind.payment ||
        !_canInteract) {
      return;
    }
    setState(() {
      _isPreorder = !_isPreorder;
      _cadence = null;
      _oneOffDate = null;
      _firstChargeOn = null;
    });
  }

  void _submitName() {
    if (_step != _Step.nameEntry || !_canInteract) return;
    final name = _nameInput.text.trim();
    if (name.isEmpty) {
      setState(() => _fieldError = kInvalidPaymentNameMessage);
      return;
    }
    _name = name;
    _advance();
  }

  void _submitAmount() {
    if (_step != _Step.amount || !_canInteract) return;
    final amountCents = parsePaymentAmount(_amountInput.text);
    if (amountCents == null) {
      setState(() => _fieldError = kInvalidPaymentAmountMessage);
      return;
    }
    _amountCents = amountCents;
    _advance();
  }

  void _selectCadence(RecurrenceCadence? cadence) {
    if (_step != _Step.recurrence ||
        !_canInteract ||
        (_isPreorder && cadence != null)) {
      return;
    }
    _cadence = cadence;
    if (cadence != null) {
      _firstChargeOn ??= DateUtils.dateOnly(widget.now());
    } else if (!_isPreorder) {
      _oneOffDate ??= DateUtils.dateOnly(widget.now());
    }
    _advance();
  }

  void _confirmDate() {
    if (_step == _Step.date && _selectedDate != null && _canInteract) {
      _advance();
    }
  }

  Future<void> _pickDate(_Step step) async {
    if (step != _step || !_canInteract) return;
    final recurring = _cadence != null;
    final now = widget.now();
    final date = await pickEntryDate(
      context,
      selectedOn: _selectedDate ?? now,
      now: now,
    );
    if (date == null || !mounted || step != _step || !_canInteract) return;
    setState(() {
      if (recurring) {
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
      if (cadence == null) {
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
    final (eyebrow, title) = switch (_step) {
      _Step.type => ('Nouvelle fiche', 'Type de dépense'),
      _Step.service => (_typeLabel, _step.label),
      _Step.nameEntry => (
        _typeLabel,
        _isSubscription ? 'Nom du service' : 'Nom de la dépense',
      ),
      _Step.date => (
        _resolvedName,
        _isPreorder ? preorderReleaseDateLabel : firstChargeDateLabel,
      ),
      _ => (_resolvedName, _step.label),
    };
    final stepNumber = (_path.indexOf(_step) + 1).toString().padLeft(2, '0');
    final glyph = _isSubscription
        ? ExpenseGlyphKind.subscription
        : _isPreorder
        ? ExpenseGlyphKind.preorder
        : ExpenseGlyphKind.payment;
    final choiceStep = _step == _Step.type || _step == _Step.recurrence;
    return PopScope<bool>(
      // Back must see the new step even before the next build registers it.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: PaymentPageLayout(
        onBack: _saving ? null : _back,
        stepLabel: 'Étape $stepNumber · ${_step.label}',
        contentKey: ValueKey(_step),
        child: Column(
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
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    final selectedDate = _selectedDate;
    return switch (_step) {
      _Step.type => Column(
        children: [
          PaymentChoice(
            label: kSubscriptionTypeLabel,
            image: const ExpenseGlyph(
              kind: ExpenseGlyphKind.subscription,
              size: 24,
            ),
            onPressed: () => _selectKind(RecurringKind.subscription),
          ),
          const SizedBox(height: 13),
          PaymentChoice(
            label: kPaymentTypeLabel,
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
        label: _Step.nameEntry.label,
        onNext: _submitName,
        extra: _kind == RecurringKind.payment
            ? Column(
                children: [
                  PaymentChoice(
                    label: _source == null
                        ? 'Choisir une source'
                        : 'Source : ${_source!.name}',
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
                      label: 'Retirer la source',
                      onPressed: _removeSource,
                    ),
                  const SizedBox(height: 10),
                  PaymentChoice(
                    label: kPreorderTypeLabel,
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
                  child: const Text('Créer une source'),
                ),
              ),
      ),
      _Step.amount => _inputStep(
        controller: _amountInput,
        label: kPaymentAmountLabel,
        hintText: kPaymentAmountPlaceholder,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onNext: _submitAmount,
      ),
      _Step.recurrence => Column(
        children: [
          if (!_isSubscription)
            PaymentChoice(
              label: kOneOffRecurrenceLabel,
              image: const ExpenseGlyph(
                kind: ExpenseGlyphKind.payment,
                size: 24,
              ),
              onPressed: () => _selectCadence(null),
            ),
          if (!_isPreorder) ...[
            if (!_isSubscription) const SizedBox(height: 13),
            PaymentChoice(
              label: 'Tous les mois',
              image: const ExpenseGlyph(
                kind: ExpenseGlyphKind.subscription,
                size: 24,
              ),
              onPressed: () => _selectCadence(RecurrenceCadence.monthly),
            ),
            const SizedBox(height: 13),
            PaymentChoice(
              label: 'Tous les ans',
              image: const ExpenseGlyph(
                kind: ExpenseGlyphKind.subscription,
                size: 24,
              ),
              onPressed: () => _selectCadence(RecurrenceCadence.yearly),
            ),
          ],
        ],
      ),
      _Step.date => Column(
        children: [
          PaymentProperty(
            label: _Step.date.label,
            value: selectedDate == null
                ? 'Choisir une date'
                : formatPaymentLongDate(selectedDate),
            onPressed: () => _pickDate(_Step.date),
          ),
          const SizedBox(height: 14),
          HaloPrimaryButton(
            label: 'Suivant',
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
          errorText: _fieldError,
          keyboardType: keyboardType,
          textInputAction: TextInputAction.done,
          focusNode: _currentFocus,
          onChanged: _clearFieldError,
          // Validate before the default Done behavior can dismiss the keyboard.
          onEditingComplete: onNext,
        ),
        const SizedBox(height: 14),
        if (extra != null) ...[extra, const SizedBox(height: 14)],
        HaloPrimaryButton(label: 'Suivant', onPressed: onNext, expand: true),
      ],
    );
  }

  Widget _buildRecap(BuildContext context) {
    final cadence = _cadence;
    final name = _resolvedName;
    final sourceName = _source?.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentProperties(
          rows: [
            PaymentProperty(
              label: 'Type',
              value: _isPreorder ? kPreorderTypeLabel : _typeLabel,
            ),
            PaymentProperty(label: 'Nom', value: name),
            if (sourceName != null && sourceName != name)
              PaymentProperty(label: 'Source', value: sourceName),
            PaymentProperty(
              label: 'Montant',
              value: formatPaymentAmount(BigInt.from(_amountCents!)),
            ),
            PaymentProperty(
              label: paymentRecurrenceLabel,
              value: cadence == null
                  ? kOneOffRecurrenceSummaryLabel
                  : formatRecurringCadence(cadence),
            ),
            PaymentProperty(
              label: cadence == null ? _oneOffDateLabel : firstChargeDateLabel,
              value: formatPaymentLongDate(_selectedDate!),
              onPressed: cadence == null ? () => _pickDate(_Step.recap) : null,
              enabled: !_saving,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_saveFailed) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _isSubscription
                  ? 'Impossible d’enregistrer l’abonnement.'
                  : 'Impossible d’enregistrer le paiement.',
              style: TextStyle(color: HaloColors.of(context).error),
            ),
          ),
          const SizedBox(height: 10),
        ],
        HaloPrimaryButton(
          label: 'Enregistrer',
          onPressed: _saving ? null : _save,
          expand: true,
        ),
      ],
    );
  }
}
