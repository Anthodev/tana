import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'edit_payment_page.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';
import 'recurring_action_page.dart';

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
    final sourceName = payment.sourceName;
    final colors = HaloColors.of(context);
    return PaymentPageLayout(
      onBack: _deleting ? null : _back,
      child: _DetailContent(
        eyebrow: payment.isPreorder ? kPreorderTypeLabel : kPaymentTypeLabel,
        title: payment.name,
        amountCents: payment.amountCents,
        titleFocus: _titleFocus,
        status: _saved
            ? Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  key: ObjectKey(payment),
                  container: true,
                  liveRegion: true,
                  child: Text(
                    'Fiche enregistrée.',
                    style: TextStyle(color: colors.soft),
                  ),
                ),
              )
            : null,
        rows: [
          if (sourceName != null && sourceName != payment.name)
            PaymentProperty(label: 'Source', value: sourceName),
          const PaymentProperty(
            label: paymentRecurrenceLabel,
            value: kOneOffRecurrenceSummaryLabel,
          ),
          PaymentProperty(
            label: payment.isPreorder
                ? preorderReleaseDateLabel
                : paymentDateLabel,
            value: formatPaymentLongDate(payment.date),
          ),
        ],
        actions: [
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
                  style: TextStyle(color: colors.error),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class RecurringChargeDetailPage extends StatefulWidget {
  const RecurringChargeDetailPage({
    super.key,
    required this.occurrence,
    required this.store,
    required this.now,
    required this.onChanged,
  });

  final RecurringOccurrence occurrence;
  final PaymentStore store;
  final DateTime Function() now;
  final Future<void> Function() onChanged;

  @override
  State<RecurringChargeDetailPage> createState() =>
      _RecurringChargeDetailPageState();
}

class _RecurringChargeDetailPageState extends State<RecurringChargeDetailPage>
    with WidgetsBindingObserver {
  final _titleFocus = FocusNode(debugLabel: 'recurring-detail-title');
  late RecurringOccurrence _occurrence;
  late DateTime _today;
  Timer? _dayBoundary;
  bool _actionOpen = false;

  @override
  void initState() {
    super.initState();
    _occurrence = widget.occurrence;
    _titleFocus.requestFocus();
    final now = widget.now();
    _today = _civilDay(now);
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    final state = binding.lifecycleState;
    if (state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      _scheduleDayBoundary(now);
    }
  }

  @override
  void dispose() {
    _dayBoundary?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _titleFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDay();
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _dayBoundary?.cancel();
    }
  }

  static DateTime _civilDay(DateTime now) =>
      DateTime.utc(now.year, now.month, now.day);

  void _refreshDay() {
    final now = widget.now();
    final today = _civilDay(now);
    if (today != _today) setState(() => _today = today);
    _scheduleDayBoundary(now);
  }

  void _scheduleDayBoundary(DateTime now) {
    _dayBoundary?.cancel();
    final nextDay = now.isUtc
        ? DateTime.utc(now.year, now.month, now.day + 1)
        : DateTime(now.year, now.month, now.day + 1);
    _dayBoundary = Timer(nextDay.difference(now), _refreshDay);
  }

  void _back() {
    if (_actionOpen || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop<void>();
  }

  void _restoreTitleFocus() {
    _titleFocus.requestFocus();
    final titleContext = _titleFocus.context;
    if (titleContext != null) {
      Scrollable.ensureVisible(
        titleContext,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
  }

  Future<void> _openAction(RecurringAction action) async {
    if (_actionOpen || ModalRoute.of(context)?.isCurrent != true) return;
    _actionOpen = true;
    try {
      final result = await Navigator.of(context).push(
        MaterialPageRoute<({int? correctedAmountCents})>(
          builder: (_) => RecurringActionPage(
            occurrence: _occurrence,
            action: action,
            store: widget.store,
            now: widget.now,
          ),
        ),
      );
      if (!mounted) return;
      if (result == null) {
        _restoreTitleFocus();
        return;
      }
      unawaited(widget.onChanged());
      if (result.correctedAmountCents case final int cents) {
        setState(() {
          _occurrence = RecurringOccurrence(
            charge: _occurrence.charge,
            date: _occurrence.date,
            amountCents: cents,
            sourceName: _occurrence.sourceName,
          );
        });
        _restoreTitleFocus();
      } else if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop<void>();
      }
    } finally {
      _actionOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: _buildDetail(context),
  );

  Widget _buildDetail(BuildContext context) {
    final occurrence = _occurrence;
    final charge = occurrence.charge;
    final sourceName = occurrence.sourceName;
    final endsOn = charge.endsOn;
    final isSubscription = charge.kind == RecurringKind.subscription;
    final canCorrect = occurrence.date.isBefore(_today);
    final hasUpcomingDue = charge.nextDueOnOrAfter(_today) != null;
    final colors = HaloColors.of(context);
    final seriesControlStyle = paymentControlStyle(
      context,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      minHeight: 44,
    );
    return PaymentPageLayout(
      onBack: _back,
      child: _DetailContent(
        eyebrow: isSubscription ? kSubscriptionTypeLabel : kPaymentTypeLabel,
        title: charge.name,
        amountCents: occurrence.amountCents,
        titleFocus: _titleFocus,
        status: identical(occurrence, widget.occurrence)
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  key: ObjectKey(occurrence),
                  container: true,
                  liveRegion: true,
                  child: Text(
                    'Montant corrigé.',
                    style: TextStyle(color: colors.soft),
                  ),
                ),
              ),
        rows: [
          if (sourceName != null && sourceName != charge.name)
            PaymentProperty(label: 'Source', value: sourceName),
          PaymentProperty(
            label: paymentRecurrenceLabel,
            value: formatRecurringCadence(charge.cadence),
          ),
          if (isSubscription)
            PaymentProperty(
              label: firstChargeDateLabel,
              value: formatPaymentLongDate(charge.firstChargeOn),
            ),
          PaymentProperty(
            label: isSubscription ? 'Échéance' : paymentDateLabel,
            value: formatPaymentLongDate(occurrence.date),
          ),
          if (endsOn != null)
            PaymentProperty(
              label: 'Fin de la récurrence',
              value: formatPaymentLongDate(endsOn),
            ),
        ],
        actions: [
          if (canCorrect)
            HaloPrimaryButton(
              label: 'Corriger ce montant',
              onPressed: () => _openAction(RecurringAction.correctAmount),
              expand: true,
            ),
          if (hasUpcomingDue) ...[
            if (canCorrect) const SizedBox(height: 17),
            Semantics(
              container: true,
              explicitChildNodes: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    headingLevel: 2,
                    child: Text(
                      paymentRecurrenceLabel,
                      style: HaloTypography.sectionTitle(colors),
                    ),
                  ),
                  TextButton(
                    style: seriesControlStyle,
                    onPressed: () => _openAction(RecurringAction.changeAmount),
                    child: const Text('Changer le montant'),
                  ),
                  if (endsOn == null)
                    TextButton(
                      style: seriesControlStyle,
                      onPressed: () => _openAction(RecurringAction.end),
                      child: const Text('Arrêter la récurrence'),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({
    required this.eyebrow,
    required this.title,
    required this.amountCents,
    required this.rows,
    this.titleFocus,
    this.status,
    this.actions = const [],
  });

  final String eyebrow;
  final String title;
  final int amountCents;
  final List<PaymentProperty> rows;
  final FocusNode? titleFocus;
  final Widget? status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentHeading(eyebrow: eyebrow, title: title, focusNode: titleFocus),
        ?status,
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 26),
          child: Text(
            formatPaymentAmount(BigInt.from(amountCents)),
            style: HaloTypography.detailTotal(context, HaloColors.of(context)),
          ),
        ),
        PaymentProperties(rows: rows),
        if (actions.isNotEmpty) ...[const SizedBox(height: 17), ...actions],
      ],
    );
  }
}
