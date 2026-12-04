import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';

class EditPaymentPage extends StatefulWidget {
  const EditPaymentPage({
    super.key,
    required this.payment,
    required this.store,
    required this.now,
  });

  final Payment payment;
  final PaymentStore store;
  final DateTime Function() now;

  @override
  State<EditPaymentPage> createState() => _EditPaymentPageState();
}

class _EditPaymentPageState extends State<EditPaymentPage> {
  late final TextEditingController _nameInput;
  late final TextEditingController _amountInput;
  late DateTime _date;
  String? _nameError;
  String? _amountError;

  bool _saving = false;
  bool _saveFailed = false;

  String get _typeLabel =>
      widget.payment.isPreorder ? kPreorderTypeLabel : kPaymentTypeLabel;

  @override
  void initState() {
    super.initState();
    final payment = widget.payment;
    final cents = payment.amountCents;
    final centimes = (cents % 100).toString().padLeft(2, '0');
    _nameInput = TextEditingController(text: payment.name);
    _amountInput = TextEditingController(text: '${cents ~/ 100},$centimes');
    _date = payment.date;
  }

  @override
  void dispose() {
    _nameInput.dispose();
    _amountInput.dispose();
    super.dispose();
  }

  void _back() {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop<Payment>();
  }

  Future<void> _pickDate() async {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    final date = await pickEntryDate(
      context,
      selectedOn: _date,
      now: widget.now(),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    final name = _nameInput.text.trim();
    final amountCents = parsePaymentAmount(_amountInput.text);
    setState(() {
      _saveFailed = false;
      _nameError = name.isEmpty ? kInvalidPaymentNameMessage : null;
      _saving = name.isNotEmpty && amountCents != null;
      _amountError = amountCents == null ? kInvalidPaymentAmountMessage : null;
    });
    if (name.isEmpty || amountCents == null) return;
    FocusScope.of(context).unfocus();
    final Payment updated;
    try {
      updated = await widget.store.updatePayment(
        payment: widget.payment,
        name: name,
        amountCents: amountCents,
        date: _date,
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
    if (mounted) Navigator.of(context).pop<Payment>(updated);
  }

  @override
  Widget build(BuildContext context) => PopScope<Payment>(
    // Check _saving in the callback even if Back arrives before the next build.
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: _buildForm(context),
  );

  Widget _buildForm(BuildContext context) => PaymentPageLayout(
    onBack: _saving ? null : _back,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentHeading(eyebrow: _typeLabel, title: 'Modifier la fiche'),
        const SizedBox(height: 17),
        ExcludeFocus(
          excluding: _saving,
          child: IgnorePointer(
            ignoring: _saving,
            child: Column(
              children: [
                HaloTextField(
                  label: 'Nom',
                  controller: _nameInput,
                  textInputAction: TextInputAction.next,
                  errorText: _nameError,
                  onChanged: (_) {
                    if (_nameError != null) setState(() => _nameError = null);
                  },
                ),
                const SizedBox(height: 14),
                HaloTextField(
                  label: kPaymentAmountLabel,
                  controller: _amountInput,
                  hintText: kPaymentAmountPlaceholder,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  errorText: _amountError,
                  onChanged: (_) {
                    if (_amountError != null) {
                      setState(() => _amountError = null);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        PaymentProperties(
          rows: [
            PaymentProperty(label: 'Type', value: _typeLabel),
            const PaymentProperty(
              label: paymentRecurrenceLabel,
              value: kOneOffRecurrenceSummaryLabel,
            ),
            PaymentProperty(
              label: widget.payment.isPreorder
                  ? preorderReleaseDateLabel
                  : paymentDateLabel,
              value: formatPaymentLongDate(_date),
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
          label: 'Enregistrer les modifications',
          onPressed: _saving ? null : _save,
          expand: true,
        ),
      ],
    ),
  );
}
