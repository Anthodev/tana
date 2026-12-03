import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

import 'halo/halo.dart';
import 'payments/add_payment_page.dart';
import 'payments/payment.dart';
import 'payments/payment_detail_page.dart';
import 'payments/payment_format.dart';
import 'payments/payment_store.dart';
import 'payments/payments_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializePaymentDateFormatting();
  runApp(const MainApp(openStore: _openPaymentStore));
}

Future<PaymentStore> _openPaymentStore() async {
  final directory = await sqflite.getDatabasesPath();
  return PaymentStore.open(
    factory: sqflite.databaseFactory,
    path: '$directory/tana.db',
  );
}

class MainApp extends StatelessWidget {
  const MainApp({super.key, required this.openStore, this.now = DateTime.now});

  final PaymentStoreOpener openStore;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'tana',
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: HaloTheme.light,
      darkTheme: HaloTheme.dark,
      themeMode: ThemeMode.system,
      home: Builder(
        builder: (context) => PaymentsHomePage(
          openStore: openStore,
          now: now,
          onAddPayment: (store) => Navigator.of(context).push<Payment>(
            MaterialPageRoute<Payment>(
              builder: (_) => AddPaymentPage(store: store, now: now),
            ),
          ),
          onOpenPayment: (store, payment, onChanged) async {
            await Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => PaymentDetailPage(
                  payment: payment,
                  store: store,
                  now: now,
                  onChanged: onChanged,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
