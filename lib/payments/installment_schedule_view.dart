import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import 'currency_scope.dart';
import 'installment.dart';
import 'payment_format.dart';

/// The full installment schedule, shared by the add recap and the purchase
/// detail: the caller-supplied [header] and the schedule title scroll
/// with the dues, while [footer] (save or delete action) stays outside the
/// scroll view so it remains reachable without scrolling through every due.
/// Rows are read-only; [selectedNumber] marks the due being consulted.
class InstallmentScheduleView extends StatelessWidget {
  const InstallmentScheduleView({
    super.key,
    required this.schedule,
    required this.header,
    required this.footer,
    this.selectedNumber,
  });

  final InstallmentSchedule schedule;
  final Widget header;
  final Widget footer;
  final int? selectedNumber;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 24),
                    Semantics(
                      header: true,
                      headingLevel: 2,
                      child: Text(
                        context.l10n.installmentSchedule,
                        style: HaloTypography.sectionTitle(colors),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  childCount: schedule.count,
                  addAutomaticKeepAlives: false,
                  (context, index) => _dueRow(context, index),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        footer,
      ],
    );
  }

  Widget _dueRow(BuildContext context, int index) {
    final colors = HaloColors.of(context);
    final compact = MediaQuery.sizeOf(context).width <= 365;
    final due = schedule.dueAt(index);
    final selected = due.number == selectedNumber;
    final locale = Localizations.localeOf(context);
    final label = context.l10n.installmentNumber(due.number, schedule.count);
    final date = formatPaymentLongDate(due.date, locale);
    final amount = context.money(BigInt.from(due.amountCents));
    final labelStyle = TextStyle(
      color: colors.ink,
      fontSize: compact ? 15 : 15.7,
      height: 1.3,
      letterSpacing: -.25,
      fontWeight: FontWeight(selected ? 760 : 630),
    );
    final dateStyle = TextStyle(
      color: colors.muted,
      fontSize: 13,
      fontWeight: FontWeight(selected ? 600 : 465),
      height: 1.35,
    );
    final amountStyle = TextStyle(
      color: colors.ink,
      fontSize: compact ? 15 : 16,
      fontWeight: FontWeight(selected ? 760 : 650),
      letterSpacing: -.32,
      fontFeatures: HaloTypography.tabularFigures,
    );
    // One spoken label per row; the texts below stay visual only. The
    // selected due also reads bolder, so it is not marked by colour alone.
    return Semantics(
      container: true,
      selected: selected,
      label: '$label, $date, $amount',
      child: ExcludeSemantics(
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(label, style: labelStyle),
                          const SizedBox(height: 2),
                          Text(date, style: dateStyle),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: Text(amount, style: amountStyle)),
                  ],
                ),
              ),
            ),
            if (index < schedule.count - 1)
              Divider(height: 1, thickness: 1, color: colors.line),
          ],
        ),
      ),
    );
  }
}
