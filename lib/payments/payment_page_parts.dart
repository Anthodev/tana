import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';

const String paymentRecurrenceLabel = 'Récurrence';
const String paymentDateLabel = 'Date du paiement';
const String preorderReleaseDateLabel = 'Date de sortie';
const String firstChargeDateLabel = 'Date du premier prélèvement';

Future<DateTime?> pickEntryDate(
  BuildContext context, {
  required DateTime selectedOn,
  required DateTime now,
  DateTime? firstOn,
  DateTime? lastOn,
}) => showDatePicker(
  context: context,
  initialDate: DateUtils.dateOnly(selectedOn),
  firstDate: firstOn == null ? DateTime(1) : DateUtils.dateOnly(firstOn),
  lastDate: lastOn == null
      ? DateTime(9999, 12, 31)
      : DateUtils.dateOnly(lastOn),
  currentDate: now,
);

/// Scrolls the content independently of the Retour bar.
class PaymentPageLayout extends StatelessWidget {
  const PaymentPageLayout({
    super.key,
    required this.onBack,
    required this.child,
    this.stepLabel,
    this.contentKey,
    this.sliverContent = false,
  });

  final VoidCallback? onBack;
  final Widget child;
  final String? stepLabel;
  final Key? contentKey;

  /// [child] provides its own scroll view; content stays a padded box.
  final bool sliverContent;

  @override
  Widget build(BuildContext context) {
    final gutter = (MediaQuery.sizeOf(context).width * 0.05).clamp(16.0, 25.0);
    return HaloScaffold(
      child: Column(
        children: [
          HaloContent(
            padding: EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HaloPageHeader(onBack: onBack, trailingLabel: stepLabel),
              ],
            ),
          ),
          Expanded(
            child:
                HaloContent(key: contentKey, scrollable: !sliverContent, child: child),
          ),
        ],
      ),
    );
  }
}

class PaymentHeading extends StatelessWidget {
  const PaymentHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    this.focusTitle = true,
    this.focusNode,
  });

  final String eyebrow;
  final String title;
  final bool focusTitle;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: HaloScreenTitle(text: title),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HaloEyebrow(text: eyebrow),
        const SizedBox(height: 6),
        if (focusTitle)
          Focus(
            focusNode: focusNode,
            autofocus: focusNode == null,
            skipTraversal: true,
            child: heading,
          )
        else
          heading,
      ],
    );
  }
}

class PaymentProperties extends StatelessWidget {
  const PaymentProperties({super.key, required this.rows});

  final List<PaymentProperty> rows;

  @override
  Widget build(BuildContext context) {
    final line = HaloColors.of(context).line;
    return Column(
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index != 0) Divider(height: 1, thickness: 1, color: line),
          rows[index],
        ],
      ],
    );
  }
}

class PaymentProperty extends StatelessWidget {
  const PaymentProperty({
    super.key,
    required this.label,
    required this.value,
    this.onPressed,
    this.enabled = true,
  });

  final String label;
  final String value;
  final VoidCallback? onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final row = Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: TextStyle(color: colors.soft, fontSize: 14),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: colors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFeatures: HaloTypography.tabularFigures,
            ),
          ),
        ),
        if (onPressed != null) ...[
          const SizedBox(width: 8),
          ExcludeSemantics(
            child: Icon(
              Icons.edit_calendar_outlined,
              size: 18,
              color: colors.dateInk,
            ),
          ),
        ],
      ],
    );
    const padding = EdgeInsets.symmetric(vertical: 14);
    if (onPressed == null) {
      return Padding(padding: padding, child: row);
    }
    return TextButton(
      onPressed: enabled ? onPressed : null,
      style: paymentControlStyle(context, padding: padding, minHeight: 44),
      child: row,
    );
  }
}

ButtonStyle paymentControlStyle(
  BuildContext context, {
  required EdgeInsetsGeometry padding,
  required double minHeight,
  BorderSide restingSide = BorderSide.none,
}) {
  final colors = HaloColors.of(context);
  return ButtonStyle(
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
    minimumSize: WidgetStatePropertyAll(Size(44, minHeight)),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: WidgetStatePropertyAll(padding),
    foregroundColor: WidgetStatePropertyAll(colors.ink),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.hovered)) {
        return colors.wash;
      }
      return Colors.transparent;
    }),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    side: WidgetStateProperty.resolveWith((states) {
      return states.contains(WidgetState.focused)
          ? BorderSide(color: colors.focus, width: 3)
          : restingSide;
    }),
    animationDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 100),
  );
}

class PaymentChoice extends StatelessWidget {
  const PaymentChoice({
    super.key,
    required this.label,
    this.semanticsLabel,
    this.icon,
    this.image,
    this.labelMaxLines,
    this.checked,
    this.focusNode,
    required this.onPressed,
  }) : assert(icon == null || image == null);

  final String label;
  final String? semanticsLabel;
  final IconData? icon;
  final Widget? image;
  final int? labelMaxLines;
  final bool? checked;
  final FocusNode? focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final icon = this.icon;
    final decoration =
        image ??
        (icon == null ? null : Icon(icon, size: 26, color: colors.dateInk));
    final labelOverflow = labelMaxLines == null ? null : TextOverflow.ellipsis;
    final checked = this.checked;
    final key = SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: checked == true ? colors.wash : null,
          gradient: checked == true
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: colors.keyFace,
                ),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [colors.panelShadow],
        ),
        child: OutlinedButton(
          focusNode: focusNode,
          onPressed: onPressed,
          style: paymentControlStyle(
            context,
            padding: const EdgeInsets.all(14),
            minHeight: decoration == null ? 52 : 92,
            restingSide: BorderSide(
              color: checked == true ? colors.accent : colors.inputRim,
            ),
          ),
          child: checked == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (decoration != null) ...[
                      ExcludeSemantics(
                        child: SizedBox.square(dimension: 26, child: decoration),
                      ),
                      const SizedBox(height: 7),
                    ],
                    Text(
                      label,
                      semanticsLabel: semanticsLabel,
                      textAlign: TextAlign.center,
                      maxLines: labelMaxLines,
                      overflow: labelOverflow,
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        semanticsLabel: semanticsLabel,
                        maxLines: labelMaxLines,
                        overflow: labelOverflow,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExcludeSemantics(
                      child: Icon(
                        checked
                            ? Icons.check_box_outlined
                            : Icons.check_box_outline_blank,
                        color: checked ? colors.accent : colors.dateInk,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
    if (checked == null) return key;
    return MergeSemantics(
      child: Semantics(checked: checked, child: key),
    );
  }
}
