import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemUiOverlayStyle, TextInputFormatter;
import 'package:material_ui/material_ui.dart';

/// Shelf design tokens from `DESIGN.md` §5.1, resolved from the active
/// brightness.
///
/// The historical field names are retained as aliases for existing
/// callers and now resolve to the nearest Shelf token; new code should
/// prefer the explicit Shelf names (`sky`, `wall`, `shade`, …).
class HaloColors {
  const HaloColors({
    required this.brightness,
    required this.paper,
    required this.ink,
    required this.soft,
    required this.line,
    required this.focus,
    required this.wash,
    required this.accent,
    required this.error,
  });

  final Brightness brightness;
  final Color paper;
  final Color ink;
  final Color soft;
  final Color line;
  final Color focus;
  final Color wash;
  final Color accent;
  final Color error;

  bool get isDark => brightness == Brightness.dark;

  // Explicit Shelf tokens (DESIGN.md §5.1).
  Color get sky => isDark ? const Color(0xff12243a) : const Color(0xffe9f2fc);
  Color get wall => isDark ? const Color(0xff254769) : const Color(0xffb4d2ef);
  Color get shade => isDark ? const Color(0xff21354c) : const Color(0xffe8eff7);
  Color get fieldSurface =>
      isDark ? const Color(0xff192b41) : const Color(0xffffffff);
  Color get onAccent =>
      isDark ? const Color(0xff102a47) : const Color(0xffffffff);
  Color get bound => isDark ? const Color(0xff839fbd) : const Color(0xff657d94);
  Color get rail => isDark ? const Color(0xff405d7b) : const Color(0xffbed1e3);
  Color get plank => isDark ? const Color(0xff94b4d3) : const Color(0xfff9fcff);
  Color get depth => isDark ? const Color(0xff527499) : const Color(0xff789bbd);
  Color get day => isDark ? const Color(0xffd5e7ff) : const Color(0xff254765);
  Color get lacquer =>
      isDark ? const Color(0xffffb36f) : const Color(0xff133756);
  Color get gleam => isDark ? const Color(0xff122c48) : const Color(0xffffb36f);

  /// Shelf aliases for the historical secondary-text and danger fields.
  Color get muted => soft;
  Color get danger => error;

  /// Summary-base surface: `--paper` 81% over `--wall` (DESIGN.md §5.2).
  Color get summaryBase => Color.lerp(wall, paper, 0.81)!;

  static HaloColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  static const HaloColors light = HaloColors(
    brightness: Brightness.light,
    paper: Color(0xfff9fbfe),
    ink: Color(0xff142e49),
    soft: Color(0xff4e647b),
    line: Color(0xffdae3ee),
    focus: Color(0xff8a3520),
    wash: Color(0xffcfdef0),
    accent: Color(0xff164d7b),
    error: Color(0xffac3241),
  );

  static const HaloColors dark = HaloColors(
    brightness: Brightness.dark,
    paper: Color(0xff101d2d),
    ink: Color(0xffecf4ff),
    soft: Color(0xffb0c6df),
    line: Color(0xff273c53),
    focus: Color(0xffffbd75),
    wash: Color(0xff334e6b),
    accent: Color(0xffa4d1ff),
    error: Color(0xffffadb5),
  );

  /// Flat Shelf panel: the `--field` surface, 12 dp radius, no shadow
  /// and no border (DESIGN.md §5.2, §8.1).
  BoxDecoration panelDecoration({BorderRadius? borderRadius}) {
    return BoxDecoration(
      color: fieldSurface,
      borderRadius: borderRadius ?? BorderRadius.circular(12),
    );
  }
}

abstract final class HaloTheme {
  static final ThemeData light = _build(HaloColors.light);
  static final ThemeData dark = _build(HaloColors.dark);

  static ThemeData _build(HaloColors colors) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.accent,
          brightness: colors.brightness,
        ).copyWith(
          primary: colors.accent,
          onPrimary: colors.onAccent,
          secondary: colors.day,
          onSecondary: colors.paper,
          surface: colors.paper,
          onSurface: colors.ink,
          outline: colors.line,
          error: colors.error,
          onError: colors.onAccent,
        );
    final base = colors.isDark
        ? Typography.whiteMountainView
        : Typography.blackMountainView;
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.bound),
    );
    return ThemeData(
      brightness: colors.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.paper,
      canvasColor: colors.paper,
      textTheme: base.apply(bodyColor: colors.ink, displayColor: colors.ink),
      iconTheme: IconThemeData(color: colors.ink),
      focusColor: colors.focus,
      splashColor: colors.accent.withValues(alpha: 0.12),
      highlightColor: colors.accent.withValues(alpha: 0.12),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.accent,
        selectionColor: colors.accent,
        selectionHandleColor: colors.accent,
      ),
      dividerTheme: DividerThemeData(color: colors.line, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.fieldSurface,
        hintStyle: TextStyle(fontSize: 17, color: colors.muted),
        labelStyle: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: colors.ink,
        ),
        errorStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: colors.error,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 13,
        ),
        constraints: const BoxConstraints(minHeight: 54),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.focus, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
      ),
    );
  }
}

/// Shelf type scale from `DESIGN.md` §6 (1 prototype px = 1 dp).
abstract final class HaloTypography {
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static bool _isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= 365;

  static TextStyle wordmark(HaloColors colors) => TextStyle(
    fontSize: 22,
    fontWeight: const FontWeight(760),
    letterSpacing: -0.88,
    color: colors.ink,
  );

  static TextStyle monthTitle(BuildContext context, HaloColors colors) {
    final size = _isCompact(context) ? 23.5 : 28.5;
    return TextStyle(
      fontSize: size,
      fontWeight: const FontWeight(715),
      height: 1.2,
      letterSpacing: size * -0.03,
      color: colors.ink,
    );
  }

  static TextStyle monthTotal(BuildContext context, HaloColors colors) {
    return TextStyle(
      fontSize: _isCompact(context) ? 29 : 33,
      fontWeight: const FontWeight(540),
      height: 1.05,
      fontFeatures: tabularFigures,
      color: colors.ink,
    );
  }

  static TextStyle screenTitle(BuildContext context, HaloColors colors) {
    return TextStyle(
      fontSize: 31,
      fontWeight: const FontWeight(710),
      height: 1.2,
      letterSpacing: -1.24,
      color: colors.ink,
    );
  }

  static TextStyle detailTotal(BuildContext context, HaloColors colors) {
    return TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.w600,
      height: 1.05,
      letterSpacing: -1.12,
      fontFeatures: tabularFigures,
      color: colors.accent,
    );
  }

  static TextStyle eyebrow(HaloColors colors) => TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: colors.muted,
  );

  static TextStyle summaryNote(HaloColors colors) =>
      TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: colors.muted);

  static TextStyle sectionTitle(HaloColors colors) => TextStyle(
    fontSize: 20.5,
    fontWeight: const FontWeight(690),
    letterSpacing: -0.615,
    color: colors.ink,
  );

  static TextStyle counter(HaloColors colors) => TextStyle(
    fontSize: 15,
    fontWeight: const FontWeight(550),
    fontFeatures: tabularFigures,
    color: colors.muted,
  );

  static TextStyle stepLabel(HaloColors colors) =>
      TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: colors.day);

  static TextStyle fieldLabel(HaloColors colors) =>
      TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.ink);
}

/// Flat Shelf background for secondary screens: `--sky` at the top
/// fading to `--paper` at 320 dp (DESIGN.md §5.2). No motif is drawn
/// in front of the content.
class HaloBackground extends StatelessWidget {
  const HaloBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _HaloBackgroundPainter(colors),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _HaloBackgroundPainter extends CustomPainter {
  _HaloBackgroundPainter(this.colors);

  final HaloColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final rect = Offset.zero & size;
    final stop = size.height <= 320 ? 1.0 : 320 / size.height;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[colors.sky, colors.paper],
          stops: <double>[0, stop],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_HaloBackgroundPainter oldDelegate) {
    return oldDelegate.colors != colors;
  }
}

class HaloScaffold extends StatelessWidget {
  const HaloScaffold({
    super.key,
    required this.child,
    this.resizeToAvoidBottomInset = true,
  });

  final Widget child;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final barIcons = colors.isDark ? Brightness.light : Brightness.dark;
    return Scaffold(
      backgroundColor: colors.paper,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: colors.sky,
          statusBarIconBrightness: barIcons,
          systemNavigationBarColor: colors.paper,
          systemNavigationBarIconBrightness: barIcons,
          systemNavigationBarDividerColor: colors.line,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const ExcludeSemantics(child: HaloBackground()),
            SafeArea(child: child),
          ],
        ),
      ),
    );
  }
}

class HaloContent extends StatelessWidget {
  const HaloContent({
    super.key,
    required this.child,
    this.scrollable = false,
    this.padding,
  });

  final Widget child;
  final bool scrollable;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final insets = MediaQuery.paddingOf(context);
    final baseGutter = width <= 365 ? 16.0 : 20.0;
    final leftGutter = baseGutter < insets.left ? insets.left : baseGutter;
    final rightGutter = baseGutter < insets.right ? insets.right : baseGutter;
    final top = insets.top > 12 ? insets.top : 12.0;
    final resolved =
        padding ??
        EdgeInsets.fromLTRB(leftGutter, top, rightGutter, 36 + insets.bottom);
    final content = SizedBox(
      width: double.infinity,
      child: Padding(padding: resolved, child: child),
    );
    if (!scrollable) {
      return content;
    }
    return SingleChildScrollView(child: content);
  }
}

/// Flat Shelf panel (DESIGN.md §5.2): the `--field` surface with a
/// 12 dp radius and no shadow. Callers pass their own padding.
class HaloPanel extends StatelessWidget {
  const HaloPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: colors.panelDecoration(borderRadius: borderRadius),
      child: child,
    );
  }
}

class HaloEyebrow extends StatelessWidget {
  const HaloEyebrow({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: HaloTypography.eyebrow(HaloColors.of(context)));
  }
}

/// Detail and wizard title; wraps instead of truncating.
class HaloScreenTitle extends StatelessWidget {
  const HaloScreenTitle({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return Text(text, style: HaloTypography.screenTitle(context, colors));
  }
}

/// Sticky top bar with Retour on the left and an optional step label.
/// The bar's minimum height is 54 dp (DESIGN.md §7); the flat `--sky`
/// top of the scaffold background shows behind it.
class HaloPageHeader extends StatelessWidget {
  const HaloPageHeader({
    super.key,
    required this.onBack,
    this.trailingLabel,
    this.backLabel = 'Retour',
  });

  final VoidCallback? onBack;
  final String? trailingLabel;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Row(
        children: <Widget>[
          HaloTextButton(
            label: backLabel,
            onPressed: onBack,
            leadingIcon: Icons.arrow_back_rounded,
          ),
          const SizedBox(width: 8),
          if (trailingLabel != null)
            Expanded(
              child: Text(
                trailingLabel!,
                textAlign: TextAlign.right,
                style: HaloTypography.stepLabel(colors),
              ),
            ),
        ],
      ),
    );
  }
}

/// Flat Shelf primary action (DESIGN.md §8.2): `--accent` background,
/// `--on` text, 12 dp radius, minimum height 52 dp. Hover inverts to
/// ink on paper; pressed washes to `--wash` with accent text; a
/// disabled button renders at 46% opacity. There is no gradient, no
/// shadow and no press translation.
class HaloPrimaryButton extends StatefulWidget {
  const HaloPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.pill = false,
    this.expand = false,
    this.focusNode,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final bool pill;
  final bool expand;
  final FocusNode? focusNode;

  @override
  State<HaloPrimaryButton> createState() => _HaloPrimaryButtonState();
}

class _HaloPrimaryButtonState extends State<HaloPrimaryButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final enabled = widget.onPressed != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 100);
    final radius = widget.pill ? 100.0 : 12.0;
    final hovered = _hovered && enabled;
    final pressed = _pressed && enabled;
    final background = hovered ? colors.ink : colors.accent;
    final foreground = hovered
        ? colors.paper
        : pressed && !hovered
        ? colors.accent
        : colors.onAccent;
    final face = pressed && !hovered ? colors.wash : background;

    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: foreground,
      ),
    );
    final body = AnimatedPadding(
      duration: duration,
      padding: EdgeInsets.zero,
      child: AnimatedContainer(
        duration: duration,
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: face,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const <BoxShadow>[],
        ),
        child: Row(
          mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (widget.icon != null) ...<Widget>[
              IconTheme.merge(
                data: IconThemeData(color: foreground),
                child: widget.icon!,
              ),
              const SizedBox(width: 9),
            ],
            Flexible(child: label),
          ],
        ),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: enabled ? widget.onPressed : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) {
                widget.onPressed?.call();
              }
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
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTap: enabled ? widget.onPressed : null,
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius + 3),
                border: Border.all(
                  color: _focused ? colors.focus : Colors.transparent,
                  width: 3,
                ),
              ),
              child: Opacity(opacity: enabled ? 1 : 0.46, child: body),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet Shelf action such as Retour or Réessayer: transparent with
/// accent text; hover moves to ink on `--wash`, pressed keeps accent
/// text on `--wash`, and a disabled button renders at 46% opacity
/// (DESIGN.md §8.2).
class HaloTextButton extends StatefulWidget {
  const HaloTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;

  @override
  State<HaloTextButton> createState() => _HaloTextButtonState();
}

class _HaloTextButtonState extends State<HaloTextButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final enabled = widget.onPressed != null;
    final hovered = _hovered && enabled;
    final pressed = _pressed && enabled;
    final foreground = hovered ? colors.ink : colors.accent;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: enabled ? widget.onPressed : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) {
                widget.onPressed?.call();
              }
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
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTap: enabled ? widget.onPressed : null,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Opacity(
              opacity: enabled ? 1 : 0.46,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                decoration: BoxDecoration(
                  color: hovered || pressed ? colors.wash : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _focused ? colors.focus : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (widget.leadingIcon != null) ...<Widget>[
                      Icon(widget.leadingIcon, size: 20, color: foreground),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shelf form field for the payment wizard (DESIGN.md §6, §8.2): the
/// label turns `--accent` while the field is focused, the input is a
/// `--field` surface with a `--bound` rim, 12 dp radius and a 54 dp
/// minimum height, and the caret and selection use `--accent`.
class HaloTextField extends StatefulWidget {
  const HaloTextField({
    super.key,
    required this.label,
    required this.controller,
    this.focusNode,
    this.hintText,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.autofocus = false,
    this.readOnly = false,
    this.onEditingComplete,
    this.onSubmitted,
    this.inputFormatters,
    this.maxLines = 1,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? hintText;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final bool readOnly;
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  State<HaloTextField> createState() => _HaloTextFieldState();
}

class _HaloTextFieldState extends State<HaloTextField> {
  final FocusNode _internalFocusNode = FocusNode();
  bool _focused = false;

  FocusNode get _effectiveFocusNode => widget.focusNode ?? _internalFocusNode;

  void _handleFocusChange() {
    final focused = _effectiveFocusNode.hasFocus;
    if (_focused != focused) {
      setState(() => _focused = focused);
    }
  }

  @override
  void initState() {
    super.initState();
    _effectiveFocusNode.addListener(_handleFocusChange);
    _focused = _effectiveFocusNode.hasFocus;
  }

  @override
  void didUpdateWidget(HaloTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalFocusNode).removeListener(
        _handleFocusChange,
      );
      _effectiveFocusNode.addListener(_handleFocusChange);
      _focused = _effectiveFocusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _effectiveFocusNode.removeListener(_handleFocusChange);
    _internalFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.bound),
    );
    final isAmountField =
        widget.keyboardType ==
        const TextInputType.numberWithOptions(decimal: true);
    final fieldFeatures = isAmountField ? HaloTypography.tabularFigures : null;
    final labelStyle = HaloTypography.fieldLabel(colors)
        .copyWith(color: _focused ? colors.accent : colors.ink);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(child: Text(widget.label, style: labelStyle)),
        const SizedBox(height: 7),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            focusNode: _effectiveFocusNode,
            autofocus: widget.autofocus,
            readOnly: widget.readOnly,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            onEditingComplete: widget.onEditingComplete,
            onSubmitted: widget.onSubmitted,
            inputFormatters: widget.inputFormatters,
            maxLines: widget.maxLines,
            onChanged: widget.onChanged,
            style: TextStyle(
              fontSize: 17,
              fontWeight: const FontWeight(450),
              color: colors.ink,
              fontFeatures: fieldFeatures,
            ),
            cursorColor: colors.accent,
            decoration: InputDecoration(
              hintText: widget.hintText,
              hintStyle: TextStyle(
                fontSize: 17,
                fontWeight: const FontWeight(450),
                color: colors.muted,
                fontFeatures: fieldFeatures,
              ),
              errorText: widget.errorText,
              filled: true,
              fillColor: colors.fieldSurface,
              constraints: const BoxConstraints(minHeight: 54),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 15,
                vertical: 13,
              ),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(color: colors.focus, width: 2),
              ),
              errorBorder: border.copyWith(
                borderSide: BorderSide(color: colors.error),
              ),
              focusedErrorBorder: border.copyWith(
                borderSide: BorderSide(color: colors.error, width: 2),
              ),
              errorStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.error,
              ),
              errorMaxLines: 2,
            ),
          ),
        ),
      ],
    );
  }
}
