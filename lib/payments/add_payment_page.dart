import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';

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

enum _Service {
  other('Autre', Icons.add),
  netflix('Netflix', Icons.movie_outlined),
  spotify('Spotify', Icons.graphic_eq),
  youtubePremium('YouTube Premium', Icons.smart_display_outlined);

  const _Service(this.label, this.icon);

  final String label;
  final IconData icon;
}

class AddPaymentPage extends StatefulWidget {
  const AddPaymentPage({super.key, required this.store, required this.now});

  final PaymentStore store;
  final DateTime Function() now;

  @override
  State<AddPaymentPage> createState() => _AddPaymentPageState();
}

class _AddPaymentPageState extends State<AddPaymentPage> {
  final _nameInput = TextEditingController();
  final _amountInput = TextEditingController();
  final _stepFocusNodes = [
    for (final step in _Step.values) FocusNode(debugLabel: step.label),
  ];
  _Step _step = _Step.type;
  RecurringKind? _kind;
  _Service? _service;
  RecurrenceCadence? _cadence;
  bool _isPreorder = false;
  String? _name;
  int? _amountCents;
  DateTime? _oneOffDate;
  DateTime? _firstChargeOn;
  String? _fieldError;
  bool _saving = false;
  bool _saveFailed = false;

  bool get _isSubscription => _kind == RecurringKind.subscription;
  String get _typeLabel =>
      _isSubscription ? kSubscriptionTypeLabel : kPaymentTypeLabel;
  String get _oneOffDateLabel =>
      _isPreorder ? preorderReleaseDateLabel : paymentDateLabel;
  DateTime? get _selectedDate =>
      _cadence == null ? _oneOffDate : _firstChargeOn;
  String get _resolvedName => switch (_service) {
    null || _Service.other => _name!,
    final service => service.label,
  };
  bool get _canInteract =>
      !_saving && ModalRoute.of(context)?.isCurrent == true;

  List<_Step> get _path => [
    _Step.type,
    if (_isSubscription) _Step.service,
    if (!_isSubscription || _service == _Service.other) _Step.nameEntry,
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
      _service = null;
      _clearDraft();
    }
    _advance();
  }

  void _selectService(_Service service) {
    if (_step != _Step.service || !_canInteract) return;
    if (service != _service) {
      _service = service;
      _clearDraft();
    }
    _advance();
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
        );
      } else {
        await widget.store.addRecurringCharge(
          kind: _kind!,
          name: _resolvedName,
          amountCents: _amountCents!,
          cadence: cadence,
          firstChargeOn: _firstChargeOn!,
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
            PaymentHeading(
              eyebrow: eyebrow,
              title: title,
              focusTitle: !_step.isInput,
              focusNode: _step.isInput ? null : _currentFocus,
            ),
            const SizedBox(height: 17),
            _buildStep(context),
          ],
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    final selectedDate = _selectedDate;
    return switch (_step) {
      _Step.type => _choiceRow([
        _PaymentChoice(
          label: kSubscriptionTypeLabel,
          icon: Icons.repeat,
          onPressed: () => _selectKind(RecurringKind.subscription),
        ),
        _PaymentChoice(
          label: kPaymentTypeLabel,
          icon: Icons.shopping_bag_outlined,
          onPressed: () => _selectKind(RecurringKind.payment),
        ),
      ]),
      _Step.service => Column(
        children: [
          _choiceRow([
            _serviceChoice(_Service.other),
            _serviceChoice(_Service.netflix),
          ]),
          const SizedBox(height: 10),
          _choiceRow([
            _serviceChoice(_Service.spotify),
            _serviceChoice(_Service.youtubePremium),
          ]),
        ],
      ),
      _Step.nameEntry => _inputStep(
        controller: _nameInput,
        label: _Step.nameEntry.label,
        onNext: _submitName,
        extra: _kind == RecurringKind.payment
            ? _PaymentChoice(
                label: kPreorderTypeLabel,
                checked: _isPreorder,
                onPressed: _togglePreorder,
              )
            : null,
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
            _PaymentChoice(
              label: kOneOffRecurrenceLabel,
              onPressed: () => _selectCadence(null),
            ),
          if (!_isPreorder) ...[
            if (!_isSubscription) const SizedBox(height: 10),
            _PaymentChoice(
              label: 'Tous les mois',
              onPressed: () => _selectCadence(RecurrenceCadence.monthly),
            ),
            const SizedBox(height: 10),
            _PaymentChoice(
              label: 'Tous les ans',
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
          const SizedBox(height: 17),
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

  Widget _choiceRow(List<_PaymentChoice> choices) => Row(
    children: [
      Expanded(child: choices[0]),
      const SizedBox(width: 10),
      Expanded(child: choices[1]),
    ],
  );

  _PaymentChoice _serviceChoice(_Service service) => _PaymentChoice(
    label: service.label,
    icon: service.icon,
    onPressed: () => _selectService(service),
  );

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
        const SizedBox(height: 17),
        if (extra != null) ...[extra, const SizedBox(height: 17)],
        HaloPrimaryButton(label: 'Suivant', onPressed: onNext, expand: true),
      ],
    );
  }

  Widget _buildRecap(BuildContext context) {
    final cadence = _cadence;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentProperties(
          rows: [
            PaymentProperty(
              label: 'Type',
              value: _isPreorder ? kPreorderTypeLabel : _typeLabel,
            ),
            PaymentProperty(label: 'Nom', value: _resolvedName),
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
        const SizedBox(height: 17),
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

class _PaymentChoice extends StatelessWidget {
  const _PaymentChoice({
    required this.label,
    this.icon,
    this.checked,
    required this.onPressed,
  });

  final String label;
  final IconData? icon;
  final bool? checked;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final icon = this.icon;
    final checked = this.checked;
    final key = SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: checked == true ? colors.wash : null,
          gradient: checked == true
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: colors.keyFace,
                ),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [colors.panelShadow],
        ),
        child: OutlinedButton(
          onPressed: onPressed,
          style: paymentControlStyle(
            context,
            padding: const EdgeInsets.all(14),
            minHeight: icon == null ? 52 : 92,
            restingSide: BorderSide(
              color: checked == true ? colors.accent : colors.inputRim,
            ),
          ),
          child: checked == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      ExcludeSemantics(
                        child: Icon(icon, size: 26, color: colors.dateInk),
                      ),
                      const SizedBox(height: 7),
                    ],
                    Text(label, textAlign: TextAlign.center),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: Text(label)),
                    const SizedBox(width: 8),
                    ExcludeSemantics(
                      child: Icon(
                        checked
                            ? Icons.check_box_outlined
                            : Icons.check_box_outline_blank,
                        color: checked ? colors.accent : colors.dateInk,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
    if (checked == null) return key;
    return MergeSemantics(
      child: Semantics(checked: checked, child: key),
    );
  }
}
