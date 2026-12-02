import 'dart:math' as math;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, TextInputFormatter;
import 'package:material_ui/material_ui.dart';

/// Halo design tokens from `DESIGN.md` §5.
///
/// Colors are resolved from the active brightness; components never hard-code
/// palette values outside this class.
class HaloColors {
  const HaloColors({
    required this.brightness,
    required this.paper,
    required this.panel,
    required this.ink,
    required this.soft,
    required this.line,
    required this.upper,
    required this.flare,
    required this.mist,
    required this.leftLight,
    required this.dateFace,
    required this.dateInk,
    required this.control,
    required this.controlRim,
    required this.haloTop,
    required this.haloBottom,
    required this.haloRim,
    required this.focus,
    required this.night,
    required this.wash,
    required this.accent,
    required this.inputFace,
    required this.inputRim,
    required this.seal,
    required this.error,
    required this.keyFace,
    required this.panelShadow,
    required this.panelRim,
  });

  final Brightness brightness;
  final Color paper;
  final Color panel;
  final Color ink;
  final Color soft;
  final Color line;
  final Color upper;
  final Color flare;
  final Color mist;
  final Color leftLight;
  final Color dateFace;
  final Color dateInk;
  final Color control;
  final Color controlRim;
  final Color haloTop;
  final Color haloBottom;
  final Color haloRim;
  final Color focus;
  final Color night;
  final Color wash;
  final Color accent;
  final Color inputFace;
  final Color inputRim;
  final Color seal;
  final Color error;
  final List<Color> keyFace;
  final BoxShadow panelShadow;
  final Color panelRim;

  bool get isDark => brightness == Brightness.dark;

  static HaloColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  static const HaloColors light = HaloColors(
    brightness: Brightness.light,
    paper: Color(0xffedf1f8),
    panel: Color(0xfffafbff),
    ink: Color(0xff212e49),
    soft: Color(0xff465471),
    line: Color(0xffc2ccdb),
    upper: Color(0xffcfddff),
    flare: Color(0xff789cff),
    mist: Color(0xffadadff),
    leftLight: Color(0xffeffaff),
    dateFace: Color(0xffe7edfc),
    dateInk: Color(0xff344d81),
    control: Color(0x65ffffff),
    controlRim: Color(0xc9ffffff),
    haloTop: Color(0xff4a5e8f),
    haloBottom: Color(0xff33456e),
    haloRim: Color(0xff8ea3ce),
    focus: Color(0xff4c6aa8),
    night: Color(0xff354673),
    wash: Color(0xffdbe4f3),
    accent: Color(0xff485491),
    inputFace: Color(0xfff9fbff),
    inputRim: Color(0xff7e91af),
    seal: Color(0xff425786),
    error: Color(0xffa62929),
    keyFace: <Color>[Color(0xfffbfdff), Color(0xffdce6f4)],
    panelShadow: BoxShadow(
      color: Color(0x10253c68),
      blurRadius: 14,
      offset: Offset(0, 3),
    ),
    panelRim: Color(0x00000000),
  );

  static const HaloColors dark = HaloColors(
    brightness: Brightness.dark,
    paper: Color(0xff2b3752),
    panel: Color(0xff42506f),
    ink: Color(0xffedf2ff),
    soft: Color(0xffc9d5ef),
    line: Color(0xff57658a),
    upper: Color(0xff3a4763),
    flare: Color(0xff4d68d6),
    mist: Color(0xff5d61a8),
    leftLight: Color(0xff4f6994),
    dateFace: Color(0xff5b6b92),
    dateInk: Color(0xfff0f4ff),
    control: Color(0x24ffffff),
    controlRim: Color(0x70ffffff),
    haloTop: Color(0xff5c70a3),
    haloBottom: Color(0xff465a88),
    haloRim: Color(0xffa3b6dd),
    focus: Color(0xffc3d4ff),
    night: Color(0xffdce6ff),
    wash: Color(0xff526683),
    accent: Color(0xffcbd5ff),
    inputFace: Color(0xff455a78),
    inputRim: Color(0xff91a5c1),
    seal: Color(0xff647cab),
    error: Color(0xffffb4b4),
    keyFace: <Color>[Color(0xff58708f), Color(0xff4a5d7b)],
    panelShadow: BoxShadow(
      color: Color(0x700e1b3a),
      blurRadius: 14,
      offset: Offset(0, 3),
    ),
    panelRim: Color(0x1fffffff),
  );

  BoxDecoration panelDecoration({BorderRadius? borderRadius}) {
    return BoxDecoration(
      color: panel,
      borderRadius: borderRadius ?? BorderRadius.circular(18),
      boxShadow: <BoxShadow>[panelShadow],
      border: isDark ? Border.all(color: panelRim) : null,
    );
  }
}

/// Theme data that pins Material defaults to the Halo palette.
abstract final class HaloTheme {
  static final ThemeData light = _build(HaloColors.light);
  static final ThemeData dark = _build(HaloColors.dark);

  static ThemeData _build(HaloColors colors) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.haloTop,
          brightness: colors.brightness,
        ).copyWith(
          primary: colors.haloTop,
          onPrimary: const Color(0xffffffff),
          secondary: colors.dateInk,
          onSecondary: colors.paper,
          surface: colors.panel,
          onSurface: colors.ink,
          outline: colors.line,
          error: colors.error,
          onError: const Color(0xffffffff),
        );
    final base = colors.isDark
        ? Typography.whiteMountainView
        : Typography.blackMountainView;
    return ThemeData(
      brightness: colors.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.paper,
      canvasColor: colors.paper,
      textTheme: base.apply(bodyColor: colors.ink, displayColor: colors.ink),
      iconTheme: IconThemeData(color: colors.ink),
      focusColor: colors.focus,
    );
  }
}

/// Halo type scale from `DESIGN.md` §6.
abstract final class HaloTypography {
  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextStyle wordmark(HaloColors colors) => TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.w700,
    height: 1,
    letterSpacing: -1.61,
    color: colors.ink,
  );

  static TextStyle monthTitle(BuildContext context, HaloColors colors) {
    final size = (MediaQuery.sizeOf(context).width * 0.05).clamp(20.0, 25.0);
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.13,
      letterSpacing: size * -0.04,
      color: colors.ink,
    );
  }

  static TextStyle monthTotal(BuildContext context, HaloColors colors) {
    final size = (MediaQuery.sizeOf(context).width * 0.11).clamp(40.0, 54.0);
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.05,
      letterSpacing: size * -0.05,
      fontFeatures: tabularFigures,
      color: colors.ink,
    );
  }

  static TextStyle screenTitle(BuildContext context, HaloColors colors) {
    final size = (MediaQuery.sizeOf(context).width * 0.07).clamp(29.0, 37.0);
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1.13,
      letterSpacing: size * -0.055,
      color: colors.ink,
    );
  }

  static TextStyle detailTotal(BuildContext context, HaloColors colors) {
    final size = (MediaQuery.sizeOf(context).width * 0.10).clamp(37.0, 50.0);
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      height: 1.05,
      letterSpacing: size * -0.065,
      fontFeatures: tabularFigures,
      color: colors.night,
    );
  }

  static TextStyle eyebrow(HaloColors colors) => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.45,
    letterSpacing: 0.3,
    color: colors.soft,
  );

  static TextStyle summaryNote(HaloColors colors) => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.55,
    color: colors.soft,
  );

  static TextStyle sectionTitle(HaloColors colors) => TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.86,
    color: colors.ink,
  );

  static TextStyle counter(HaloColors colors) => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.45,
    letterSpacing: 0.3,
    fontFeatures: tabularFigures,
    color: colors.soft,
  );

  static TextStyle stepLabel(HaloColors colors) => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.45,
    letterSpacing: 0.3,
    color: colors.soft,
  );

  static TextStyle fieldLabel(HaloColors colors) =>
      TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colors.soft);
}

/// The layered Halo light background from `DESIGN.md` §5.3.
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
    const plateau = 330.0;
    final washes = size.height <= plateau
        ? <double>[0, 1]
        : <double>[0, plateau / size.height, 1];
    final baseColors = size.height <= plateau
        ? <Color>[colors.upper, colors.paper]
        : <Color>[colors.upper, colors.paper, colors.paper];
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: baseColors,
          stops: washes,
        ).createShader(rect),
    );

    _ellipse(
      canvas,
      const Offset(0, 170),
      size.width * 0.85,
      180,
      colors.leftLight,
    );
    _ellipse(
      canvas,
      Offset(size.width * 0.74, 184),
      size.width * 0.62,
      115,
      colors.mist,
    );
    _ellipse(
      canvas,
      Offset(size.width, 96),
      size.width * 0.75,
      150,
      colors.flare,
    );
  }

  void _ellipse(
    Canvas canvas,
    Offset center,
    double radiusX,
    double radiusY,
    Color color,
  ) {
    if (radiusX <= 0 || radiusY <= 0) {
      return;
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(radiusX, radiusY);
    final transparent = color.withValues(alpha: 0);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[color, transparent, transparent],
        stops: const <double>[0, 0.9, 1],
      ).createShader(const Rect.fromLTWH(-1, -1, 2, 2));
    canvas.drawCircle(Offset.zero, 1, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HaloBackgroundPainter oldDelegate) {
    return oldDelegate.colors != colors;
  }
}

/// App frame: Halo background, safe area and the screen content.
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
    return Scaffold(
      backgroundColor: HaloColors.of(context).paper,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const ExcludeSemantics(child: HaloBackground()),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

/// Centered, width-capped page content with the Halo gutter.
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
    final gutter = (width * 0.05).clamp(16.0, 25.0);
    final resolved = padding ?? EdgeInsets.fromLTRB(gutter, 10, gutter, 32);
    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 458),
        child: SizedBox(
          width: double.infinity,
          child: Padding(padding: resolved, child: child),
        ),
      ),
    );
    if (!scrollable) {
      return content;
    }
    return SingleChildScrollView(child: content);
  }
}

/// Opaque raised card from `DESIGN.md` §7.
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

/// Small eyebrow line used above titles and amounts.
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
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

/// Tonal Halo primary action from `DESIGN.md` §8.2.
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
    final radius = widget.pill ? 100.0 : 14.0;
    final hovered = _hovered && enabled;
    final pressed = _pressed && enabled;
    final hoverLift = colors.isDark ? 0.04 : 0.06;
    final top = hovered
        ? Color.lerp(colors.haloTop, Colors.white, hoverLift)!
        : colors.haloTop;
    final bottom = hovered
        ? Color.lerp(colors.haloBottom, Colors.white, hoverLift)!
        : colors.haloBottom;

    final label = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: -0.1,
        color: Color(0xffffffff),
      ),
    );
    final body = AnimatedPadding(
      duration: duration,
      padding: EdgeInsets.only(top: pressed && !reduceMotion ? 1 : 0),
      child: AnimatedContainer(
        duration: duration,
        constraints: const BoxConstraints(minHeight: 46),
        padding: widget.pill
            ? const EdgeInsets.fromLTRB(11, 8, 17, 8)
            : const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[top, bottom],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: colors.haloRim),
          boxShadow: !enabled
              ? const <BoxShadow>[]
              : <BoxShadow>[
                  pressed
                      ? const BoxShadow(
                          color: Color(0x99101c33),
                          blurRadius: 5,
                          offset: Offset(0, 0),
                        )
                      : BoxShadow(
                          color: colors.isDark
                              ? const Color(0xa80d1830)
                              : const Color(0x4d203252),
                          blurRadius: colors.isDark ? 8 : 7,
                          offset: Offset(0, colors.isDark ? 3 : 2),
                        ),
                ],
        ),
        foregroundDecoration: pressed
            ? BoxDecoration(
                color: const Color(0x14000000),
                borderRadius: BorderRadius.circular(radius),
              )
            : null,
        child: Row(
          mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (widget.icon != null) ...<Widget>[
              widget.icon!,
              const SizedBox(width: 8),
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
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet Halo action such as Retour or Réessayer.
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
    final interactive = enabled && (_hovered || _pressed);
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
            child: Container(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              decoration: BoxDecoration(
                color: interactive ? colors.dateFace : Colors.transparent,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: _focused ? colors.focus : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (widget.leadingIcon != null) ...<Widget>[
                    Icon(
                      widget.leadingIcon,
                      size: 16,
                      color: enabled ? colors.dateInk : colors.soft,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: enabled ? colors.dateInk : colors.soft,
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

/// Halo form field used by the add and edit steps.
class HaloTextField extends StatelessWidget {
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
  final VoidCallback? onEditingComplete;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: BorderSide(color: colors.inputRim),
    );
    final isAmountField =
        keyboardType == const TextInputType.numberWithOptions(decimal: true);
    final fieldFeatures = isAmountField ? HaloTypography.tabularFigures : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: Text(label, style: HaloTypography.fieldLabel(colors)),
        ),
        const SizedBox(height: 7),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: autofocus,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            onEditingComplete: onEditingComplete,
            onSubmitted: onSubmitted,
            inputFormatters: inputFormatters,
            maxLines: maxLines,
            onChanged: onChanged,
            style: TextStyle(
              fontSize: 16,
              color: colors.ink,
              fontFeatures: fieldFeatures,
            ),
            cursorColor: colors.dateInk,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(
                fontSize: 16,
                color: colors.soft.withValues(alpha: 0.75),
                fontFeatures: fieldFeatures,
              ),
              errorText: errorText,
              filled: true,
              fillColor: colors.inputFace,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 15,
              ),
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(color: colors.focus, width: 2),
              ),
              errorBorder: border.copyWith(
                borderSide: BorderSide(color: colors.error, width: 1.5),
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

/// The engraved seigaiha texture from `DESIGN.md` §5.4.
///
/// Place behind the Home month block; it never receives pointer events.
class HaloSeigaiha extends StatelessWidget {
  const HaloSeigaiha({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final waveColor = colors.isDark
        ? const Color(0xffe9efff)
        : const Color(0xff31456f);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned(
          left: -16,
          right: 0,
          top: -16,
          bottom: -12,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SeigaihaPainter(
                  color: waveColor,
                  opacity: colors.isDark ? 0.12 : 0.14,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: double.infinity, child: child),
      ],
    );
  }
}

class _SeigaihaPainter extends CustomPainter {
  _SeigaihaPainter({required this.color, required this.opacity});

  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..isAntiAlias = true;
    for (var row = -1; row * 13.0 < size.height + 13; row++) {
      for (var column = -1; column * 26.0 < size.width + 26; column++) {
        _tile(
          canvas,
          paint,
          size,
          Rect.fromLTWH(column * 26.0, row * 13.0, 26, 13),
        );
        _tile(
          canvas,
          paint,
          size,
          Rect.fromLTWH(column * 26.0 + 13, row * 13.0 + 6.5, 26, 13),
        );
      }
    }
  }

  /// Draws one background tile: concentric rings around its bottom centre,
  /// clipped to the 26 x 13 tile exactly like the repeating CSS pattern.
  void _tile(Canvas canvas, Paint paint, Size size, Rect tile) {
    final center = Offset(tile.left + 13, tile.top + 13);
    final alpha = opacity * _maskAt(size, center);
    if (alpha <= 0.001) {
      return;
    }
    paint.color = color.withValues(alpha: alpha);
    canvas.save();
    canvas.clipRect(tile);
    canvas.drawCircle(center, 4.75, paint);
    canvas.drawCircle(center, 9.75, paint);
    canvas.drawCircle(center, 12.5, paint);
    canvas.restore();
  }

  /// Intersection of the 100° horizontal fade, the vertical fade and the
  /// upper-right ellipse, matching the reference mask.
  double _maskAt(Size size, Offset point) {
    final x = point.dx / size.width;
    final y = point.dy / size.height;

    final horizontal = x < 0.22
        ? x / 0.22
        : x <= 0.72
        ? 1.0
        : ((1 - x) / 0.28).clamp(0.0, 1.0);

    final vertical = y < 0.16
        ? y / 0.16
        : y <= 0.62
        ? 1.0
        : ((1 - y) / 0.38).clamp(0.0, 1.0);

    final dx = (point.dx - size.width * 0.88) / (size.width * 1.20);
    final dy = (point.dy - size.height * 0.04) / (size.height * 1.50);
    final distance = math.sqrt(dx * dx + dy * dy);
    final radial = distance <= 0.16
        ? 1.0
        : distance >= 0.78
        ? 0.0
        : (0.78 - distance) / 0.62;

    return (horizontal * vertical * radial).clamp(0.0, 1.0);
  }

  @override
  bool shouldRepaint(_SeigaihaPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.opacity != opacity;
  }
}

/// 4 px wave-tooth separator shown only between expense rows.
class HaloWaveSeparator extends StatelessWidget {
  const HaloWaveSeparator({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: 4,
        width: double.infinity,
        child: CustomPaint(
          painter: _WaveSeparatorPainter(color ?? HaloColors.of(context).line),
        ),
      ),
    );
  }
}

class _WaveSeparatorPainter extends CustomPainter {
  _WaveSeparatorPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..isAntiAlias = true;
    for (var x = 4.5; x < size.width; x += 9.0) {
      canvas.drawCircle(Offset(x, size.height), 2.8, paint);
    }
  }

  @override
  bool shouldRepaint(_WaveSeparatorPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
