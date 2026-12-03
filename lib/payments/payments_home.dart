import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_store.dart';

/// Opens the durable payment store owned by the Home screen.
typedef PaymentStoreOpener = Future<PaymentStore> Function();

/// Halo Home for the saved month.
///
/// The page owns the store connection (opened once per app instance) and the
/// month lifecycle: local month on start, Android resume and the next local
/// month boundary.
class PaymentsHomePage extends StatefulWidget {
  const PaymentsHomePage({
    super.key,
    required this.openStore,
    this.now = DateTime.now,
    required this.onAddPayment,
    required this.onOpenPayment,
  });

  final PaymentStoreOpener openStore;
  final DateTime Function() now;

  /// Opens the add route and refreshes the month when it returns a payment.
  final Future<Payment?> Function(PaymentStore store) onAddPayment;

  /// Opens the detail route for a saved payment.
  ///
  /// The detail reports committed writes through `onChanged`, after which the
  /// month must be read again.
  final Future<void> Function(
    PaymentStore store,
    Payment payment,
    Future<void> Function() onChanged,
  )
  onOpenPayment;

  @override
  State<PaymentsHomePage> createState() => _PaymentsHomePageState();
}

class _PaymentsHomePageState extends State<PaymentsHomePage>
    with WidgetsBindingObserver {
  PaymentStore? _store;
  bool _opening = true;
  bool _openingFailed = false;
  bool _readingFailed = false;
  bool _loading = true;
  bool _isAdding = false;
  bool _detailOpen = false;
  bool _openInFlight = false;
  bool _foreground = true;
  bool _routeWasCurrent = true;
  DateTime? _month;
  MonthPayments? _monthPayments;
  Future<MonthPayments>? _activeRead;
  Timer? _boundaryTimer;
  Timer? _savedTimer;
  bool _saved = false;
  final FocusNode _titleFocus = FocusNode(debugLabel: 'home-month-title');
  bool _didRequestTitleFocus = false;

  @override
  void initState() {
    super.initState();
    _foreground = _isForeground(WidgetsBinding.instance.lifecycleState);
    _titleFocus.skipTraversal = true;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_didRequestTitleFocus) {
        _didRequestTitleFocus = true;
        _titleFocus.requestFocus();
      }
    });
    _openStore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
    if (isCurrent && !_routeWasCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
          _titleFocus.requestFocus();
        }
      });
    }
    _routeWasCurrent = isCurrent;
  }

  @override
  void dispose() {
    _foreground = false;
    _boundaryTimer?.cancel();
    _savedTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _titleFocus.dispose();
    final store = _store;
    _store = null;
    if (store != null) {
      unawaited(store.close());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      _scheduleMonthBoundary();
      _readMonth();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foreground = false;
      _boundaryTimer?.cancel();
      _boundaryTimer = null;
    }
  }

  Future<void> _openStore() async {
    if (_openInFlight) {
      return;
    }
    _openInFlight = true;
    if (!_opening || _openingFailed || _readingFailed) {
      setState(() {
        _opening = true;
        _openingFailed = false;
        _readingFailed = false;
      });
    }
    try {
      final opened = await widget.openStore();
      if (!mounted) {
        await opened.close();
        return;
      }
      setState(() {
        _store = opened;
        _opening = false;
        _openingFailed = false;
      });
      _scheduleMonthBoundary();
      await _readMonth();
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _opening = false;
        _openingFailed = true;
      });
    } finally {
      _openInFlight = false;
    }
  }

  Future<void> _readMonth({bool invalidate = false}) {
    final store = _store;
    if (store == null || !mounted) {
      return Future<void>.value();
    }
    final month = _monthOf(widget.now());
    final monthChanged =
        _month == null ||
        _month!.year != month.year ||
        _month!.month != month.month;
    // Every new read supersedes the previous one: after a resume snapshot, a
    // save-triggered refresh must query again instead of reusing stale rows.
    final recovering = _readingFailed;
    final future = store.readMonth(month);
    _activeRead = future;
    setState(() {
      _month = month;
      if (monthChanged || _monthPayments == null || recovering || invalidate) {
        _monthPayments = null;
        _loading = true;
      }
      _readingFailed = false;
    });
    return _completeRead(future);
  }

  Future<void> _completeRead(Future<MonthPayments> future) async {
    try {
      final result = await future;
      if (!mounted || !identical(_activeRead, future)) {
        return;
      }
      _activeRead = null;
      setState(() {
        _monthPayments = result;
        _loading = false;
        _readingFailed = false;
      });
    } catch (_) {
      if (!mounted || !identical(_activeRead, future)) {
        return;
      }
      _activeRead = null;
      setState(() {
        _loading = false;
        _readingFailed = true;
      });
    }
  }

  void _scheduleMonthBoundary() {
    if (!_foreground || !mounted) {
      return;
    }
    _boundaryTimer?.cancel();
    final now = widget.now();
    final nextMonth = DateTime(now.year, now.month + 1);
    var delay = nextMonth.difference(now);
    if (delay <= Duration.zero) {
      delay = const Duration(milliseconds: 1);
    }
    _boundaryTimer = Timer(delay, () {
      if (!mounted || !_foreground) {
        return;
      }
      _readMonth();
      _scheduleMonthBoundary();
    });
  }

  void _retry() {
    if (_store == null) {
      if (!_openingFailed) {
        return;
      }
      _openStore();
    } else {
      if (!_readingFailed) {
        return;
      }
      _readMonth();
    }
  }

  Future<void> _handleAdd() async {
    final store = _store;
    if (store == null || _isAdding) {
      return;
    }
    _savedTimer?.cancel();
    setState(() {
      _isAdding = true;
      _saved = false;
    });
    try {
      final payment = await widget.onAddPayment(store);
      if (!mounted) {
        return;
      }
      if (payment != null) {
        _showSaved();
        await _readMonth();
      }
    } finally {
      if (mounted) {
        setState(() => _isAdding = false);
      }
    }
  }

  Future<void> _handleOpenPayment(Payment payment) async {
    final store = _store;
    if (store == null || _detailOpen) {
      return;
    }
    _detailOpen = true;
    try {
      await widget.onOpenPayment(
        store,
        payment,
        () => _readMonth(invalidate: true),
      );
    } finally {
      _detailOpen = false;
    }
  }

  void _showSaved() {
    _savedTimer?.cancel();
    setState(() => _saved = true);
    _savedTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final month = _month ?? _monthOf(widget.now());
    final data = _monthPayments;
    final hasFailed = _openingFailed || _readingFailed;
    return HaloScaffold(
      child: HaloContent(
        scrollable: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _HomeHeader(colors: colors),
            if (_saved)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Fiche enregistrée.',
                    style: HaloTypography.summaryNote(colors),
                  ),
                ),
              ),
            HaloSeigaiha(
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Focus(
                      key: const ValueKey('home-month-title-focus'),
                      focusNode: _titleFocus,
                      child: Semantics(
                        header: true,
                        label: formatPaymentMonth(month),
                        excludeSemantics: true,
                        child: Text(
                          formatPaymentMonth(month),
                          style: HaloTypography.monthTitle(context, colors),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    if (hasFailed)
                      _ErrorPanel(onRetry: _retry)
                    else ...<Widget>[
                      HaloEyebrow(text: 'Total du mois'),
                      const SizedBox(height: 2),
                      if (data == null && _loading)
                        Text(
                          'Chargement…',
                          style: HaloTypography.summaryNote(colors),
                        )
                      else
                        Text(
                          formatPaymentAmount(data?.totalCents ?? BigInt.zero),
                          style: HaloTypography.monthTotal(context, colors),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Précommandes du mois incluses.',
                        style: HaloTypography.summaryNote(colors),
                      ),
                      const SizedBox(height: 14),
                      if (_store != null && data != null)
                        _AddButton(
                          colors: colors,
                          onPressed: _isAdding ? null : _handleAdd,
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (!hasFailed && data != null) ...<Widget>[
              const SizedBox(height: 24),
              _SectionHeader(title: 'À recevoir', count: 0, colors: colors),
              HaloPanel(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Aucune précommande ce mois-ci.',
                  style: HaloTypography.summaryNote(colors),
                ),
              ),
              const SizedBox(height: 24),
              _SectionHeader(
                title: 'Dépenses',
                count: data.payments.length,
                colors: colors,
              ),
              _ExpensePanel(
                payments: data.payments,
                colors: colors,
                onOpenPayment: _handleOpenPayment,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  static bool _isForeground(AppLifecycleState? state) {
    return state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.colors});

  final HaloColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Row(
        children: <Widget>[
          Text(
            '棚',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w600,
              height: 1,
              color: colors.seal,
            ),
          ),
          const SizedBox(width: 8),
          Text('tana', style: HaloTypography.wordmark(colors)),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.colors, required this.onPressed});

  final HaloColors colors;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return HaloPrimaryButton(
      label: 'Ajouter une dépense',
      pill: true,
      onPressed: onPressed,
      icon: ExcludeSemantics(
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: colors.dateInk,
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.add_rounded, size: 16, color: colors.dateFace),
        ),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return HaloPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Impossible de charger les dépenses.',
            style: TextStyle(fontSize: 13, height: 1.4, color: colors.ink),
          ),
          const SizedBox(height: 8),
          HaloTextButton(label: 'Réessayer', onPressed: onRetry),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.colors,
  });

  final String title;
  final int count;
  final HaloColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: <Widget>[
          Semantics(
            header: true,
            label: title,
            excludeSemantics: true,
            child: Text(title, style: HaloTypography.sectionTitle(colors)),
          ),
          const Spacer(),
          Text(
            count.toString().padLeft(2, '0'),
            style: HaloTypography.counter(colors),
          ),
        ],
      ),
    );
  }
}

class _ExpensePanel extends StatelessWidget {
  const _ExpensePanel({
    required this.payments,
    required this.colors,
    required this.onOpenPayment,
  });

  final List<Payment> payments;
  final HaloColors colors;
  final void Function(Payment payment) onOpenPayment;

  @override
  Widget build(BuildContext context) {
    return HaloPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: payments.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Aucune ce mois-ci.',
                style: TextStyle(fontSize: 13, height: 1.4, color: colors.soft),
              ),
            )
          : Column(
              children: <Widget>[
                for (
                  var index = 0;
                  index < payments.length;
                  index++
                ) ...<Widget>[
                  _ExpenseRow(
                    payment: payments[index],
                    colors: colors,
                    first: index == 0,
                    last: index == payments.length - 1,
                    onTap: () => onOpenPayment(payments[index]),
                  ),
                  if (index != payments.length - 1)
                    HaloWaveSeparator(color: colors.line),
                ],
              ],
            ),
    );
  }
}

class _ExpenseRow extends StatefulWidget {
  const _ExpenseRow({
    required this.payment,
    required this.colors,
    required this.first,
    required this.last,
    required this.onTap,
  });

  final Payment payment;
  final HaloColors colors;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  State<_ExpenseRow> createState() => _ExpenseRowState();
}

class _ExpenseRowState extends State<_ExpenseRow> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final payment = widget.payment;
    final highlighted = _hovered || _focused;
    // In dark theme the hover background is date-face; secondary text then
    // drops below 4.5:1, so it switches to ink while hovered or focused.
    final secondary = colors.isDark && (highlighted || _pressed)
        ? colors.ink
        : colors.soft;
    final radius = BorderRadius.vertical(
      top: Radius.circular(widget.first ? 13 : 0),
      bottom: Radius.circular(widget.last ? 13 : 0),
    );
    final amount = formatPaymentAmount(BigInt.from(payment.amountCents));
    final label =
        '${formatPaymentShortDate(payment.paidOn)}, ${payment.name}, '
        '$kPaymentTypeLabel, $amount';

    return Semantics(
      container: true,
      button: true,
      label: label,
      onTap: widget.onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (value) {
          if (_hovered != value) {
            setState(() => _hovered = value);
          }
        },
        onShowFocusHighlight: (value) {
          if (_focused != value) {
            setState(() => _focused = value);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 120),
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: highlighted ? colors.dateFace : Colors.transparent,
              borderRadius: radius,
              border: Border.all(
                color: _focused ? colors.focus : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 54,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      formatPaymentShortDate(payment.paidOn),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                        fontFeatures: HaloTypography.tabularFigures,
                        color: secondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        payment.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: colors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ExcludeSemantics(
                            child: Icon(
                              Icons.shopping_bag_outlined,
                              size: 14,
                              color: secondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              kPaymentTypeLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                height: 1.4,
                                color: secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 91),
                  child: Text(
                    amount,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      letterSpacing: -0.15,
                      fontFeatures: HaloTypography.tabularFigures,
                      color: colors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
