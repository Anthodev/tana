import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../halo/status_announcement.dart';
import '../l10n/l10n.dart';
import 'edit_payment_page.dart';
import 'expense_icon.dart';
import 'installment_schedule_view.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';
import 'recurring_action_page.dart';
import 'shelf_figures.dart';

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

class _PaymentDetailPageState extends _DeletableDetailState<PaymentDetailPage> {
  late Payment _payment;
  bool _editOpen = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _payment = widget.payment;
  }

  Future<void> _edit() async {
    if (_busy) return;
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

  @override
  bool get _busy => _editOpen || _deleting;

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !_deleting,
    child: Stack(
      children: [
        _buildDetail(context),
        if (_saved)
          HaloStatusAnnouncement(
            context.l10n.entrySaved,
            key: ObjectKey(_payment),
          ),
      ],
    ),
  );

  Widget _buildDetail(BuildContext context) {
    final strings = context.l10n;
    final payment = _payment;
    final sourceName = payment.sourceName;
    final colors = HaloColors.of(context);
    return PaymentPageLayout(
      onBack: _deleting ? null : _back,
      child: _DetailContent(
        eyebrow: payment.isPreorder ? strings.preorder : strings.payment,
        expense: payment,
        store: widget.store,
        titleFocus: _titleFocus,
        rows: [
          if (sourceName != null && sourceName != payment.name)
            PaymentProperty(label: strings.source, value: sourceName),
          PaymentProperty(label: strings.recurrence, value: strings.oneOff),
          PaymentProperty(
            label: payment.isPreorder
                ? strings.releaseDate
                : strings.paymentDate,
            value: formatPaymentLongDate(
              payment.date,
              Localizations.localeOf(context),
            ),
          ),
        ],
        actions: [
          HaloPrimaryButton(
            label: strings.edit,
            icon: ExpenseGlyph(
              kind: ExpenseGlyphKind.edit,
              size: 20,
              color: colors.onAccent,
            ),
            onPressed: _deleting ? null : _edit,
            expand: true,
          ),
          const SizedBox(height: 14),
          _deleteAction(
            label: strings.delete,
            title: (l10n) => l10n.deletePaymentTitle,
            message: (l10n) => l10n.deletePaymentMessage,
            error: strings.paymentDeleteError,
            remove: () => widget.store.deletePayment(_payment.id),
            onChanged: widget.onChanged,
          ),
        ],
      ),
    );
  }
}

class InstallmentDetailPage extends StatefulWidget {
  const InstallmentDetailPage({
    super.key,
    required this.occurrence,
    required this.store,
    required this.onChanged,
  });

  final InstallmentOccurrence occurrence;
  final PaymentStore store;
  final Future<void> Function() onChanged;

  @override
  State<InstallmentDetailPage> createState() => _InstallmentDetailPageState();
}

class _InstallmentDetailPageState
    extends _DeletableDetailState<InstallmentDetailPage> {
  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final locale = Localizations.localeOf(context);
    final occurrence = widget.occurrence;
    final purchase = occurrence.purchase;
    final schedule = purchase.schedule;
    final sourceName = purchase.sourceName;
    final number = occurrence.due.number;
    return PopScope<void>(
      canPop: !_deleting,
      child: PaymentPageLayout(
        onBack: _deleting ? null : _back,
        sliverContent: true,
        child: InstallmentScheduleView(
          schedule: schedule,
          selectedNumber: number,
          header: _DetailContent(
            eyebrow: strings.installmentNumber(number, schedule.count),
            expense: occurrence,
            store: widget.store,
            titleFocus: _titleFocus,
            rows: [
              if (sourceName != null && sourceName != purchase.name)
                PaymentProperty(label: strings.source, value: sourceName),
              PaymentProperty(
                label: strings.dueDate,
                value: formatPaymentLongDate(occurrence.date, locale),
              ),
              PaymentProperty(
                label: strings.purchaseTotal,
                value: formatPaymentAmount(
                  BigInt.from(schedule.totalCents),
                  locale,
                ),
              ),
              PaymentProperty(
                label: strings.installmentCount,
                value: schedule.count.toString(),
              ),
              PaymentProperty(
                label: strings.firstInstallmentDate,
                value: formatPaymentLongDate(schedule.firstPaymentOn, locale),
              ),
            ],
          ),
          footer: _deleteAction(
            label: strings.deletePurchase,
            title: (l10n) => l10n.deletePurchaseTitle,
            message: (l10n) => l10n.deletePurchaseMessage,
            error: strings.deletePurchaseFailed,
            remove: () => widget.store.deleteInstallmentPurchase(purchase.id),
            onChanged: widget.onChanged,
          ),
        ),
      ),
    );
  }
}

abstract class _DeletableDetailState<T extends StatefulWidget> extends State<T> {
  final _titleFocus = FocusNode(debugLabel: 'payment-detail-title');
  final _deleteErrorKey = GlobalKey();
  bool _deleting = false;
  bool _deleteFailed = false;

  bool get _busy => _deleting;

  @override
  void initState() {
    super.initState();
    _titleFocus.requestFocus();
  }

  @override
  void dispose() {
    _titleFocus.dispose();
    super.dispose();
  }

  void _back() {
    if (_busy || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop<void>();
  }

  Widget _deleteAction({
    required String label,
    required String Function(AppLocalizations) title,
    required String Function(AppLocalizations) message,
    required String error,
    required Future<void> Function() remove,
    required Future<void> Function() onChanged,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextButton(
        style: paymentActionStyle(context, destructive: true),
        onPressed: _deleting
            ? null
            : () => _delete(title, message, remove, onChanged),
        child: Text(label),
      ),
      if (_deleteFailed)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            key: _deleteErrorKey,
            container: true,
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(color: HaloColors.of(context).error),
            ),
          ),
        ),
    ],
  );

  Future<void> _delete(
    String Function(AppLocalizations) title,
    String Function(AppLocalizations) message,
    Future<void> Function() remove,
    Future<void> Function() onChanged,
  ) async {
    if (_busy || ModalRoute.of(context)?.isCurrent != true) return;
    setState(() => _deleting = true);

    final confirmed = await showDialog<bool>(
      context: context,
      requestFocus: true,
      barrierColor: const Color(0x88080d24),
      builder: (context) => PaymentDeleteDialog(
        title: title(context.l10n),
        message: Text(message(context.l10n)),
        onResponse: (confirmed) {
          if (ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).pop(confirmed);
          }
        },
      ),
    );
    if (!mounted) return;
    _titleFocus.requestFocus();
    if (confirmed != true) {
      setState(() => _deleting = false);
      final titleContext = _titleFocus.context;
      if (titleContext != null && titleContext.mounted) {
        await Scrollable.ensureVisible(
          titleContext,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
      return;
    }
    if (_deleteFailed) setState(() => _deleteFailed = false);

    try {
      await remove();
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
    await onChanged();
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop<void>();
    }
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
    child: Stack(
      children: [
        _buildDetail(context),
        if (!identical(_occurrence, widget.occurrence))
          HaloStatusAnnouncement(
            context.l10n.amountCorrected,
            key: ObjectKey(_occurrence),
          ),
      ],
    ),
  );

  Widget _buildDetail(BuildContext context) {
    final strings = context.l10n;
    final locale = Localizations.localeOf(context);
    final occurrence = _occurrence;
    final charge = occurrence.charge;
    final sourceName = occurrence.sourceName;
    final endsOn = charge.endsOn;
    final isSubscription = charge.kind == RecurringKind.subscription;
    final canCorrect = occurrence.date.isBefore(_today);
    final hasUpcomingDue = charge.nextDueOnOrAfter(_today) != null;
    final colors = HaloColors.of(context);
    final seriesControlStyle = paymentActionStyle(context);
    return PaymentPageLayout(
      onBack: _back,
      child: _DetailContent(
        eyebrow: isSubscription ? strings.subscription : strings.payment,
        expense: occurrence,
        store: widget.store,
        titleFocus: _titleFocus,
        rows: [
          if (sourceName != null && sourceName != charge.name)
            PaymentProperty(label: strings.source, value: sourceName),
          PaymentProperty(
            label: strings.recurrence,
            value: formatRecurringCadence(charge.cadence, strings),
          ),
          if (isSubscription)
            PaymentProperty(
              label: strings.firstChargeDate,
              value: formatPaymentLongDate(charge.firstChargeOn, locale),
            ),
          PaymentProperty(
            label: isSubscription ? strings.dueDate : strings.paymentDate,
            value: formatPaymentLongDate(occurrence.date, locale),
          ),
          if (endsOn != null)
            PaymentProperty(
              label: strings.recurrenceEnd,
              value: formatPaymentLongDate(endsOn, locale),
            ),
        ],
        actions: [
          if (canCorrect)
            TextButton(
              style: seriesControlStyle,
              onPressed: () => _openAction(RecurringAction.correctAmount),
              child: Text(strings.correctAmount),
            ),
          if (hasUpcomingDue) ...[
            if (canCorrect) const SizedBox(height: 14),
            Semantics(
              container: true,
              explicitChildNodes: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    headingLevel: 2,
                    child: Text(
                      strings.recurrence,
                      style: HaloTypography.sectionTitle(colors),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    style: seriesControlStyle,
                    onPressed: () => _openAction(RecurringAction.changeAmount),
                    child: Text(strings.changeAmount),
                  ),
                  if (endsOn == null) ...[
                    const SizedBox(height: 14),
                    TextButton(
                      style: paymentActionStyle(context, destructive: true),
                      onPressed: () => _openAction(RecurringAction.end),
                      child: Text(strings.stopRecurrence),
                    ),
                  ],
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
    required this.expense,
    required this.store,
    required this.rows,
    this.titleFocus,
    this.actions = const [],
  });

  final String eyebrow;
  final LedgerExpense expense;
  final PaymentStore store;
  final List<PaymentProperty> rows;
  final FocusNode? titleFocus;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaymentHeading(
          eyebrow: eyebrow,
          title: expense.name,
          focusNode: titleFocus,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 26),
          child: Row(
            children: [
              ExpenseIconScope(
                store: store,
                child: ExpenseIcon(store: store, expense: expense),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: ShelfAmount(
                  text: formatPaymentAmount(
                    BigInt.from(expense.amountCents),
                    Localizations.localeOf(context),
                  ),
                  style: HaloTypography.detailTotal(
                    context,
                    HaloColors.of(context),
                  ),
                ),
              ),
            ],
          ),
        ),
        PaymentProperties(rows: rows),
        if (actions.isNotEmpty) ...[const SizedBox(height: 17), ...actions],
      ],
    );
  }
}
