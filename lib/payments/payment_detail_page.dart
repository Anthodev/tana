import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'payment.dart';
import 'payment_format.dart';
import 'payment_page_parts.dart';

class PaymentDetailPage extends StatelessWidget {
  const PaymentDetailPage({super.key, required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    return PaymentPageLayout(
      onBack: () => Navigator.of(context).pop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PaymentHeading(eyebrow: kPaymentTypeLabel, title: payment.name),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 26),
            child: Text(
              formatPaymentAmount(BigInt.from(payment.amountCents)),
              style: HaloTypography.detailTotal(context, HaloColors.of(context)),
            ),
          ),
          PaymentProperties(
            rows: [
              const PaymentProperty(
                label: paymentRecurrenceLabel,
                value: kOneOffRecurrenceSummaryLabel,
              ),
              PaymentProperty(
                label: paymentDateLabel,
                value: formatPaymentLongDate(payment.paidOn),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
