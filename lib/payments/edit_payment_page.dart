import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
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
  final _amountInput = TextEditingController();
  late DateTime _date;
  bool _amountEdited = false;
  bool _invalidName = false;
  bool _invalidAmount = false;

  bool _saving = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    final payment = widget.payment;
    _nameInput = TextEditingController(text: payment.name);
    _date = payment.date;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final value = _amountInput.value;
    if (_amountEdited || !value.composing.isCollapsed) return;
    final text = formatEditableAmount(
      widget.payment.amountCents,
      Localizations.localeOf(context),
    );
    if (text != value.text) _amountInput.value = value.copyWith(text: text);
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
      _invalidName = name.isEmpty;
      _saving = name.isNotEmpty && amountCents != null;
      _invalidAmount = amountCents == null;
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

  Widget _buildForm(BuildContext context) {
    final strings = context.l10n;
    final typeLabel = widget.payment.isPreorder
        ? strings.preorder
        : strings.payment;
    return PaymentPageLayout(
      onBack: _saving ? null : _back,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PaymentHeading(eyebrow: typeLabel, title: strings.editEntry),
          const SizedBox(height: 17),
          ExcludeFocus(
            excluding: _saving,
            child: IgnorePointer(
              ignoring: _saving,
              child: Column(
                children: [
                  HaloTextField(
                    label: strings.name,
                    controller: _nameInput,
                    textInputAction: TextInputAction.next,
                    errorText: _invalidName ? strings.invalidName : null,
                    onChanged: (_) {
                      if (_invalidName) setState(() => _invalidName = false);
                    },
                  ),
                  const SizedBox(height: 14),
                  HaloTextField(
                    label: strings.amountLabel,
                    controller: _amountInput,
                    hintText: strings.amountHint,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    errorText: _invalidAmount ? strings.invalidAmount : null,
                    onChanged: (_) {
                      _amountEdited = true;
                      if (_invalidAmount) {
                        setState(() => _invalidAmount = false);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          PaymentProperties(
            rows: [
              PaymentProperty(label: strings.entryType, value: typeLabel),
              PaymentProperty(label: strings.recurrence, value: strings.oneOff),
              PaymentProperty(
                label: widget.payment.isPreorder
                    ? strings.releaseDate
                    : strings.paymentDate,
                value: formatPaymentLongDate(
                  _date,
                  Localizations.localeOf(context),
                ),
                onPressed: _pickDate,
                enabled: !_saving,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_saveFailed) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                strings.paymentSaveError,
                style: TextStyle(color: HaloColors.of(context).error),
              ),
            ),
            const SizedBox(height: 10),
          ],
          HaloPrimaryButton(
            label: strings.saveChanges,
            onPressed: _saving ? null : _save,
            expand: true,
          ),
        ],
      ),
    );
  }
}
