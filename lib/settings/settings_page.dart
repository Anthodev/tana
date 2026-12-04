import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../payments/payment_page_parts.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.includePreorders,
    required this.onCommit,
    required this.themeMode,
    required this.onThemeCommit,
    required this.onOpenSources,
  });

  final bool includePreorders;
  final Future<void> Function(bool include) onCommit;
  final ValueListenable<ThemeMode> themeMode;
  final Future<void> Function(ThemeMode mode) onThemeCommit;
  final Future<void> Function() onOpenSources;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late bool _includePreorders = widget.includePreorders;
  bool _saving = false;
  bool _failed = false;
  bool _showSwitchFocus = false;
  bool _sourcesOpen = false;
  final FocusNode _sourcesFocus = FocusNode(debugLabel: 'settings-sources');
  final FocusNode _titleFocus = FocusNode(
    debugLabel: 'settings-title',
    skipTraversal: true,
  );
  final List<FocusNode> _themeFocusNodes = [
    for (final mode in ThemeMode.values)
      FocusNode(debugLabel: 'settings-theme-${mode.name}'),
  ];

  @override
  void initState() {
    super.initState();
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
    for (final node in _themeFocusNodes) {
      node.dispose();
    }
    super.dispose();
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
      () => widget.onCommit(include),
      onCommitted: () => _includePreorders = include,
    );
  }

  Future<void> _selectTheme(ThemeMode? mode) async {
    if (mode == null || mode == widget.themeMode.value) return;
    await _savePreference(() async {
      try {
        _focusThemeChoiceIfFocused(mode);
        await widget.onThemeCommit(mode);
      } catch (_) {
        if (mounted) _focusThemeChoiceIfFocused(widget.themeMode.value);
        rethrow;
      }
    });
  }

  void _focusThemeChoiceIfFocused(ThemeMode mode) {
    if (_themeFocusNodes.any((node) => node.hasPrimaryFocus)) {
      _themeFocusNodes[mode.index].requestFocus();
    }
  }

  Future<void> _savePreference(
    Future<void> Function() commit, {
    VoidCallback? onCommitted,
  }) async {
    if (_saving || _sourcesOpen || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    setState(() {
      _saving = true;
      _failed = false;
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
          _failed = true;
        });
      }
    }
  }

  KeyEventResult _guardThemeKey(FocusNode _, KeyEvent event) {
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
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: HaloScaffold(
        child: HaloContent(
          scrollable: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              HaloPageHeader(onBack: _saving ? null : _back),
              const SizedBox(height: 18),
              const HaloEyebrow(text: 'Préférences'),
              const SizedBox(height: 4),
              Focus(
                focusNode: _titleFocus,
                child: Semantics(
                  header: true,
                  child: Text(
                    'Réglages',
                    style: TextStyle(
                      color: colors.ink,
                      fontSize: (MediaQuery.sizeOf(context).width * 0.07).clamp(
                        29.0,
                        36.0,
                      ),
                      fontWeight: const FontWeight(650),
                      height: 1.1,
                      letterSpacing: -1.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _buildThemePanel(colors),
              const SizedBox(height: 12),
              HaloPanel(
                padding: const EdgeInsets.all(16),
                child: _buildSwitch(context, colors),
              ),
              const SizedBox(height: 12),
              HaloPanel(
                child: OutlinedButton(
                  focusNode: _sourcesFocus,
                  onPressed: _saving ? null : _openSources,
                  style: paymentControlStyle(
                    context,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    minHeight: 44,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Sources',
                          style: HaloTypography.fieldLabel(colors),
                        ),
                      ),
                      ExcludeSemantics(
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: colors.soft,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_failed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Impossible d’enregistrer la préférence.',
                      style: HaloTypography.summaryNote(colors)
                          .copyWith(color: colors.error),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThemePanel(HaloColors colors) {
    return HaloPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: Text(
              'Thème',
              style: TextStyle(
                color: colors.ink,
                fontSize: 15,
                fontWeight: const FontWeight(680),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Suivre le système ou forcer un mode.',
            style: TextStyle(color: colors.soft, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 13),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: widget.themeMode,
            builder: (context, mode, _) => RadioGroup<ThemeMode>(
              groupValue: mode,
              onChanged: _selectTheme,
              child: Focus(
                canRequestFocus: false,
                includeSemantics: false,
                onKeyEvent: _guardThemeKey,
                child: Semantics(
                  label: 'Thème',
                  child: AbsorbPointer(
                    absorbing: _saving,
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.dateFace,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: Builder(
                        builder: (context) {
                          final registry = RadioGroup.maybeOf<ThemeMode>(
                            context,
                          );
                          return Row(
                            spacing: 5,
                            children: <Widget>[
                              for (final choice in ThemeMode.values)
                                Expanded(
                                  child: _buildThemeChoice(
                                    choice,
                                    registry,
                                    colors,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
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

  Widget _buildThemeChoice(
    ThemeMode mode,
    RadioGroupRegistry<ThemeMode>? registry,
    HaloColors colors,
  ) {
    const radius = BorderRadius.all(Radius.circular(11));
    final label = switch (mode) {
      ThemeMode.system => 'Système',
      ThemeMode.light => 'Clair',
      ThemeMode.dark => 'Sombre',
    };
    return RawRadio<ThemeMode>(
      value: mode,
      focusNode: _themeFocusNodes[mode.index],
      groupRegistry: registry,
      toggleable: false,
      autofocus: false,
      enabled: true,
      mouseCursor: const WidgetStatePropertyAll<MouseCursor>(
        SystemMouseCursors.click,
      ),
      builder: (context, state) {
        final states = state.states;
        final selected = states.contains(WidgetState.selected);
        final focused = states.contains(WidgetState.focused);
        return DecoratedBox(
          decoration: selected
              ? BoxDecoration(
                  color: colors.panel,
                  borderRadius: radius,
                  border: const Border(top: BorderSide(color: Colors.white)),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x26253c68),
                      offset: Offset(0, 1),
                      blurRadius: 3,
                    ),
                  ],
                )
              : const BoxDecoration(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            foregroundDecoration: focused
                ? BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: colors.focus, width: 3),
                  )
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            alignment: Alignment.center,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? colors.dateInk : colors.ink,
                fontSize: 13,
                fontWeight: const FontWeight(620),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSwitch(BuildContext context, HaloColors colors) {
    const label = 'Inclure les précommandes dans le total';
    const help = 'Les précommandes restent visibles dans « À recevoir ».';
    final onToggle = _saving ? null : _toggle;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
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
              constraints: const BoxConstraints(minHeight: 44),
              foregroundDecoration: _showSwitchFocus
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: colors.focus, width: 3),
                    )
                  : null,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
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
                            fontSize: 14,
                            fontWeight: const FontWeight(660),
                            letterSpacing: -0.17,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          help,
                          style: TextStyle(
                            color: colors.soft,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedContainer(
                    duration: duration,
                    width: 50,
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: _includePreorders
                          ? (colors.isDark ? colors.flare : colors.dateInk)
                          : colors.dateFace,
                      border: Border.all(
                        color: _includePreorders && colors.isDark
                            ? colors.flare
                            : colors.dateInk,
                      ),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: AnimatedAlign(
                      duration: duration,
                      alignment: _includePreorders
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _includePreorders
                              ? Colors.white
                              : colors.dateInk,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 18),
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
