import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/app_language.dart';
import '../l10n/l10n.dart';
import '../payments/currency.dart';
import '../payments/currency_scope.dart';
import '../payments/payment.dart';
import '../payments/payment_page_parts.dart';
import '../payments/spending_limit_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.preferences,
    required this.onCommit,
    required this.themeMode,
    required this.onThemeCommit,
    required this.language,
    required this.onLanguageCommit,
    required this.onOpenSources,
    this.onOpenCurrency,
    this.readAddOnLeft,
    this.onAddOnLeftCommit,
    this.readDefaultLimit,
    this.onDefaultLimitCommit,
  }) : assert((readAddOnLeft == null) == (onAddOnLeftCommit == null)),
       assert((readDefaultLimit == null) == (onDefaultLimitCommit == null));

  final LedgerPreferences preferences;
  final Future<void> Function(LedgerPreferences preferences) onCommit;
  final ValueListenable<ThemeMode> themeMode;
  final Future<void> Function(ThemeMode mode) onThemeCommit;
  final ValueListenable<AppLanguage> language;
  final Future<void> Function(AppLanguage language) onLanguageCommit;
  final Future<void> Function() onOpenSources;
  final Future<void> Function()? onOpenCurrency;
  final Future<bool> Function()? readAddOnLeft;
  final Future<void> Function(bool onLeft)? onAddOnLeftCommit;
  final Future<int?> Function()? readDefaultLimit;
  final Future<void> Function(int?)? onDefaultLimitCommit;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

enum _Preference { theme, position, totalDisplay, language }

enum _TotalMode { include, exclude, split }

class _SettingsPageState extends State<SettingsPage> {
  late LedgerPreferences _preferences = widget.preferences;
  bool? _addOnLeft;
  bool _readFailed = false;
  bool _saving = false;
  _Preference? _failed;
  LedgerCurrency? _currency;
  final _currencyFocus = FocusNode(debugLabel: 'settings-currency');
  int? _defaultLimit;
  bool _loadingLimit = true;
  bool _limitReadFailed = false;
  final FocusNode _limitFocus = FocusNode(debugLabel: 'settings-limit');
  bool _subPageOpen = false;
  final FocusNode _sourcesFocus = FocusNode(debugLabel: 'settings-sources');
  final FocusNode _titleFocus = FocusNode(
    debugLabel: 'settings-title',
    skipTraversal: true,
  );
  final _themeFocus = {
    for (final mode in ThemeMode.values)
      mode: FocusNode(debugLabel: 'settings-theme-${mode.name}'),
  };
  final _positionFocus = {
    true: FocusNode(debugLabel: 'settings-add-left'),
    false: FocusNode(debugLabel: 'settings-add-right'),
  };
  final _languageFocus = {
    for (final language in AppLanguage.values)
      language: FocusNode(debugLabel: 'settings-language-${language.name}'),
  };
  final _totalFocus = {
    for (final mode in _TotalMode.values)
      mode: FocusNode(debugLabel: 'settings-total-${mode.name}'),
  };

  _TotalMode get _totalMode => _preferences.splitTotal
      ? _TotalMode.split
      : _preferences.includePreorders
      ? _TotalMode.include
      : _TotalMode.exclude;

  LedgerPreferences _selection(_TotalMode mode) => switch (mode) {
    _TotalMode.include => defaultLedgerPreferences,
    _TotalMode.exclude => (includePreorders: false, splitTotal: false),
    _TotalMode.split => (
      includePreorders: _preferences.includePreorders,
      splitTotal: true,
    ),
  };

  @override
  void initState() {
    super.initState();
    if (widget.readAddOnLeft != null) _loadPosition();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _titleFocus.requestFocus();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currency = context.ledgerCurrency;
    if (_currency == currency) return;
    _currency = currency;
    if (widget.readDefaultLimit != null) {
      _loadingLimit = true;
      _defaultLimit = null;
      _loadLimit();
    }
  }

  @override
  void dispose() {
    _currencyFocus.dispose();
    _titleFocus.dispose();
    _sourcesFocus.dispose();
    _limitFocus.dispose();
    for (final node in [
      ..._themeFocus.values,
      ..._positionFocus.values,
      ..._languageFocus.values,
      ..._totalFocus.values,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPosition() async {
    if (_readFailed) setState(() => _readFailed = false);
    try {
      final left = await widget.readAddOnLeft!();
      if (mounted) setState(() => _addOnLeft = left);
    } catch (_) {
      if (mounted) setState(() => _readFailed = true);
    }
  }

  void _back() {
    if (_saving || _subPageOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    Navigator.of(context).pop<void>();
  }

  Future<void> _openSubPage(
    FocusNode opener,
    Future<void> Function() open,
  ) async {
    if (_saving || _subPageOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _subPageOpen = true;
    try {
      await open();
    } finally {
      _subPageOpen = false;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        opener.requestFocus();
      }
    }
  }

  Future<void> _savePreference(
    _Preference preference,
    Future<void> Function() commit, {
    VoidCallback? onCommitted,
  }) async {
    if (_saving || _subPageOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    setState(() {
      _saving = true;
      _failed = null;
    });
    try {
      await commit();
      if (mounted) {
        setState(() {
          onCommitted?.call();
          _saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = preference;
        });
      }
    }
  }

  KeyEventResult _guardSegmentKey(FocusNode _, KeyEvent event) {
    if (!_saving) return KeyEventResult.ignored;
    return switch (event.logicalKey) {
      LogicalKeyboardKey.enter ||
      LogicalKeyboardKey.numpadEnter ||
      LogicalKeyboardKey.space ||
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.arrowUp ||
      LogicalKeyboardKey.arrowDown => KeyEventResult.handled,
      _ => KeyEventResult.ignored,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final gutter = MediaQuery.sizeOf(context).width <= 365 ? 16.0 : 20.0;
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: HaloScaffold(
        child: Column(
          children: [
            ColoredBox(
              color: colors.sky,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: gutter),
                child: HaloPageHeader(
                  onBack: _saving ? null : _back,
                  trailingLabel: context.l10n.preferences,
                ),
              ),
            ),
            Expanded(
              // Keep Retour outside the form's reading order as it scrolls.
              child: FocusTraversalGroup(
                child: HaloContent(
                  scrollable: true,
                  padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 36),
                  child: _buildPreferences(colors),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreferences(HaloColors colors) {
    final strings = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Focus(
          focusNode: _titleFocus,
          child: Semantics(
            header: true,
            child: HaloScreenTitle(text: strings.settings),
          ),
        ),
        const SizedBox(height: 24),
        _block(
          colors,
          _Preference.theme,
          ValueListenableBuilder<ThemeMode>(
            valueListenable: widget.themeMode,
            builder: (context, mode, _) => _segment(
              colors,
              _Preference.theme,
              label: strings.theme,
              description: strings.themeDescription,
              options: {
                ThemeMode.system: (
                  strings.system,
                  _themeFocus[ThemeMode.system]!,
                ),
                ThemeMode.light: (strings.light, _themeFocus[ThemeMode.light]!),
                ThemeMode.dark: (strings.dark, _themeFocus[ThemeMode.dark]!),
              },
              value: mode,
              commit: widget.onThemeCommit,
            ),
          ),
        ),
        if (widget.readAddOnLeft != null)
          _block(colors, _Preference.position, _position(colors)),
        _block(colors, _Preference.totalDisplay, _totalDisplay(colors)),
        if (widget.readDefaultLimit != null) _limitButton(colors),
        if (widget.onOpenCurrency != null)
          _lineButton(
            colors,
            strings.currency,
            _currencyFocus,
            widget.onOpenCurrency,
            note: context.ledgerCurrency.code,
          ),
        _lineButton(
          colors,
          strings.sources,
          _sourcesFocus,
          widget.onOpenSources,
        ),
        _block(
          colors,
          _Preference.language,
          ValueListenableBuilder<AppLanguage>(
            valueListenable: widget.language,
            builder: (context, language, _) => _segment<AppLanguage>(
              colors,
              _Preference.language,
              label: strings.language,
              options: {
                AppLanguage.system: (
                  strings.system,
                  _languageFocus[AppLanguage.system]!,
                ),
                AppLanguage.fr: (
                  strings.french,
                  _languageFocus[AppLanguage.fr]!,
                ),
                AppLanguage.en: (
                  strings.english,
                  _languageFocus[AppLanguage.en]!,
                ),
              },
              value: language,
              commit: widget.onLanguageCommit,
            ),
          ),
        ),
      ],
    );
  }

  Widget _block(HaloColors colors, _Preference preference, Widget child) {
    return Container(
      padding: EdgeInsets.only(
        top: preference == _Preference.theme ? 0 : 20,
        bottom: 20,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (_failed == preference)
            _error(colors, context.l10n.preferenceSaveError),
        ],
      ),
    );
  }

  Widget _error(HaloColors colors, String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: HaloTypography.summaryNote(colors)
              .copyWith(color: colors.error),
        ),
      ),
    );
  }

  Future<void> _loadLimit() async {
    final currency = _currency;
    if (_limitReadFailed) setState(() => _limitReadFailed = false);
    try {
      final cents = await widget.readDefaultLimit!();
      if (mounted && currency == _currency) {
        setState(() {
          _defaultLimit = cents;
          _loadingLimit = false;
        });
      }
    } catch (_) {
      if (mounted && currency == _currency) {
        setState(() => _limitReadFailed = true);
      }
    }
  }

  Future<void> _editLimit() async {
    final saved = _defaultLimit;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SpendingLimitPage(
          savedCents: saved,
          onCommit: (cents) async {
            await widget.onDefaultLimitCommit!(cents);
            if (mounted) setState(() => _defaultLimit = cents);
          },
        ),
      ),
    );
  }

  Widget _limitButton(HaloColors colors) {
    final strings = context.l10n;
    if (_limitReadFailed) {
      return Column(
        children: [
          _error(colors, strings.limitLoadError),
          HaloTextButton(label: strings.retry, onPressed: _loadLimit),
        ],
      );
    }
    final saved = _defaultLimit;
    return _lineButton(
      colors,
      strings.defaultLimit,
      _limitFocus,
      _loadingLimit ? null : _editLimit,
      note: _loadingLimit
          ? strings.loading
          : saved == null
          ? strings.noLimit
          : context.money(BigInt.from(saved)),
    );
  }

  Widget _lineButton(
    HaloColors colors,
    String label,
    FocusNode focus,
    Future<void> Function()? open, {
    String? note,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: OutlinedButton(
        focusNode: focus,
        onPressed: _saving || open == null
            ? null
            : () => _openSubPage(focus, open),
        style:
            paymentControlStyle(
              context,
              padding: const EdgeInsets.symmetric(vertical: 9),
              minHeight: 64,
            ).copyWith(
              shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
            ),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(label, style: HaloTypography.fieldLabel(colors)),
                  if (note != null)
                    Text(
                      note,
                      style: HaloTypography.summaryNote(
                        colors,
                      ).copyWith(fontFeatures: HaloTypography.tabularFigures),
                    ),
                ],
              ),
            ),
            ExcludeSemantics(
              child: Icon(
                Icons.chevron_right_rounded,
                color: colors.muted,
                size: 17,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legend(HaloColors colors, String text) {
    return Text(
      text,
      style: TextStyle(
        color: colors.ink,
        fontSize: 16,
        fontWeight: const FontWeight(650),
      ),
    );
  }

  Widget _position(HaloColors colors) {
    final strings = context.l10n;
    final label = strings.addButtonPosition;
    final left = _addOnLeft;
    if (left != null) {
      return _segment(
        colors,
        _Preference.position,
        label: label,
        options: {
          true: (strings.left, _positionFocus[true]!),
          false: (strings.right, _positionFocus[false]!),
        },
        value: left,
        commit: widget.onAddOnLeftCommit!,
        onCommitted: (value) => _addOnLeft = value,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _legend(colors, label),
        if (_readFailed) ...[
          _error(colors, strings.addPositionLoadError),
          HaloTextButton(
            label: strings.retry,
            onPressed: () {
              if (_readFailed) _loadPosition();
            },
          ),
        ] else
          SizedBox(
            height: 61,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                strings.loading,
                style: HaloTypography.summaryNote(colors),
              ),
            ),
          ),
      ],
    );
  }

  Widget _totalDisplay(HaloColors colors) {
    final strings = context.l10n;
    final split = _totalMode == _TotalMode.split;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _segment<_TotalMode>(
          colors,
          _Preference.totalDisplay,
          label: strings.totalDisplay,
          description: strings.includePreordersHelp,
          options: {
            _TotalMode.include: (
              strings.withPreorders,
              _totalFocus[_TotalMode.include]!,
            ),
            _TotalMode.exclude: (
              strings.withoutPreorders,
              _totalFocus[_TotalMode.exclude]!,
            ),
            _TotalMode.split: (
              strings.splitByDate,
              _totalFocus[_TotalMode.split]!,
            ),
          },
          value: _totalMode,
          commit: (mode) => widget.onCommit(_selection(mode)),
          onCommitted: (mode) => _preferences = _selection(mode),
        ),
        if (split) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              _preferences.includePreorders
                  ? strings.preordersIncluded
                  : strings.preordersExcluded,
              style: HaloTypography.summaryNote(colors),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            strings.splitRuleHelp,
            style: HaloTypography.summaryNote(colors),
          ),
        ],
      ],
    );
  }

  Widget _segment<T extends Object>(
    HaloColors colors,
    _Preference preference, {
    required String label,
    String? description,
    required Map<T, (String, FocusNode)> options,
    required T value,
    required Future<void> Function(T) commit,
    ValueChanged<T>? onCommitted,
  }) {
    void focusIfActive(T choice) {
      if (options.values.any((option) => option.$2.hasPrimaryFocus)) {
        options[choice]!.$2.requestFocus();
      }
    }

    void select(T? choice) {
      if (choice == null || choice == value) return;
      _savePreference(preference, () async {
        final deferred =
            preference == _Preference.language ||
            preference == _Preference.totalDisplay;
        if (deferred) {
          // RadioGroup requests focus on the arrow target after onChanged.
          // Keep the committed choice as the only Tab stop until saved.
          scheduleMicrotask(() {
            if (mounted && _saving) focusIfActive(value);
          });
        } else {
          focusIfActive(choice);
        }
        try {
          await commit(choice);
          if (mounted && deferred) focusIfActive(choice);
        } catch (_) {
          if (mounted) focusIfActive(value);
          rethrow;
        }
      }, onCommitted: () => onCommitted?.call(choice));
    }

    const radius = BorderRadius.all(Radius.circular(10));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: _legend(colors, label)),
        if (description != null) ...[
          const SizedBox(height: 5),
          Text(
            description,
            style: TextStyle(color: colors.muted, fontSize: 14),
          ),
        ],
        const SizedBox(height: 9),
        RadioGroup<T>(
          groupValue: value,
          onChanged: select,
          child: Focus(
            canRequestFocus: false,
            includeSemantics: false,
            onKeyEvent: _guardSegmentKey,
            child: Semantics(
              label: label,
              child: AbsorbPointer(
                absorbing: _saving,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.shade,
                    borderRadius: radius,
                  ),
                  padding: const EdgeInsets.all(2),
                  child: _choices(
                    colors,
                    options,
                    stacked: preference == _Preference.totalDisplay,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _choices<T extends Object>(
    HaloColors colors,
    Map<T, (String, FocusNode)> options, {
    required bool stacked,
  }) {
    final fontSize = MediaQuery.sizeOf(context).width <= 365 ? 13.0 : 14.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final registry = RadioGroup.maybeOf<T>(context);
        final choices = [
          for (final entry in options.entries)
            RawRadio<T>(
              value: entry.key,
              focusNode: entry.value.$2,
              groupRegistry: registry,
              toggleable: false,
              autofocus: false,
              enabled: true,
              mouseCursor: const WidgetStatePropertyAll<MouseCursor>(
                SystemMouseCursors.click,
              ),
              builder: (context, state) =>
                  _choice(colors, entry.value.$1, fontSize, state.states),
            ),
        ];
        // Stack rather than splitting words at large text scales.
        if (stacked ||
            constraints.maxWidth / choices.length <
                MediaQuery.textScalerOf(context).scale(fontSize) * 4.5) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: choices,
          );
        }
        return Row(
          children: [for (final choice in choices) Expanded(child: choice)],
        );
      },
    );
  }

  Widget _choice(
    HaloColors colors,
    String label,
    double fontSize,
    Set<WidgetState> states,
  ) {
    const radius = BorderRadius.all(Radius.circular(10));
    final selected = states.contains(WidgetState.selected);
    final active =
        states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.pressed);
    return Container(
      // The target extends 2 dp beyond the fill, leaving a gap for the ring.
      padding: const EdgeInsets.all(2),
      foregroundDecoration: states.contains(WidgetState.focused)
          ? BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: colors.focus,
                width: 3,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            )
          : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected
              ? colors.accent
              : active
              ? colors.wash
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        alignment: Alignment.center,
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected
                ? colors.onAccent
                : active
                ? colors.ink
                : colors.muted,
            fontSize: fontSize,
            fontWeight: selected
                ? const FontWeight(680)
                : const FontWeight(550),
          ),
        ),
      ),
    );
  }
}
