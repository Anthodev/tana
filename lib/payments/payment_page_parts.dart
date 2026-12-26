import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import 'expense_icon.dart';
import 'recurrence.dart';

/// Localized summary label for a recurring cadence (`Mensuelle` /
/// `Monthly`, `Annuelle` / `Yearly`), distinct from the choice buttons
/// (`Tous les mois` / `Every month`, `Tous les ans` / `Every year`).
String formatRecurringCadence(
  RecurrenceCadence cadence,
  AppLocalizations strings,
) => switch (cadence) {
  RecurrenceCadence.monthly => strings.monthly,
  RecurrenceCadence.yearly => strings.yearly,
};

/// Both confirmations keep the safe choice first and the actions visible
/// independently of the scrollable message (which can include a long name).
class PaymentDeleteDialog extends StatelessWidget {
  const PaymentDeleteDialog({
    super.key,
    required this.title,
    required this.message,
    required this.onResponse,
  });

  final String title;
  final Widget message;
  final ValueChanged<bool> onResponse;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    constraints: const BoxConstraints(maxWidth: 370),
    insetPadding: EdgeInsets.symmetric(
      horizontal: MediaQuery.sizeOf(context).width * .05,
      vertical: 12,
    ),
    title: Text(title),
    content: message,
    actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    actions: [
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextButton(
            autofocus: true,
            style: paymentActionStyle(context),
            onPressed: () => onResponse(false),
            child: Text(context.l10n.cancel),
          ),
          const SizedBox(height: 14),
          TextButton(
            style: paymentActionStyle(context, destructive: true),
            onPressed: () => onResponse(true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    ],
  );
}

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
    final gutter = MediaQuery.sizeOf(context).width <= 365 ? 16.0 : 20.0;
    return HaloScaffold(
      child: FocusTraversalGroup(
        // Scrolling above the keyboard must not reorder the wizard controls.
        policy: WidgetOrderTraversalPolicy(),
        child: Column(
          children: [
            HaloContent(
              padding: EdgeInsets.fromLTRB(gutter, 6, gutter, 0),
              child: HaloPageHeader(onBack: onBack, trailingLabel: stepLabel),
            ),
            Expanded(
              child: HaloContent(
                key: contentKey,
                scrollable: !sliverContent,
                child: child,
              ),
            ),
          ],
        ),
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
    this.composer,
  });

  final String eyebrow;
  final String title;
  final bool focusTitle;
  final FocusNode? focusNode;
  final Widget? composer;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: HaloScreenTitle(text: title),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (composer == null) ...[
          HaloEyebrow(text: eyebrow),
          const SizedBox(height: 6),
        ],
        if (focusTitle)
          Focus(
            focusNode: focusNode,
            autofocus: focusNode == null,
            skipTraversal: true,
            child: heading,
          )
        else
          heading,
        if (composer != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              composer!,
              const SizedBox(width: 9),
              Expanded(child: HaloEyebrow(text: eyebrow)),
            ],
          ),
        ],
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
    return HaloPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index++) ...[
            if (index != 0) Divider(height: 1, thickness: 1, color: line),
            rows[index],
          ],
        ],
      ),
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
    this.focusNode,
    this.invalid = false,
  });

  final String label;
  final String value;
  final VoidCallback? onPressed;
  final bool enabled;
  final FocusNode? focusNode;
  final bool invalid;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final row = Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: TextStyle(
              color: colors.muted,
              fontSize: 14.4,
              fontWeight: FontWeight.w400,
            ),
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
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: HaloTypography.tabularFigures,
            ),
          ),
        ),
        if (onPressed != null) ...[
          const SizedBox(width: 8),
          ExpenseGlyph(
            kind: ExpenseGlyphKind.edit,
            size: 18,
            color: colors.accent,
          ),
        ],
      ],
    );
    const padding = EdgeInsets.symmetric(vertical: 14);
    if (onPressed == null) {
      return Padding(padding: padding, child: row);
    }
    final style = paymentControlStyle(
      context,
      padding: padding,
      minHeight: 44,
    );
    return TextButton(
      onPressed: enabled ? onPressed : null,
      focusNode: focusNode,
      style: invalid
          ? style.copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => BorderSide(
                  color: colors.error,
                  width: states.contains(WidgetState.focused) ? 3 : 1,
                ),
              ),
            )
          : style,
      child: row,
    );
  }
}

ButtonStyle paymentControlStyle(
  BuildContext context, {
  required EdgeInsetsGeometry padding,
  required double minHeight,
  BorderSide restingSide = BorderSide.none,
  Color? background,
  Color? foreground,
  double radius = 12,
}) {
  final colors = HaloColors.of(context);
  return ButtonStyle(
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
    ),
    minimumSize: WidgetStatePropertyAll(Size(44, minHeight)),
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: WidgetStatePropertyAll(padding),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.pressed)
          ? colors.accent
          : foreground ?? colors.ink,
    ),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.hovered)) {
        return colors.wash;
      }
      return background ?? Colors.transparent;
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

ButtonStyle paymentActionStyle(
  BuildContext context, {
  bool destructive = false,
}) {
  final colors = HaloColors.of(context);
  return paymentControlStyle(
    context,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    minHeight: 52,
    background: destructive ? null : colors.shade,
    foreground: destructive ? colors.danger : colors.ink,
  ).copyWith(
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );
}

enum PaymentChoiceLayout { choice, card, line }

class PaymentChoice extends StatelessWidget {
  const PaymentChoice({
    super.key,
    required this.label,
    this.semanticsLabel,
    this.icon,
    this.image,
    this.layout = PaymentChoiceLayout.choice,
    this.labelMaxLines,
    this.checked,
    this.focusNode,
    required this.onPressed,
  }) : assert(icon == null || image == null);

  final String label;
  final String? semanticsLabel;
  final IconData? icon;
  final Widget? image;
  final PaymentChoiceLayout layout;
  final int? labelMaxLines;
  final bool? checked;
  final FocusNode? focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final leading =
        image ??
        (icon == null ? null : Icon(icon, size: 24, color: colors.day));
    final card = layout == PaymentChoiceLayout.card;
    final line = layout == PaymentChoiceLayout.line;
    final labelText = Text(
      label,
      semanticsLabel: semanticsLabel,
      textAlign: card ? TextAlign.center : TextAlign.start,
      maxLines: labelMaxLines,
      overflow: labelMaxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: card
            ? 14
            : line
            ? 16
            : 17,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
    );
    final checked = this.checked;
    final key = Container(
      width: double.infinity,
      decoration: line
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.line)),
            )
          : null,
      child: OutlinedButton(
        focusNode: focusNode,
        onPressed: onPressed,
        style: paymentControlStyle(
          context,
          padding: line
              ? const EdgeInsets.symmetric(vertical: 10)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          minHeight: line
              ? 64
              : card
              ? 102
              : 78,
          radius: line ? 0 : 12,
          background: line ? null : colors.shade,
        ),
        child: card
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    ExcludeSemantics(child: leading),
                    const SizedBox(height: 5),
                  ],
                  labelText,
                ],
              )
            : Row(
                children: [
                  if (leading != null) ...[
                    ExcludeSemantics(child: leading),
                    const SizedBox(width: 14),
                  ],
                  Expanded(child: labelText),
                  const SizedBox(width: 10),
                  ExcludeSemantics(
                    child: checked == null
                        ? Icon(
                            Icons.chevron_right,
                            size: 17,
                            color: colors.muted,
                          )
                        : Icon(
                            checked
                                ? Icons.check_box_outlined
                                : Icons.check_box_outline_blank,
                            color: checked ? colors.accent : colors.day,
                          ),
                  ),
                ],
              ),
      ),
    );
    if (checked == null) return key;
    return MergeSemantics(
      child: Semantics(checked: checked, child: key),
    );
  }
}
