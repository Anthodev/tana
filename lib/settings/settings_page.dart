import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/app_language.dart';
import '../l10n/l10n.dart';
import '../payments/payment_page_parts.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.includePreorders,
    required this.onCommit,
    required this.themeMode,
    required this.onThemeCommit,
    required this.language,
    required this.onLanguageCommit,
    required this.onOpenSources,
    this.readAddOnLeft,
    this.onAddOnLeftCommit,
  }) : assert((readAddOnLeft == null) == (onAddOnLeftCommit == null));

  final bool includePreorders;
  final Future<void> Function(bool include) onCommit;
  final ValueListenable<ThemeMode> themeMode;
  final Future<void> Function(ThemeMode mode) onThemeCommit;
  final ValueListenable<AppLanguage> language;
  final Future<void> Function(AppLanguage language) onLanguageCommit;
  final Future<void> Function() onOpenSources;
  final Future<bool> Function()? readAddOnLeft;
  final Future<void> Function(bool onLeft)? onAddOnLeftCommit;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

enum _Preference { theme, position, preorders, language }

class _SettingsPageState extends State<SettingsPage> {
  late bool _includePreorders = widget.includePreorders;
  bool? _addOnLeft;
  bool _readFailed = false;
  bool _saving = false;
  _Preference? _failed;
  bool _showSwitchFocus = false;
  bool _sourcesOpen = false;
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
  void dispose() {
    _titleFocus.dispose();
    _sourcesFocus.dispose();
    for (final node in [
      ..._themeFocus.values,
      ..._positionFocus.values,
      ..._languageFocus.values,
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
    if (_saving || _sourcesOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    Navigator.of(context).pop<void>();
  }

  Future<void> _openSources() async {
    if (_saving || _sourcesOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _sourcesOpen = true;
    try {
      await widget.onOpenSources();
    } finally {
      _sourcesOpen = false;
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _sourcesFocus.requestFocus();
      }
    }
  }

  Future<void> _toggle() {
    final include = !_includePreorders;
    return _savePreference(
      _Preference.preorders,
      () => widget.onCommit(include),
      onCommitted: () => _includePreorders = include,
    );
  }

  Future<void> _savePreference(
    _Preference preference,
    Future<void> Function() commit, {
    VoidCallback? onCommitted,
  }) async {
    if (_saving || _sourcesOpen || ModalRoute.of(context)?.isCurrent != true) {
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
                  child: _preferences(colors),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _preferences(HaloColors colors) {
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
        _block(colors, _Preference.preorders, _buildSwitch(context, colors)),
        _sourcesButton(colors),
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

  Widget _sourcesButton(HaloColors colors) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: OutlinedButton(
        focusNode: _sourcesFocus,
        onPressed: _saving ? null : _openSources,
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
              child: Text(
                context.l10n.sources,
                style: HaloTypography.fieldLabel(colors),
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
        final deferred = preference == _Preference.language;
        if (deferred) {
          // RadioGroup requests focus on the arrow target after onChanged.
          // Keep the committed language as the only Tab stop until saved.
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
                  child: _choices(colors, options),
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
    Map<T, (String, FocusNode)> options,
  ) {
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
        if (constraints.maxWidth / choices.length <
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

  Widget _buildSwitch(BuildContext context, HaloColors colors) {
    final label = context.l10n.includePreorders;
    final help = context.l10n.includePreordersHelp;
    final onToggle = _saving ? null : _toggle;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Semantics(
      container: true,
      label: label,
      hint: help,
      toggled: _includePreorders,
      enabled: !_saving,
      onTap: onToggle,
      child: FocusableActionDetector(
        mouseCursor: _saving
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onToggle?.call();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) =>
            setState(() => _showSwitchFocus = value),
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              foregroundDecoration: _showSwitchFocus
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: colors.focus, width: 3),
                    )
                  : null,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          label,
                          style: TextStyle(
                            color: colors.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          help,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: duration,
                    width: 50,
                    height: 28,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: _includePreorders ? colors.accent : colors.muted,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: AnimatedAlign(
                      curve: Curves.easeOut,
                      duration: duration,
                      alignment: _includePreorders
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _includePreorders
                              ? colors.onAccent
                              : colors.paper,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 20),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
