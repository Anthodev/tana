import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.includePreorders,
    required this.onCommit,
  });

  final bool includePreorders;
  final Future<void> Function(bool include) onCommit;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late bool _includePreorders = widget.includePreorders;
  bool _saving = false;
  bool _failed = false;
  bool _showSwitchFocus = false;
  final FocusNode _titleFocus = FocusNode(
    debugLabel: 'settings-title',
    skipTraversal: true,
  );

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
    super.dispose();
  }

  void _back() {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    Navigator.of(context).pop<void>();
  }

  Future<void> _toggle() async {
    if (_saving || ModalRoute.of(context)?.isCurrent != true) return;
    final include = !_includePreorders;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onCommit(include);
      if (mounted) {
        setState(() {
          _includePreorders = include;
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
              HaloPanel(
                padding: const EdgeInsets.all(16),
                child: _buildSwitch(context, colors),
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
