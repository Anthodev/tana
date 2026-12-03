import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'edit_payment_page.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';

class PaymentDetailPage extends StatefulWidget {
  const PaymentDetailPage({
    super.key,
    required this.payment,
    required this.store,
    required this.now,
    required this.onChanged,
  });

  final Payment payment;
  final PaymentStore store;
  final DateTime Function() now;
  final Future<void> Function() onChanged;

  @override
  State<PaymentDetailPage> createState() => _PaymentDetailPageState();
}

class _PaymentDetailPageState extends State<PaymentDetailPage> {
  final _titleFocus = FocusNode(debugLabel: 'payment-detail-title');
  final _deleteErrorKey = GlobalKey();
  late Payment _payment;
  bool _editOpen = false;
  bool _saved = false;
  bool _deleting = false;
  bool _deleteFailed = false;

  @override
  void initState() {
    super.initState();
    _payment = widget.payment;
    _titleFocus.requestFocus();
  }

  @override
  void dispose() {
    _titleFocus.dispose();
    super.dispose();
  }

  Future<void> _edit() async {
    if (_editOpen || _deleting) return;
    _editOpen = true;
    final Payment? updated;
    try {
      updated = await Navigator.of(context).push(
        MaterialPageRoute<Payment>(
          builder: (_) => EditPaymentPage(
            payment: _payment,
            store: widget.store,
            now: widget.now,
          ),
        ),
      );
    } finally {
      _editOpen = false;
    }
    if (!mounted) return;
    _titleFocus.requestFocus();
    if (updated case final Payment payment) {
      setState(() {
        _payment = payment;
        _saved = true;
      });
      await widget.onChanged();
    }
  }

  void _back() {
    if (_editOpen || _deleting || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    Navigator.of(context).pop<void>();
  }

  Future<void> _delete() async {
    if (_editOpen || _deleting) return;
    setState(() => _deleting = true);

    void respond(BuildContext dialogContext, bool confirmed) {
      if (ModalRoute.of(dialogContext)?.isCurrent == true) {
        Navigator.of(dialogContext).pop(confirmed);
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      requestFocus: true,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Supprimer ce paiement ?'),
        content: const Text('Ce paiement sera définitivement supprimé.'),
        actions: [
          TextButton(
            autofocus: true,
            style: _deleteControlStyle(context),
            onPressed: () => respond(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            style: _deleteControlStyle(context, destructive: true),
            onPressed: () => respond(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    _titleFocus.requestFocus();
    if (confirmed != true) {
      setState(() => _deleting = false);
      return;
    }
    if (_deleteFailed) setState(() => _deleteFailed = false);

    try {
      await widget.store.deletePayment(_payment.id);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _deleteFailed = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final errorContext = _deleteErrorKey.currentContext;
        if (errorContext != null &&
            ModalRoute.of(errorContext)?.isCurrent == true) {
          Scrollable.ensureVisible(
            errorContext,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          );
        }
      });
      return;
    }
    if (!mounted) return;
    await widget.onChanged();
    if (mounted) Navigator.of(context).pop<void>();
  }

  ButtonStyle _deleteControlStyle(
    BuildContext context, {
    bool destructive = false,
  }) {
    final style = paymentControlStyle(
      context,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      minHeight: 44,
    );
    if (!destructive) return style;
    final colors = HaloColors.of(context);
    return style.copyWith(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) ? colors.soft : colors.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      PopScope<void>(canPop: !_deleting, child: _buildDetail(context));

  Widget _buildDetail(BuildContext context) {
    final payment = _payment;
    return PaymentPageLayout(
      onBack: _deleting ? null : _back,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PaymentHeading(
            eyebrow: kPaymentTypeLabel,
            title: payment.name,
            focusNode: _titleFocus,
          ),
          if (_saved)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                key: ObjectKey(payment),
                container: true,
                liveRegion: true,
                child: Text(
                  'Fiche enregistrée.',
                  style: TextStyle(color: HaloColors.of(context).soft),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 26),
            child: Text(
              formatPaymentAmount(BigInt.from(payment.amountCents)),
              style: HaloTypography.detailTotal(context, HaloColors.of(context)),
            ),
          ),
          PaymentProperties(
            rows: [
              const PaymentProperty(
                label: paymentRecurrenceLabel,
                value: kOneOffRecurrenceSummaryLabel,
              ),
              PaymentProperty(
                label: paymentDateLabel,
                value: formatPaymentLongDate(payment.paidOn),
              ),
            ],
          ),
          const SizedBox(height: 17),
          HaloPrimaryButton(
            label: 'Modifier',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _deleting ? null : _edit,
            expand: true,
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              style: _deleteControlStyle(context, destructive: true),
              onPressed: _deleting ? null : _delete,
              child: const Text('Supprimer'),
            ),
          ),
          if (_deleteFailed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Semantics(
                key: _deleteErrorKey,
                container: true,
                liveRegion: true,
                child: Text(
                  'Impossible de supprimer le paiement.',
                  style: TextStyle(color: HaloColors.of(context).error),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
