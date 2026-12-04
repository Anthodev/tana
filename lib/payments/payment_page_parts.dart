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
}) => showDatePicker(
  context: context,
  initialDate: DateUtils.dateOnly(selectedOn),
  firstDate: DateTime(1),
  lastDate: DateTime(9999, 12, 31),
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
  });

  final VoidCallback? onBack;
  final Widget child;
  final String? stepLabel;
  final Key? contentKey;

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
            child: HaloContent(key: contentKey, scrollable: true, child: child),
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
