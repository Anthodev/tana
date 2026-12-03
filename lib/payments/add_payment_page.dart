import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';

enum _Step {
  type('Type'),
  nameEntry('Nom'),
  amount('Montant'),
  recurrence(paymentRecurrenceLabel),
  recap('Récapitulatif');

  const _Step(this.label);

  final String label;

  bool get isInput => this == _Step.nameEntry || this == _Step.amount;

  String get progress => 'Étape 0${index + 1} · $label';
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
  String? _name;
  int? _amountCents;
  DateTime? _date;
  String? _fieldError;
  bool _saving = false;
  bool _saveFailed = false;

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

  void _back() {
    if (_saving) return;
    if (_step == _Step.type) {
      Navigator.of(context).pop();
    } else {
      _goTo(_Step.values[_step.index - 1]);
    }
  }

  void _clearFieldError(String _) {
    if (_fieldError != null) setState(() => _fieldError = null);
  }

  void _submitName() {
    final name = _nameInput.text.trim();
    if (name.isEmpty) {
      setState(() => _fieldError = kInvalidPaymentNameMessage);
      return;
    }
    _name = name;
    _goTo(_Step.amount);
  }

  void _submitAmount() {
    final amountCents = parsePaymentAmount(_amountInput.text);
    if (amountCents == null) {
      setState(() => _fieldError = kInvalidPaymentAmountMessage);
      return;
    }
    _amountCents = amountCents;
    _goTo(_Step.recurrence);
  }

  void _showRecap() {
    _date ??= DateUtils.dateOnly(widget.now());
    _goTo(_Step.recap);
  }

  Future<void> _pickDate() async {
    if (_saving) return;
    final date = await showDatePicker(
      context: context,
      initialDate: _date!,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      currentDate: widget.now(),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });

    final Payment payment;
    try {
      payment = await widget.store.addPayment(
        name: _name!,
        amountCents: _amountCents!,
        paidOn: _date!,
      );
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
    // The add route returns the committed payment to Home. Navigator.pop is
    // unconditional here: PopScope only vetoes route-initiated pops, so the
    // recap step cannot block the committed save from leaving the wizard.
    Navigator.of(context).pop<Payment>(payment);
  }

  @override
  Widget build(BuildContext context) {
    final (eyebrow, title) = switch (_step) {
      _Step.type => ('Nouvelle fiche', 'Type de dépense'),
      _Step.nameEntry => (kPaymentTypeLabel, 'Nom de la dépense'),
      _ => (_name!, _step.label),
    };
    return PopScope<Payment>(
      canPop: !_saving && _step == _Step.type,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step != _Step.type) _back();
      },
      child: PaymentPageLayout(
        onBack: _saving ? null : _back,
        stepLabel: _step.progress,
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
    return switch (_step) {
      _Step.type => _PaymentChoice(
        label: kPaymentTypeLabel,
        icon: Icons.shopping_bag_outlined,
        onPressed: () => _goTo(_Step.nameEntry),
      ),
      _Step.nameEntry => _inputStep(
        controller: _nameInput,
        label: _Step.nameEntry.label,
        onNext: _submitName,
      ),
      _Step.amount => _inputStep(
        controller: _amountInput,
        label: kPaymentAmountLabel,
        hintText: kPaymentAmountPlaceholder,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onNext: _submitAmount,
      ),
      _Step.recurrence => _PaymentChoice(
        label: kOneOffRecurrenceLabel,
        icon: Icons.looks_one_outlined,
        onPressed: _showRecap,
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
        HaloPrimaryButton(label: 'Suivant', onPressed: onNext, expand: true),
      ],
    );
  }

  Widget _buildRecap(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentProperties(
          rows: [
            const PaymentProperty(label: 'Type', value: kPaymentTypeLabel),
            PaymentProperty(label: 'Nom', value: _name!),
            PaymentProperty(
              label: 'Montant',
              value: formatPaymentAmount(BigInt.from(_amountCents!)),
            ),
            const PaymentProperty(
              label: paymentRecurrenceLabel,
              value: kOneOffRecurrenceSummaryLabel,
            ),
            PaymentProperty(
              label: paymentDateLabel,
              value: formatPaymentLongDate(_date!),
              onPressed: _pickDate,
              enabled: !_saving,
            ),
          ],
        ),
        const SizedBox(height: 17),
        if (_saveFailed) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              'Impossible d’enregistrer le paiement.',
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
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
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
            minHeight: 92,
            restingSide: BorderSide(color: colors.inputRim),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 26, color: colors.dateInk)),
              const SizedBox(height: 7),
              Text(label, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
