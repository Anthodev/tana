part of 'payments_home.dart';

typedef _OpenDay = void Function(List<LedgerExpense> entries, FocusNode opener);

class _Calendar extends StatefulWidget {
  const _Calendar({
    required this.month,
    required this.today,
    required this.data,
    required this.include,
    required this.expanded,
    required this.turn,
    required this.placed,
    required this.onStep,
    required this.onOpen,
    required this.onFold,
  });

  final DateTime month;
  final int? today;
  final MonthExpenses? data;
  final bool include;
  final bool expanded;
  final int turn;
  final int? placed;
  final ValueChanged<int> onStep;
  final _OpenDay onOpen;
  final VoidCallback? onFold;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  final _fold = GlobalKey();
  int? _pointer;
  Offset? _start;

  void _toggle() {
    widget.onFold!();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fold = _fold.currentContext?.findRenderObject();
      if (fold == null) return;
      // Reveal the nearest edge above the fixed fade, inside Home's SafeArea.
      fold.showOnScreen(
        rect: const EdgeInsets.only(bottom: _fabFadeHeight)
            .inflateRect(fold.paintBounds),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final month = widget.month;
    final days = DateTime.utc(month.year, month.month + 1, 0).day;
    final offset = DateTime.utc(month.year, month.month).weekday - 1;
    final entries = <int, List<LedgerExpense>>{};
    final data = widget.data;
    if (data != null) {
      for (final entry in [...data.expenses, ...data.preorders]) {
        (entries[entry.date.day] ??= []).add(entry);
      }
      // Preorders and one-offs share the payments table. Restore its save
      // order on ties; recurring series follow, as in PaymentStore.readMonth.
      for (final day in entries.values) {
        day.sort((a, b) {
          if (a is Payment && b is RecurringOccurrence) return -1;
          if (a is RecurringOccurrence && b is Payment) return 1;
          return a.id.compareTo(b.id);
        });
      }
    }
    final anchor =
        widget.today ?? (entries.isEmpty ? 1 : entries.keys.reduce(math.min));
    final active = (offset + anchor - 1) ~/ 7;
    final strings = context.l10n;
    final weekday = DateFormat(
      'EEE',
      Localizations.localeOf(context).toString(),
    );
    final compact = MediaQuery.sizeOf(context).width <= 365;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Column(
      children: [
        // Observe the full displacement without claiming the gesture arena:
        // native vertical scrolling wins, and a second finger cancels the turn.
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            if (_pointer != null) {
              _start = null;
              return;
            }
            _pointer = event.pointer;
            _start = event.position;
          },
          onPointerCancel: (_) {
            _pointer = null;
            _start = null;
          },
          onPointerUp: (event) {
            if (event.pointer != _pointer) return;
            _pointer = null;
            final start = _start;
            _start = null;
            if (start == null) return;
            final delta = event.position - start;
            if (delta.dx.abs() > 55 && delta.dx.abs() > 2 * delta.dy.abs()) {
              widget.onStep(delta.dx < 0 ? 1 : -1);
            }
          },
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: strings.dailyTotal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 394),
              child: Column(
                children: [
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        // 1 January 2024 was a Monday.
                        for (var day = 1; day <= 7; day++)
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                weekday
                                    .format(DateTime.utc(2024, 1, day))
                                    .replaceFirst('.', ''),
                                style: TextStyle(
                                  color: colors.day,
                                  fontSize: 12,
                                  fontWeight: const FontWeight(610),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 3),
                  for (var week = 0; week * 7 < days + offset; week++)
                    if (widget.expanded || week == active)
                      _Arrival(
                        key: ValueKey((month, week)),
                        enabled: !reduced && widget.turn != 0,
                        from: Offset(widget.turn * 20.0, 0),
                        delay: widget.expanded ? 28 * week : 0,
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: compact ? 2 : 5,
                            bottom: 5,
                          ),
                          child: CustomPaint(
                            painter: _BoardPainter(colors),
                            child: Row(
                              children: [
                                for (
                                  var index = week * 7;
                                  index < week * 7 + 7;
                                  index++
                                )
                                  Expanded(
                                    child: _day(
                                      index - offset + 1,
                                      days,
                                      entries,
                                      colors,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  const SizedBox(height: 1),
                ],
              ),
            ),
          ),
        ),
        Semantics(
          key: _fold,
          expanded: widget.expanded,
          child: TextButton(
            onPressed: widget.onFold == null ? null : _toggle,
            style: paymentControlStyle(
              context,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minHeight: 44,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.expanded
                        ? strings.collapseMonth
                        : strings.showFullMonth,
                    style: const TextStyle(fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 5),
                Icon(
                  widget.expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 17,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 2),
      ],
    );
  }

  Widget _day(
    int day,
    int days,
    Map<int, List<LedgerExpense>> entries,
    HaloColors colors,
  ) {
    if (day < 1 || day > days) return const SizedBox.shrink();
    final today = day == widget.today;
    final items = entries[day];
    final plain = Text(
      '$day',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 15,
        height: 1.2,
        color: today ? colors.ink : colors.day,
        fontWeight: FontWeight(today ? 780 : 520),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        if (items == null)
          SizedBox(
            height: 44,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  hint: today ? context.l10n.today : null,
                  child: plain,
                ),
              ),
            ),
          )
        else
          _ShelfAction(
            label: _dayLabel(context, items, widget.include),
            hint: today ? context.l10n.today : null,
            lift: true,
            onTap: (opener) => widget.onOpen(items, opener),
            child: _Arrival(
              key: ObjectKey(items.first),
              enabled:
                  widget.placed == day &&
                  !MediaQuery.disableAnimationsOf(context),
              from: const Offset(0, -12),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(44, 44),
                    painter: _ObjectPainter(_typeOf(items.first), day),
                  ),
                  if (items.length > 1)
                    Positioned(
                      right: 0,
                      top: -5,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          maxWidth: 44,
                        ),
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: colors.ink,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${items.length}',
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.2,
                              fontWeight: const FontWeight(650),
                              color: colors.paper,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (today)
          Positioned(
            bottom: -4,
            child: IgnorePointer(
              child: Container(
                key: const ValueKey('shelf-today'),
                width: 19,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.lacquer,
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: [BoxShadow(color: colors.plank, spreadRadius: 2)],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

String _dayLabel(
  BuildContext context,
  List<LedgerExpense> entries,
  bool include,
) {
  final strings = context.l10n;
  final locale = Localizations.localeOf(context);
  final names = entries
      .map((e) => strings.dayEntryLabel(_typeOf(e).label(strings), e.name))
      .join(', ');
  final counted = entries.where((e) => include || !_preorder(e));
  final amount = counted.isEmpty
      ? strings.excludedFromTotal
      : formatPaymentAmount(
          counted.fold(
            BigInt.zero,
            (sum, e) => sum + BigInt.from(e.amountCents),
          ),
          locale,
        );
  return strings.dayLabel(
    formatPaymentLongDate(entries.first.date, locale),
    names,
    amount,
  );
}

class _Arrival extends StatelessWidget {
  const _Arrival({
    super.key,
    required this.enabled,
    required this.from,
    required this.child,
    this.delay = 0,
  });
  final bool enabled;
  final Offset from;
  final int delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final duration = 320 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: duration),
      curve: Interval(
        delay / duration,
        1,
        curve: from.dy == 0 ? const Cubic(.16, 1, .3, 1) : Curves.easeOut,
      ),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: from * (1 - t), child: child),
      ),
      child: child,
    );
  }
}
