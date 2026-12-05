import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';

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
    required this.onOpenExpense,
    required this.onThemeLoaded,
    required this.onOpenSettings,
  });

  final PaymentStoreOpener openStore;
  final DateTime Function() now;

  /// Opens the add route and refreshes the month when it reports a committed
  /// save.
  final Future<bool?> Function(PaymentStore store) onAddPayment;

  /// Opens the detail route for a ledger expense.
  ///
  /// The detail reports committed writes through `onChanged`, after which the
  /// month must be read again.
  final Future<void> Function(
    PaymentStore store,
    LedgerExpense expense,
    Future<void> Function() onChanged,
  )
  onOpenExpense;

  /// Reports the persisted theme mode before the Home actions are enabled.
  final ValueChanged<ThemeMode> onThemeLoaded;

  final Future<void> Function(
    PaymentStore store,
    bool includePreorders,
    Future<void> Function(bool include) onCommit,
  )
  onOpenSettings;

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
  bool _settingsOpen = false;
  bool _restoreSettingsFocus = false;
  bool _revealTitleAfterRecurringDetail = false;
  bool _focusRestoreScheduled = false;
  bool _includePreorders = true;
  bool _openInFlight = false;
  bool _foreground = true;
  bool _routeWasCurrent = true;
  DateTime? _month;

  /// Month explicitly chosen by the reader; null follows the device month.
  DateTime? _selectedMonth;
  MonthExpenses? _monthExpenses;
  Future<MonthExpenses>? _activeRead;
  Timer? _boundaryTimer;
  Timer? _savedTimer;
  bool _saved = false;
  final FocusNode _titleFocus = FocusNode(debugLabel: 'home-month-title');
  final FocusNode _previousMonthFocus = FocusNode(
    debugLabel: 'home-previous-month',
  );
  final FocusNode _nextMonthFocus = FocusNode(debugLabel: 'home-next-month');
  final FocusNode _settingsFocus = FocusNode(debugLabel: 'home-settings');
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
      _scheduleFocusRestore();
    }
    _routeWasCurrent = isCurrent;
  }

  void _scheduleFocusRestore() {
    if (_focusRestoreScheduled) return;
    _focusRestoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusRestoreScheduled = false;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      final focus = _restoreSettingsFocus ? _settingsFocus : _titleFocus;
      _restoreSettingsFocus = false;
      focus.requestFocus();
      if (_revealTitleAfterRecurringDetail) {
        _revealTitleAfterRecurringDetail = false;
        final titleContext = focus == _titleFocus ? _titleFocus.context : null;
        if (titleContext != null) {
          unawaited(
            Scrollable.ensureVisible(
              titleContext,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
            ),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _foreground = false;
    _boundaryTimer?.cancel();
    _savedTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _titleFocus.dispose();
    _previousMonthFocus.dispose();
    _nextMonthFocus.dispose();
    _settingsFocus.dispose();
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
      try {
        if (!mounted) return;
        final include = await opened.readIncludePreorders();
        if (!mounted) return;
        final themeMode = await opened.readThemeMode();
        if (!mounted) return;
        widget.onThemeLoaded(themeMode);
        setState(() {
          _store = opened;
          _includePreorders = include;
          _opening = false;
          _openingFailed = false;
        });
      } finally {
        if (!identical(_store, opened)) {
          await opened.close();
        }
      }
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

  Future<void> _readMonth({bool invalidate = false, DateTime? stepTo}) {
    final store = _store;
    if (store == null || !mounted) {
      return Future<void>.value();
    }
    final liveMonth = _monthOf(widget.now());
    final selected = stepTo == null
        ? _selectedMonth
        : (_isSameMonth(stepTo, liveMonth) ? null : stepTo);
    final month = selected ?? liveMonth;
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
      _selectedMonth = selected;
      if (monthChanged || _monthExpenses == null || recovering || invalidate) {
        _monthExpenses = null;
        _loading = true;
      }
      _readingFailed = false;
    });
    return _completeRead(future);
  }

  DateTime _displayedMonth() {
    return _selectedMonth ?? _month ?? _monthOf(widget.now());
  }

  bool _canStepMonth(int delta) {
    if (_store == null) return false;
    final displayed = _displayedMonth();
    final target = DateTime(displayed.year, displayed.month + delta);
    return target.year >= 1 && target.year <= 9999;
  }

  void _stepMonth(int delta) {
    if (!_canStepMonth(delta)) return;
    final displayed = _displayedMonth();
    _readMonth(stepTo: DateTime(displayed.year, displayed.month + delta));
  }

  void _resetToCurrentMonth() {
    if (_selectedMonth == null) return;
    _selectedMonth = null;
    _readMonth();
    // The reset action disappears with the pin; keyboard focus must not be
    // lost with it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _titleFocus.requestFocus();
    });
  }

  Future<void> _completeRead(Future<MonthExpenses> future) async {
    try {
      final result = await future;
      if (!mounted || !identical(_activeRead, future)) {
        return;
      }
      _activeRead = null;
      setState(() {
        _monthExpenses = result;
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
      final saved = await widget.onAddPayment(store);
      if (!mounted) {
        return;
      }
      if (saved == true) {
        _showSaved();
        await _readMonth();
      }
    } finally {
      if (mounted) {
        setState(() => _isAdding = false);
      }
    }
  }

  Future<void> _handleOpenExpense(LedgerExpense expense) async {
    final store = _store;
    if (store == null || _detailOpen) {
      return;
    }
    if (expense is RecurringOccurrence &&
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _detailOpen = true;
    if (expense is RecurringOccurrence) _revealTitleAfterRecurringDetail = true;
    try {
      await widget.onOpenExpense(
        store,
        expense,
        () => _readMonth(invalidate: true),
      );
    } finally {
      _detailOpen = false;
      if (mounted && _revealTitleAfterRecurringDetail) _scheduleFocusRestore();
    }
  }

  Future<void> _handleOpenSettings() async {
    final store = _store;
    if (store == null ||
        _settingsOpen ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _settingsOpen = true;
    _restoreSettingsFocus = true;
    try {
      await widget.onOpenSettings(store, _includePreorders, (include) async {
        await store.setIncludePreorders(include);
        if (mounted) setState(() => _includePreorders = include);
      });
    } finally {
      _settingsOpen = false;
      if (mounted && _restoreSettingsFocus) _scheduleFocusRestore();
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
    final now = widget.now();
    final month = _selectedMonth ?? _month ?? _monthOf(now);
    final pinned = _selectedMonth != null;
    // The clock, not the pin, decides whether the shown month is the calendar
    // month: a pinned future month still becomes current on rollover.
    final currentMonth = _isSameMonth(month, _monthOf(now));
    final data = _monthExpenses;
    final hasFailed = _openingFailed || _readingFailed;
    return HaloScaffold(
      child: HaloContent(
        scrollable: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _HomeHeader(
              colors: colors,
              settingsFocus: _settingsFocus,
              onSettings: _store == null ? null : _handleOpenSettings,
            ),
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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: Focus(
                            key: const ValueKey('home-month-title-focus'),
                            focusNode: _titleFocus,
                            child: Semantics(
                              header: true,
                              headingLevel: 1,
                              liveRegion: true,
                              label: formatPaymentMonth(month),
                              excludeSemantics: true,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: DecoratedBox(
                                  key: const ValueKey('home-month-title-cue'),
                                  decoration: currentMonth
                                      ? BoxDecoration(
                                          color: colors.isDark
                                              ? colors.dateFace
                                              : colors.haloBottom,
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                        )
                                      : const BoxDecoration(),
                                  child: Padding(
                                    padding: currentMonth
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          )
                                        : EdgeInsets.zero,
                                    child: Text(
                                      formatPaymentMonth(month),
                                      style: HaloTypography.monthTitle(
                                        context,
                                        colors,
                                      ).copyWith(
                                        color: currentMonth
                                            ? Colors.white
                                            : colors.soft,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (pinned) ...<Widget>[
                          _MonthIconButton(
                            label: 'Mois en cours',
                            icon: Icons.today_rounded,
                            onPressed: _resetToCurrentMonth,
                          ),
                          const SizedBox(width: 2),
                        ],
                        const SizedBox(width: 4),
                        _MonthIconButton(
                          label: 'Mois précédent',
                          icon: Icons.chevron_left_rounded,
                          focusNode: _previousMonthFocus,
                          onPressed: _canStepMonth(-1)
                              ? () => _stepMonth(-1)
                              : null,
                        ),
                        const SizedBox(width: 2),
                        _MonthIconButton(
                          label: 'Mois suivant',
                          icon: Icons.chevron_right_rounded,
                          focusNode: _nextMonthFocus,
                          onPressed: _canStepMonth(1)
                              ? () => _stepMonth(1)
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    if (hasFailed)
                      _ErrorPanel(onRetry: _retry)
                    else ...<Widget>[
                      HaloEyebrow(
                        text: currentMonth
                            ? 'Total du mois en cours'
                            : 'Total du mois',
                      ),
                      const SizedBox(height: 2),
                      if (data == null && _loading)
                        Text(
                          'Chargement…',
                          style: HaloTypography.summaryNote(colors),
                        )
                      else
                        Text(
                          formatPaymentAmount(
                            data?.totalCents(
                                  includePreorders: _includePreorders,
                                ) ??
                                BigInt.zero,
                          ),
                          style: HaloTypography.monthTotal(context, colors),
                        ),
                      if (_store != null) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          _includePreorders
                              ? 'Précommandes du mois incluses.'
                              : 'Précommandes du mois exclues.',
                          style: HaloTypography.summaryNote(colors),
                        ),
                        const SizedBox(height: 14),
                      ],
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
              _SectionHeader(
                title: 'À recevoir',
                count: data.preorders.length,
                colors: colors,
              ),
              if (data.preorders.isEmpty)
                HaloPanel(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Aucune précommande ce mois-ci.',
                    style: HaloTypography.summaryNote(colors),
                  ),
                )
              else
                for (var index = 0; index < data.preorders.length; index++) ...[
                  if (index != 0) const SizedBox(height: 6),
                  _PreorderCard(
                    key: ValueKey('preorder:${data.preorders[index].id}'),
                    payment: data.preorders[index],
                    colors: colors,
                    onTap: _handleOpenExpense,
                  ),
                ],
              const SizedBox(height: 24),
              _SectionHeader(
                title: 'Dépenses',
                count: data.expenses.length,
                colors: colors,
              ),
              _ExpensePanel(
                expenses: data.expenses,
                colors: colors,
                onOpenExpense: _handleOpenExpense,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  static bool _isSameMonth(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month;
  }

  static bool _isForeground(AppLifecycleState? state) {
    return state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.colors,
    required this.settingsFocus,
    required this.onSettings,
  });

  final HaloColors colors;
  final FocusNode settingsFocus;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
          const Spacer(),
          Flexible(
            flex: 3,
            child: Align(
              alignment: Alignment.centerRight,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: TextButton(
                    focusNode: settingsFocus,
                    onPressed: onSettings,
                    style: ButtonStyle(
                      minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      ),
                      shape: const WidgetStatePropertyAll(StadiumBorder()),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.standard,
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.disabled)
                            ? colors.soft
                            : colors.ink,
                      ),
                      backgroundColor: WidgetStateProperty.resolveWith((
                        states,
                      ) {
                        if (states.contains(WidgetState.pressed)) {
                          return Color.lerp(
                            colors.control,
                            colors.controlRim,
                            0.3,
                          );
                        }
                        if (states.contains(WidgetState.hovered)) {
                          return Color.lerp(
                            colors.control,
                            colors.controlRim,
                            0.15,
                          );
                        }
                        return colors.control;
                      }),
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      side: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.focused)
                            ? BorderSide(color: colors.focus, width: 3)
                            : BorderSide(color: colors.controlRim),
                      ),
                      splashFactory: NoSplash.splashFactory,
                      animationDuration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 100),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ExcludeSemantics(
                          child: Icon(Icons.settings_outlined, size: 17),
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Réglages',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight(650),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon-only Halo secondary control for the month block.
class _MonthIconButton extends StatelessWidget {
  const _MonthIconButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.focusNode,
  });

  final String label;
  final IconData icon;
  final FocusNode? focusNode;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return MergeSemantics(
      child: Semantics(
        label: label,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: TextButton(
            focusNode: focusNode,
            onPressed: onPressed,
            style:
                paymentControlStyle(
                  context,
                  padding: EdgeInsets.zero,
                  minHeight: 44,
                ).copyWith(
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.disabled)
                        ? colors.soft
                        : colors.dateInk,
                  ),
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) =>
                        states.contains(WidgetState.hovered) ||
                            states.contains(WidgetState.pressed)
                        ? colors.dateFace
                        : Colors.transparent,
                  ),
                  side: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? BorderSide(color: colors.focus, width: 2)
                        : BorderSide.none,
                  ),
                ),
            child: ExcludeSemantics(child: Icon(icon, size: 20)),
          ),
        ),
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
          Expanded(
            child: Semantics(
              header: true,
              label: title,
              excludeSemantics: true,
              child: Text(title, style: HaloTypography.sectionTitle(colors)),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            count.toString().padLeft(2, '0'),
            style: HaloTypography.counter(colors),
          ),
        ],
      ),
    );
  }
}

class _PreorderCard extends StatefulWidget {
  const _PreorderCard({
    super.key,
    required this.payment,
    required this.colors,
    required this.onTap,
  });

  final Payment payment;
  final HaloColors colors;
  final void Function(Payment) onTap;

  @override
  State<_PreorderCard> createState() => _PreorderCardState();
}

class _PreorderCardState extends State<_PreorderCard> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  void _open() => widget.onTap(widget.payment);

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final payment = widget.payment;
    final amount = formatPaymentAmount(BigInt.from(payment.amountCents));
    final highlighted = _hovered || _pressed || _focused;
    final secondary = colors.isDark && highlighted ? colors.ink : colors.soft;
    return Semantics(
      container: true,
      button: true,
      label:
          'Sortie le ${formatPaymentLongDate(payment.date)}, '
          '${payment.name}, $amount',
      onTap: _open,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _open();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTapUp: (_) => setState(() => _pressed = false),
            onTap: _open,
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 120),
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.fromLTRB(10, 10, 15, 10),
              decoration: colors.panelDecoration().copyWith(
                color: highlighted ? colors.dateFace : colors.panel,
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _focused ? colors.focus : Colors.transparent,
                  width: 3,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 53,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: colors.dateFace,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          payment.date.day.toString().padLeft(2, '0'),
                          style: TextStyle(
                            color: colors.dateInk,
                            fontSize: 20,
                            fontWeight: const FontWeight(650),
                            fontFeatures: HaloTypography.tabularFigures,
                            height: 1.04,
                          ),
                        ),
                        Text(
                          formatPaymentMonthAbbreviation(payment.date),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.dateInk,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          payment.name,
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 16,
                            fontWeight: const FontWeight(650),
                            height: 1.25,
                            letterSpacing: -0.38,
                          ),
                        ),
                        Text(
                          amount,
                          style: TextStyle(
                            color: secondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            fontFeatures: HaloTypography.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 13),
                  Icon(Icons.chevron_right_rounded, size: 15, color: secondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpensePanel extends StatelessWidget {
  const _ExpensePanel({
    required this.expenses,
    required this.colors,
    required this.onOpenExpense,
  });

  final List<LedgerExpense> expenses;
  final HaloColors colors;
  final void Function(LedgerExpense expense) onOpenExpense;

  @override
  Widget build(BuildContext context) {
    return HaloPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: expenses.isEmpty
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
                  index < expenses.length;
                  index++
                ) ...<Widget>[
                  _ExpenseRow(
                    key: ValueKey<String>(_rowKey(expenses[index])),
                    expense: expenses[index],
                    colors: colors,
                    first: index == 0,
                    last: index == expenses.length - 1,
                    onTap: () => onOpenExpense(expenses[index]),
                  ),
                  if (index != expenses.length - 1)
                    HaloWaveSeparator(color: colors.line),
                ],
              ],
            ),
    );
  }

  static String _rowKey(LedgerExpense expense) {
    final source = expense is RecurringOccurrence ? 'recurring' : 'one-off';
    return '$source:${expense.id}';
  }
}

class _ExpenseRow extends StatefulWidget {
  const _ExpenseRow({
    super.key,
    required this.expense,
    required this.colors,
    required this.first,
    required this.last,
    required this.onTap,
  });

  final LedgerExpense expense;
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
    final expense = widget.expense;
    final isSubscription =
        expense is RecurringOccurrence &&
        expense.charge.kind == RecurringKind.subscription;
    final typeLabel = isSubscription
        ? kSubscriptionTypeLabel
        : kPaymentTypeLabel;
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
    final amount = formatPaymentAmount(BigInt.from(expense.amountCents));
    final label =
        '${formatPaymentShortDate(expense.date)}, ${expense.name}, '
        '$typeLabel, $amount';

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
                      formatPaymentShortDate(expense.date),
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
                        expense.name,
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
                              isSubscription
                                  ? Icons.repeat
                                  : Icons.shopping_bag_outlined,
                              size: 14,
                              color: secondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              typeLabel,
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
