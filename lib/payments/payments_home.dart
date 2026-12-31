import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/app_language.dart';
import '../l10n/l10n.dart';
import 'currency.dart';
import 'currency_scope.dart';
import 'expense_icon.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'recurrence.dart';
import 'shelf_figures.dart';
import 'spending_limit_page.dart';

part 'shelf_art.dart';
part 'shelf_calendar.dart';
part 'shelf_entries.dart';

const _fabFadeHeight = 80.0;

/// Opens the durable payment store owned by the Home screen.
typedef PaymentStoreOpener = Future<PaymentStore> Function();

/// Shelf Home for the saved month.
///
/// The page owns the store connection (opened once per app instance) and the
/// month lifecycle: local month on start, Android resume and the next local
/// day boundary.
class PaymentsHomePage extends StatefulWidget {
  const PaymentsHomePage({
    super.key,
    required this.openStore,
    this.now = DateTime.now,
    required this.onAddPayment,
    required this.onOpenExpense,
    required this.onLanguageLoaded,
    required this.onThemeLoaded,
    this.onCurrencyLoaded,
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

  final ValueChanged<AppLanguage> onLanguageLoaded;
  final ValueChanged<LedgerCurrency>? onCurrencyLoaded;

  /// Reports the persisted theme mode before the Home actions are enabled.
  final ValueChanged<ThemeMode> onThemeLoaded;

  final Future<void> Function(
    PaymentStore store,
    LedgerPreferences preferences,
    Future<void> Function(LedgerPreferences preferences) onCommit,
    Future<void> Function(int?) onDefaultLimitCommit,
  )
  onOpenSettings;

  @override
  State<PaymentsHomePage> createState() => _PaymentsHomePageState();
}

class _PaymentsHomePageState extends State<PaymentsHomePage>
    with WidgetsBindingObserver {
  PaymentStore? _store;
  LedgerCurrency _currency = LedgerCurrency.eur;
  bool _opening = true;
  bool _languageLoaded = false;
  bool _openingFailed = false;
  bool _readingFailed = false;
  bool _loading = true;
  bool _isAdding = false;
  bool _expanded = false;
  bool _addOnLeft = false;
  bool _sideReadFailed = false;
  int _catalogRevision = 0;
  int _turn = 0;
  int? _placedDay;
  FocusNode? _homeOpener;
  _RowReturn? _rowReturn;
  bool _dayOpen = false;
  bool _limitOpen = false;
  bool get _busy =>
      _isAdding || _settingsOpen || _detailOpen || _dayOpen || _limitOpen;
  bool _detailOpen = false;
  bool _settingsOpen = false;
  bool _restoreSettingsFocus = false;
  bool _focusRestoreScheduled = false;
  LedgerPreferences _preferences = defaultLedgerPreferences;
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
  final FocusNode _limitFocus = FocusNode(debugLabel: 'home-limit');
  bool _didRequestTitleFocus = false;

  @override
  void initState() {
    super.initState();
    _foreground = _isForeground(WidgetsBinding.instance.lifecycleState);
    _titleFocus.skipTraversal = true;
    WidgetsBinding.instance.addObserver(this);
    _openStore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currency = context.ledgerCurrency;
    if (_currency != currency) {
      // Drop the previous units and supersede any older read before rendering
      // the new symbol, even when Settings still covers the pinned month.
      _currency = currency;
      _readMonth(invalidate: true);
    }
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
    if (isCurrent && !_routeWasCurrent) {
      _scheduleFocusRestore();
    }
    _routeWasCurrent = isCurrent;
  }

  void _scheduleFocusRestore() {
    if (_focusRestoreScheduled) return;
    _focusRestoreScheduled = true;
    // A delegate may finish without pushing a route or changing the ledger.
    // In that case there is no route transition to schedule the next frame.
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusRestoreScheduled = false;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (_restoreSettingsFocus) {
        _restoreSettingsFocus = false;
        _homeOpener = null;
        _rowReturn = null;
        _settingsFocus.requestFocus();
        return;
      }
      if (_rowReturn != null && _loading) return;
      final opener = _homeOpener;
      final row = _rowReturn;
      _homeOpener = null;
      _rowReturn = null;
      final anchor = row?.anchor.currentContext;
      if (row != null && anchor != null) {
        final position = Scrollable.of(anchor).position;
        position.jumpTo(
          row.offset.clamp(position.minScrollExtent, position.maxScrollExtent),
        );
        Focus.of(anchor).requestFocus();
        return;
      }
      if (opener?.context?.mounted == true) {
        opener!.requestFocus();
        return;
      }
      _titleFocus.requestFocus();
      if (opener != null) {
        _titleFocus.context?.findRenderObject()?.showOnScreen();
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
    _limitFocus.dispose();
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
      _scheduleDayBoundary();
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
        _languageLoaded = false;
        _didRequestTitleFocus = false;
        _openingFailed = false;
        _readingFailed = false;
      });
    }
    try {
      final opened = await widget.openStore();
      try {
        if (!mounted) return;
        final language = await opened.readLanguage();
        if (!mounted) return;
        widget.onLanguageLoaded(language);
        setState(() => _languageLoaded = true);
        final preferences = await opened.readLedgerPreferences();
        if (!mounted) return;
        final themeMode = await opened.readThemeMode();
        if (!mounted) return;
        final onLeft = await opened.readAddOnLeft();
        if (!mounted) return;
        final currency = await opened.readCurrency();
        if (!mounted) return;
        _currency = currency;
        widget.onCurrencyLoaded?.call(currency);
        widget.onThemeLoaded(themeMode);
        setState(() {
          _store = opened;
          _addOnLeft = onLeft;
          _preferences = preferences;
          _opening = false;
          _openingFailed = false;
        });
      } finally {
        if (!identical(_store, opened)) {
          await opened.close();
        }
      }
      _scheduleDayBoundary();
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
      _turn = monthChanged && _month != null ? month.compareTo(_month!) : 0;
      _placedDay = null;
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
    _expanded = false;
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
    // Back can precede the post-write read; only the latest read can restore
    // the row or establish that it has disappeared.
    if (!_detailOpen && _rowReturn != null) _scheduleFocusRestore();
  }

  void _scheduleDayBoundary() {
    if (!_foreground || !mounted) {
      return;
    }
    _boundaryTimer?.cancel();
    final now = widget.now();
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    var delay = nextDay.difference(now);
    if (delay <= Duration.zero) {
      delay = const Duration(milliseconds: 1);
    }
    _boundaryTimer = Timer(delay, () {
      if (!mounted || !_foreground) {
        return;
      }
      _readMonth();
      _scheduleDayBoundary();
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
    if (store == null || _busy || ModalRoute.of(context)?.isCurrent != true) {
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
        final before = _monthExpenses;
        final month = _month;
        await _readMonth();
        final after = _monthExpenses;
        if (mounted && month == _month && before != null && after != null) {
          // The add route returns only a success flag, not a row ID.
          final existing = {
            for (final e in [...before.expenses, ...before.preorders])
              (e.runtimeType, e.id),
          };
          for (final e in [...after.expenses, ...after.preorders]) {
            if (!existing.contains((e.runtimeType, e.id))) {
              setState(() => _placedDay = e.date.day);
              break;
            }
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isAdding = false);
      }
    }
  }

  Future<void> _openDay(List<LedgerExpense> entries, FocusNode opener) async {
    final store = _store;
    if (store == null || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _homeOpener = opener;
    if (entries.length == 1) {
      await _handleOpenExpense(entries.single);
    } else {
      _dayOpen = true;
      try {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (dayContext) => _DayPage(
              entries: entries,
              store: store,
              onOpen: (expense, row) =>
                  _handleOpenExpense(expense, row: row, dayContext: dayContext),
            ),
          ),
        );
      } finally {
        _dayOpen = false;
      }
    }
    if (mounted && _homeOpener != null) _scheduleFocusRestore();
  }

  Future<void> _handleOpenExpense(
    LedgerExpense expense, {
    FocusNode? row,
    BuildContext? dayContext,
  }) async {
    final store = _store;
    if (store == null ||
        _detailOpen ||
        _settingsOpen ||
        _isAdding ||
        _dayOpen != (dayContext != null) ||
        ModalRoute.of(dayContext ?? context)?.isCurrent != true) {
      return;
    }
    _detailOpen = true;
    final fromList = dayContext == null && row != null;
    if (fromList) _homeOpener = row;
    final offset = fromList
        ? Scrollable.of(row.context!).position.pixels
        : null;
    var changed = false;
    try {
      await widget.onOpenExpense(store, expense, () {
        changed = true;
        if (offset != null) {
          _rowReturn = (
            key: _entryKey(expense),
            anchor: GlobalKey(),
            offset: offset,
          );
        }
        return _readMonth(invalidate: true);
      });
      // The day route is a snapshot. A write may remove or move its entries.
      if (changed &&
          dayContext != null &&
          dayContext.mounted &&
          ModalRoute.of(dayContext)?.isCurrent == true) {
        Navigator.of(dayContext).pop();
      }
    } finally {
      _detailOpen = false;
      if (mounted && fromList && _homeOpener != null) _scheduleFocusRestore();
      if (!changed && dayContext != null && row?.context?.mounted == true) {
        row!.requestFocus();
      }
    }
  }

  Future<void> _refreshSide() async {
    try {
      final left = await _store!.readAddOnLeft();
      if (mounted) {
        setState(() {
          _addOnLeft = left;
          _sideReadFailed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _sideReadFailed = true);
    }
  }

  Future<void> _openLimit(DateTime month, MonthExpenses data) async {
    final store = _store;
    if (store == null || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _limitOpen = true;
    _homeOpener = _limitFocus;
    try {
      // A day boundary or resume can change Home while this route is open.
      final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SpendingLimitPage(
            month: month,
            savedCents: data.overrideLimitCents,
            fallbackCents: data.defaultLimitCents,
            onCommit: (cents) => store.setSpendingLimit(cents, month: month),
          ),
        ),
      );
      if (mounted && changed == true) await _readMonth();
    } finally {
      _limitOpen = false;
      if (mounted && _homeOpener != null) _scheduleFocusRestore();
    }
  }

  Future<void> _handleOpenSettings() async {
    final store = _store;
    if (store == null || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _settingsOpen = true;
    _restoreSettingsFocus = true;
    try {
      await widget.onOpenSettings(
        store,
        _preferences,
        (preferences) async {
          await store.setLedgerPreferences(preferences);
          if (mounted) setState(() => _preferences = preferences);
        },
        (cents) async {
          await store.setSpendingLimit(cents);
          if (mounted) unawaited(_readMonth());
        },
      );
    } finally {
      if (mounted) {
        setState(() => _catalogRevision++);
        await _refreshSide();
      }
      _settingsOpen = false;
      if (mounted && _restoreSettingsFocus) _scheduleFocusRestore();
    }
  }

  void _showSaved() {
    _savedTimer?.cancel();
    setState(() {
      _saved = true;
      // The subscription wizard can create a source with its own logo.
      _catalogRevision++;
    });
    _savedTimer = Timer(const Duration(milliseconds: 2900), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    if (_opening && !_languageLoaded) {
      return HaloScaffold(
        child: ColoredBox(color: colors.paper, child: const SizedBox.expand()),
      );
    }
    if (!_didRequestTitleFocus) {
      _didRequestTitleFocus = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _titleFocus.requestFocus();
      });
    }
    final now = widget.now();
    final month = _displayedMonth();
    final current = _isSameMonth(month, now);
    final failed = _openingFailed || _readingFailed;
    final data = failed || _loading ? null : _monthExpenses;
    final store = _store;
    final gutter = _gutter(context);
    return HaloScaffold(
      child: ColoredBox(
        color: colors.paper,
        child: Stack(
          fit: StackFit.expand,
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: const Alignment(-.27, -1),
                        end: const Alignment(.27, 1),
                        colors: [colors.sky, colors.wall],
                        stops: const [0, .8],
                      ),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Header(
                          month: month,
                          titleFocus: _titleFocus,
                          settingsFocus: _settingsFocus,
                          previousFocus: _previousMonthFocus,
                          nextFocus: _nextMonthFocus,
                          onSettings: store == null
                              ? null
                              : _handleOpenSettings,
                          onReset: _selectedMonth == null
                              ? null
                              : _resetToCurrentMonth,
                          onPrevious: _canStepMonth(-1)
                              ? () => _stepMonth(-1)
                              : null,
                          onNext: _canStepMonth(1) ? () => _stepMonth(1) : null,
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal:
                                ((MediaQuery.sizeOf(context).width - 308) / 2)
                                    .clamp(0, 16),
                          ),
                          child: _Calendar(
                            month: month,
                            today: current ? now.day : null,
                            data: data,
                            include: _preferences.includePreorders,
                            expanded: _expanded,
                            turn: _turn,
                            placed: _placedDay,
                            onStep: _stepMonth,
                            onOpen: _openDay,
                            onFold: store == null
                                ? null
                                : () => setState(() {
                                    _turn = 0;
                                    _placedDay = null;
                                    _expanded = !_expanded;
                                  }),
                          ),
                        ),
                        _Summary(
                          data: data,
                          current: current,
                          preferences: _preferences,
                          limitFocus: _limitFocus,
                          onLimit: data == null
                              ? null
                              : () => _openLimit(month, data),
                          retry: failed ? _retry : null,
                        ),
                      ],
                    ),
                  ),
                  if (_sideReadFailed)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      child: Column(
                        children: [
                          Text(context.l10n.addPositionReadError),
                          HaloTextButton(
                            label: context.l10n.retry,
                            onPressed: _refreshSide,
                          ),
                        ],
                      ),
                    ),
                  if (store != null)
                    ExpenseIconScope(
                      key: ValueKey(_catalogRevision),
                      store: store,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: gutter),
                        child: Column(
                          children: [
                            if (data != null) ...[
                              _Entries(
                                store: store,
                                section: _EntrySection.preorders,
                                entries: data.preorders,
                                rowReturn: _rowReturn,
                                onOpen: (expense, row) =>
                                    _handleOpenExpense(expense, row: row),
                              ),
                              _Entries(
                                store: store,
                                section: _EntrySection.expenses,
                                entries: data.expenses,
                                rowReturn: _rowReturn,
                                onOpen: (expense, row) =>
                                    _handleOpenExpense(expense, row: row),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (data != null) ...[
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _fabFadeHeight,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          colors.paper.withValues(alpha: 0),
                          colors.paper,
                        ],
                        stops: const [0, .65],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 20,
                left: _addOnLeft ? 20 : null,
                right: _addOnLeft ? null : 20,
                width: 56,
                height: 56,
                child: _ShelfAction(
                  label: context.l10n.addExpense,
                  circular: true,
                  onTap: _isAdding ? null : (_) => _handleAdd(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.lacquer,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x29112940),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      size: 32,
                      color: colors.gleam,
                    ),
                  ),
                ),
              ),
            ],
            if (_saved)
              Positioned(
                bottom: 18,
                left: _addOnLeft ? 88 : 20,
                right: _addOnLeft ? 20 : 88,
                child: IgnorePointer(
                  child: Align(
                    alignment: _addOnLeft
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colors.ink,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Text(
                          context.l10n.entrySaved,
                          style: TextStyle(color: colors.paper, fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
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

double _gutter(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= 365 ? 16 : 20;

class _Header extends StatelessWidget {
  const _Header({
    required this.month,
    required this.titleFocus,
    required this.previousFocus,
    required this.nextFocus,
    required this.settingsFocus,
    required this.onSettings,
    required this.onReset,
    required this.onPrevious,
    required this.onNext,
  });
  final DateTime month;
  final FocusNode titleFocus, previousFocus, nextFocus, settingsFocus;
  final VoidCallback? onSettings, onReset, onPrevious, onNext;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final compact = MediaQuery.sizeOf(context).width <= 365;
    final strings = context.l10n;
    final title = formatPaymentMonth(month, Localizations.localeOf(context));
    final style = HaloTypography.monthTitle(context, colors);
    final split = title.lastIndexOf(' ');
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              _gutter(context),
              10,
              _gutter(context),
              0,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                textDirection: TextDirection.rtl,
                children: [
                  _HeaderButton(
                    order: 0,
                    label: strings.settings,
                    focusNode: settingsFocus,
                    onTap: onSettings,
                    tooltip: false,
                    child: CustomPaint(
                      size: const Size.square(22),
                      painter: _GlyphPainter(_Glyph.settings, colors.ink),
                    ),
                  ),
                  if (onReset != null)
                    Flexible(
                      flex: 3,
                      child: _HeaderButton(
                        order: 1,
                        label: strings.currentMonth,
                        onTap: onReset,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.today_rounded, size: 18),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                strings.currentMonth,
                                style: TextStyle(fontSize: compact ? 12.8 : 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    flex: 4,
                    child: Row(
                      children: [
                        CustomPaint(
                          size: const Size.square(27),
                          painter: _GlyphPainter(_Glyph.mark, colors.accent),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'tana',
                              style: HaloTypography.wordmark(colors),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 6 : 12,
              compact ? 0 : 4,
              compact ? 6 : 12,
              compact ? 6 : 12,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 44),
                  child: FocusTraversalOrder(
                    order: const NumericFocusOrder(2),
                    child: Focus(
                      key: const ValueKey('home-month-title-focus'),
                      focusNode: titleFocus,
                      child: Semantics(
                        header: true,
                        headingLevel: 1,
                        liveRegion: true,
                        label: title,
                        excludeSemantics: true,
                        child: Text.rich(
                          TextSpan(
                            text: title.substring(0, split),
                            children: [
                              TextSpan(
                                text: title.substring(split),
                                style: TextStyle(
                                  fontSize: style.fontSize! * .8,
                                  fontWeight: const FontWeight(460),
                                  color: colors.day,
                                ),
                              ),
                            ],
                          ),
                          style: style,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _HeaderButton(
                      order: 3,
                      label: strings.previousMonth,
                      focusNode: previousFocus,
                      onTap: onPrevious,
                      child: const Icon(Icons.chevron_left_rounded, size: 23),
                    ),
                    _HeaderButton(
                      order: 4,
                      label: strings.nextMonth,
                      focusNode: nextFocus,
                      onTap: onNext,
                      child: const Icon(Icons.chevron_right_rounded, size: 23),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.label,
    required this.child,
    required this.onTap,
    this.focusNode,
    this.tooltip = true,
    required this.order,
  });
  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final bool tooltip;
  final double order;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      focusNode: focusNode,
      onPressed: onTap,
      style: paymentControlStyle(
        context,
        padding: EdgeInsets.zero,
        minHeight: 44,
      ),
      child: ExcludeSemantics(
        child: Opacity(opacity: onTap == null ? 0.46 : 1, child: child),
      ),
    );
    return FocusTraversalOrder(
      order: NumericFocusOrder(order),
      child: MergeSemantics(
        child: Semantics(
          label: label,
          child: tooltip
              ? Tooltip(
                  message: label,
                  excludeFromSemantics: true,
                  child: button,
                )
              : button,
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.data,
    required this.current,
    required this.preferences,
    required this.limitFocus,
    required this.onLimit,
    required this.retry,
  });
  final MonthExpenses? data;
  final bool current;
  final LedgerPreferences preferences;
  final FocusNode limitFocus;
  final VoidCallback? onLimit;
  final VoidCallback? retry;

  double _textWidth(BuildContext context, String text, TextStyle style) {
    return TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    );
  }

  /// The trailing group's segments: a saved limit's compact text (plus its
  /// status), or the small muted unset action. [iconWidth] is the trailing
  /// chevron of the unset action, 0 when there is none.
  ({
    List<({String text, TextStyle style})> segments,
    double iconWidth,
    double spacing,
  })
  _limitSegments(
    BuildContext context, {
    required String? trailing,
    required String? status,
    required bool showUnsetAction,
  }) {
    final colors = HaloColors.of(context);
    final noteStyle = HaloTypography.summaryNote(colors);
    if (trailing != null) {
      return (
        segments: [
          (
            text: trailing,
            style: noteStyle.copyWith(
              fontFeatures: HaloTypography.tabularFigures,
            ),
          ),
          if (status != null) ...[
            (text: '·', style: noteStyle),
            (
              text: status,
              style: noteStyle.copyWith(fontWeight: const FontWeight(600)),
            ),
          ],
        ],
        iconWidth: 0,
        spacing: 4,
      );
    }
    if (showUnsetAction) {
      return (
        segments: [(text: context.l10n.monthLimit, style: noteStyle)],
        iconWidth: 14,
        spacing: 2,
      );
    }
    return (segments: const [], iconWidth: 0, spacing: 0);
  }

  /// The trailing group, end-aligned so it stays at the right edge when it
  /// wraps onto a line of its own.
  Widget _limitGroup(
    BuildContext context, {
    required String? trailing,
    required String? status,
    required bool showUnsetAction,
  }) {
    final colors = HaloColors.of(context);
    final (:segments, :iconWidth, :spacing) = _limitSegments(
      context,
      trailing: trailing,
      status: status,
      showUnsetAction: showUnsetAction,
    );
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: spacing,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final segment in segments)
          Text(segment.text, style: segment.style),
        if (iconWidth > 0)
          ExcludeSemantics(
            child: Icon(
              Icons.chevron_right_rounded,
              size: iconWidth,
              color: colors.muted,
            ),
          ),
      ],
    );
  }

  /// Inclusion note with the compact limit trailing on the same line when
  /// it fits; when it does not, the trailing drops below the note, still
  /// right-aligned under the amounts. Without a limit this is a small
  /// muted action; the whole summary is the button (see [build]), so this
  /// needs no target of its own.
  Widget _noteLine(
    BuildContext context, {
    required String note,
    required String? trailing,
    required String? status,
    required bool showUnsetAction,
  }) {
    final colors = HaloColors.of(context);
    final noteStyle = HaloTypography.summaryNote(colors);
    final noteText = Text(note, style: noteStyle);
    if (trailing == null && !showUnsetAction) return noteText;
    final group = _limitGroup(
      context,
      trailing: trailing,
      status: status,
      showUnsetAction: showUnsetAction,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final (:segments, :iconWidth, :spacing) = _limitSegments(
          context,
          trailing: trailing,
          status: status,
          showUnsetAction: showUnsetAction,
        );
        var groupWidth = iconWidth;
        for (final segment in segments) {
          groupWidth += _textWidth(context, segment.text, segment.style);
        }
        final itemCount = segments.length + (iconWidth > 0 ? 1 : 0);
        if (itemCount > 1) groupWidth += spacing * (itemCount - 1);
        final fits =
            !constraints.hasBoundedWidth ||
            _textWidth(context, note, noteStyle) + 8 + groupWidth <=
                constraints.maxWidth;
        if (fits) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [noteText, group],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            noteText,
            const SizedBox(height: 2),
            Align(alignment: Alignment.centerRight, child: group),
          ],
        );
      },
    );
  }

  Widget _amountRow(
    BuildContext context,
    String label,
    String? amount, {
    String? semanticsLabel,
  }) {
    final colors = HaloColors.of(context);
    final compact = MediaQuery.sizeOf(context).width <= 365;
    var style = HaloTypography.monthTotal(context, colors);
    if (amount != null && amount.length > 9) {
      style = style.copyWith(fontSize: compact ? 21 : 24);
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(
          label,
          semanticsLabel: semanticsLabel,
          style: TextStyle(
            fontSize: 16,
            fontWeight: const FontWeight(655),
            color: colors.ink,
            letterSpacing: -.24,
          ),
        ),
        if (amount == null)
          Text(context.l10n.loading, style: HaloTypography.summaryNote(colors))
        else
          ShelfAmount(text: amount, style: style),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final compact = MediaQuery.sizeOf(context).width <= 365;
    final strings = context.l10n;
    final include = preferences.includePreorders;
    final split = preferences.splitTotal
        ? data?.splitCents(includePreorders: include)
        : null;
    final note = include
        ? strings.preordersIncluded
        : strings.preordersExcluded;
    // The compact limit trailing reads under the amount it compares with:
    // the monthly total, or the to-date row in split mode. When that
    // displayed amount is not the eligible spend (to date, excluding
    // preorders), name the eligible figure instead of implying it.
    String? limitTrailing;
    String? limitStatus;
    String? buttonLabel;
    final month = data;
    if (month != null) {
      final eligible = month.splitCents(includePreorders: false).toDateCents;
      final limitCents = month.limitCents;
      String? status;
      if (limitCents != null) {
        final limit = BigInt.from(limitCents);
        final displayedSplit = split;
        final relevant = displayedSplit != null
            ? displayedSplit.toDateCents
            : month.totalCents(includePreorders: include);
        limitTrailing = relevant == eligible
            ? '/ ${context.money(limit, compact: true)}'
            : '${strings.toDate} · ${context.money(eligible, compact: true)} / '
                  '${context.money(limit, compact: true)}';
        if (eligible >= limit) {
          status = eligible == limit
              ? strings.limitReached
              : strings.limitExceeded;
        }
      }
      limitStatus = status;
      final displayed = <String>[
        if (split != null) ...[
          '${current ? '${strings.toDate} · ${strings.currentMonth}' : strings.toDate} '
              '${context.money(split.toDateCents)}',
          '${strings.upcoming} ${context.money(split.expectedCents)}',
        ] else
          '${current ? strings.currentMonthTotal : strings.monthlyTotal} '
              '${context.money(month.totalCents(includePreorders: include))}',
      ];
      buttonLabel = [
        ...displayed,
        note,
        [
          strings.monthLimit,
          if (limitCents != null)
            '${strings.limitScope} : ${context.money(eligible)} / ${context.money(BigInt.from(limitCents))}',
          ?status,
        ].join(' · '),
      ].join(' · ');
    }
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (retry != null) ...[
          Text(strings.expensesLoadError),
          HaloTextButton(label: strings.retry, onPressed: retry),
        ] else if (split != null) ...[
          MergeSemantics(
            child: _amountRow(
              context,
              strings.toDate,
              context.money(split.toDateCents),
              semanticsLabel: current
                  ? '${strings.toDate} · ${strings.currentMonth}'
                  : null,
            ),
          ),
          // The limit compares with the to-date amount, so its trailing
          // sits immediately beneath it; the inclusion note stays last.
          if (limitTrailing != null) ...[
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.centerRight,
              child: _limitGroup(
                context,
                trailing: limitTrailing,
                status: limitStatus,
                showUnsetAction: false,
              ),
            ),
          ],
          const SizedBox(height: 4),
          MergeSemantics(
            child: _amountRow(
              context,
              strings.upcoming,
              context.money(split.expectedCents),
            ),
          ),
          const SizedBox(height: 3),
          _noteLine(
            context,
            note: note,
            trailing: null,
            status: null,
            showUnsetAction: onLimit != null && limitTrailing == null,
          ),
        ] else if (preferences.splitTotal) ...[
          _amountRow(context, strings.monthlyTotal, null),
        ] else ...[
          _amountRow(
            context,
            strings.monthlyTotal,
            data == null
                ? null
                : context.money(data!.totalCents(includePreorders: include)),
            semanticsLabel: current ? strings.currentMonthTotal : null,
          ),
          if (data != null) ...[
            const SizedBox(height: 3),
            _noteLine(
              context,
              note: note,
              trailing: limitTrailing,
              status: limitStatus,
              showUnsetAction: onLimit != null,
            ),
          ],
        ],
      ],
    );
    // The amounts themselves are the month-limit button: its target is the
    // summary the user is already reading, at least 44 dp tall, and its
    // spoken label carries the amounts, inclusion note, limit scope with
    // both full amounts, and any reached/exceeded status together.
    final body = month != null && onLimit != null
        ? MergeSemantics(
            child: Semantics(
              label: buttonLabel,
              child: TextButton(
                focusNode: limitFocus,
                onPressed: onLimit,
                style: paymentControlStyle(
                  context,
                  padding: EdgeInsets.zero,
                  minHeight: 44,
                  foreground: colors.ink,
                ),
                child: ExcludeSemantics(child: content),
              ),
            ),
          )
        : content;
    return Container(
      padding: EdgeInsets.fromLTRB(
        _gutter(context),
        compact ? 13 : 16,
        _gutter(context),
        compact ? 13 : 18,
      ),
      decoration: BoxDecoration(
        color: colors.summaryBase,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(24),
          bottom: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(color: colors.plank, offset: const Offset(0, -1)),
        ],
      ),
      child: body,
    );
  }
}
