part of 'payments_home.dart';

bool _preorder(LedgerExpense entry) => entry is Payment && entry.isPreorder;

enum _EntrySection { preorders, expenses }

enum _EntryType {
  preorder,
  subscription,
  payment;

  String label(AppLocalizations strings) => switch (this) {
    preorder => strings.preorder,
    subscription => strings.subscription,
    payment => strings.payment,
  };
}

_EntryType _typeOf(LedgerExpense entry) => switch (entry) {
  Payment(isPreorder: true) => _EntryType.preorder,
  RecurringOccurrence(
    charge: RecurringCharge(kind: RecurringKind.subscription),
  ) =>
    _EntryType.subscription,
  _ => _EntryType.payment,
};

String _entryLabel(LedgerExpense entry, AppLocalizations strings) =>
    switch (entry) {
      InstallmentOccurrence(:final due, :final purchase) =>
        strings.installmentNumber(due.number, purchase.schedule.count),
      _ => _typeOf(entry).label(strings),
    };

typedef _OpenEntry = void Function(LedgerExpense entry, FocusNode opener);

// A committed change temporarily unmounts the list during the month read.
// Match the rebuilt row by table and id, not its old index or label.
typedef _RowReturn = ({Key key, GlobalKey anchor, double offset});

Key _entryKey(LedgerExpense entry) => ValueKey(
  _preorder(entry)
      ? 'preorder:${entry.id}'
      : '${entry.runtimeType}:${entry.id}',
);

class _DayPage extends StatelessWidget {
  const _DayPage({
    required this.entries,
    required this.store,
    required this.onOpen,
  });
  final List<LedgerExpense> entries;
  final PaymentStore store;
  final _OpenEntry onOpen;

  @override
  Widget build(BuildContext context) {
    final gutter = _gutter(context);
    return HaloScaffold(
      child: ExpenseIconScope(
        store: store,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HaloPageHeader(onBack: () => Navigator.of(context).maybePop()),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Focus(
                        autofocus: true,
                        skipTraversal: true,
                        child: Semantics(
                          header: true,
                          headingLevel: 1,
                          child: HaloScreenTitle(
                            text: formatPaymentLongDate(
                              entries.first.date,
                              Localizations.localeOf(context),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _Entries(store: store, entries: entries, onOpen: onOpen),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entries extends StatelessWidget {
  const _Entries({
    required this.store,
    required this.entries,
    required this.onOpen,
    this.section,
    this.rowReturn,
  });

  final PaymentStore store;
  final _EntrySection? section;
  final List<LedgerExpense> entries;
  final _OpenEntry onOpen;
  final _RowReturn? rowReturn;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final restore = rowReturn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (section != null) ...[
          const SizedBox(height: 25),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  headingLevel: 2,
                  child: Text(
                    section == _EntrySection.preorders
                        ? context.l10n.toReceive
                        : context.l10n.expenses,
                    style: TextStyle(
                      fontSize: 20.5,
                      fontWeight: const FontWeight(690),
                      letterSpacing: -.6,
                      height: 1.2,
                      color: colors.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Text(
                entries.length.toString().padLeft(2, '0'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: const FontWeight(550),
                  color: colors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              section == _EntrySection.preorders
                  ? context.l10n.noPreorders
                  : context.l10n.noExpenses,
              style: TextStyle(color: colors.muted, fontSize: 16, height: 1.4),
            ),
          ),
        for (final (index, entry) in entries.indexed) ...[
          if (index > 0)
            ColoredBox(color: colors.line, child: const SizedBox(height: 1)),
          _EntryRow(
            key: _entryKey(entry),
            store: store,
            entry: entry,
            anchor: restore != null && restore.key == _entryKey(entry)
                ? restore.anchor
                : null,
            onOpen: (opener) => onOpen(entry, opener),
          ),
        ],
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    super.key,
    required this.store,
    required this.entry,
    required this.anchor,
    required this.onOpen,
  });

  final PaymentStore store;
  final LedgerExpense entry;
  final Key? anchor;
  final ValueChanged<FocusNode> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final compact = MediaQuery.sizeOf(context).width <= 365;
    final gap = SizedBox(width: compact ? 7 : 10);
    final strings = context.l10n;
    final locale = Localizations.localeOf(context);
    final amount = formatPaymentAmount(BigInt.from(entry.amountCents), locale);
    final date = formatPaymentLongDate(entry.date, locale);
    final kind = _typeOf(entry);
    final pre = kind == _EntryType.preorder;
    final type = _entryLabel(entry, strings);
    final secondary = TextStyle(
      color: colors.muted,
      fontSize: 13,
      fontWeight: const FontWeight(465),
      height: 1.35,
    );
    return _ShelfAction(
      label: pre
          ? strings.preorderEntryLabel(date, entry.name, amount)
          : strings.expenseEntryLabel(date, entry.name, type, amount),
      onTap: onOpen,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ExpenseIcon(store: store, expense: entry),
                ),
              ),
              gap,
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.name,
                          // Beneath the row's focus node, even after a refresh.
                          key: anchor,
                          style: TextStyle(
                            fontSize: compact ? 15 : 15.7,
                            height: 1.3,
                            letterSpacing: -.25,
                            fontWeight: const FontWeight(630),
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (pre)
                          Text(
                            formatPreorderDate(entry.date, locale),
                            style: secondary,
                          )
                        else
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                formatPaymentShortDate(entry.date, locale),
                                style: secondary,
                              ),
                              Text(' · ', style: secondary),
                              Text(type, style: secondary),
                            ],
                          ),
                      ],
                    ),
                    Text(
                      amount,
                      style: TextStyle(
                        color: colors.ink,
                        fontSize: compact ? 15 : 16,
                        fontWeight: const FontWeight(650),
                        letterSpacing: -.32,
                        fontFeatures: HaloTypography.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              Icon(Icons.chevron_right_rounded, size: 15, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One action and one spoken label per row, date object or floating button.
class _ShelfAction extends StatefulWidget {
  const _ShelfAction({
    required this.label,
    required this.onTap,
    required this.child,
    this.hint,
    this.lift = false,
    this.circular = false,
  });
  final String label;
  final String? hint;
  final ValueChanged<FocusNode>? onTap;
  final Widget child;
  final bool lift;
  final bool circular;

  @override
  State<_ShelfAction> createState() => _ShelfActionState();
}

class _ShelfActionState extends State<_ShelfAction> {
  final _focus = FocusNode();
  bool _pressed = false;
  bool _hover = false;
  bool _ring = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 180);
    final activate = widget.onTap == null
        ? null
        : () => widget.onTap?.call(_focus);
    final animate = widget.lift || widget.circular;
    final shape = widget.circular ? BoxShape.circle : BoxShape.rectangle;
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      hint: widget.hint,
      onTap: activate,
      enabled: activate != null,
      child: FocusableActionDetector(
        enabled: activate != null,
        focusNode: _focus,
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              activate?.call();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: activate,
            onTapDown: activate == null
                ? null
                : (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: AnimatedContainer(
              duration: duration,
              constraints: const BoxConstraints(minHeight: 44),
              decoration: BoxDecoration(
                color: !animate && (_pressed || _hover)
                    ? colors.wash
                    : Colors.transparent,
                shape: shape,
              ),
              foregroundDecoration: BoxDecoration(
                shape: shape,
                border: Border.all(
                  color: _ring ? colors.focus : Colors.transparent,
                  width: 3,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
              ),
              child: animate
                  ? AnimatedScale(
                      duration: duration,
                      curve: Curves.easeOut,
                      scale: _pressed && !reduce ? 0.92 : 1,
                      child: AnimatedSlide(
                        duration: duration,
                        curve: Curves.easeOut,
                        offset: widget.lift && _hover && !reduce
                            ? const Offset(0, -3 / 44)
                            : Offset.zero,
                        child: widget.child,
                      ),
                    )
                  : widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
