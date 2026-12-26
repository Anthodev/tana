import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:material_ui/material_ui.dart' hide ValueNotifier;
import 'package:sqflite/sqflite.dart' as sqflite;

import 'halo/halo.dart';
import 'payments/add_payment_page.dart';
import 'payments/dashboard_icons.dart';
import 'payments/payment.dart';
import 'payments/payment_detail_page.dart';
import 'payments/payment_format.dart';
import 'payments/payment_store.dart';
import 'payments/payments_home.dart';
import 'settings/settings_page.dart';
import 'settings/sources_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializePaymentDateFormatting();
  runApp(
    const MainApp(
      openStore: _openPaymentStore,
      dashboardIconsClient: DashboardIconsClient(),
    ),
  );
}

Future<PaymentStore> _openPaymentStore() async {
  final directory = await sqflite.getDatabasesPath();
  return PaymentStore.open(
    factory: sqflite.databaseFactory,
    path: '$directory/tana.db',
  );
}

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    required this.openStore,
    this.now = DateTime.now,
    this.dashboardIconsClient,
  });

  final PaymentStoreOpener openStore;
  final DateTime Function() now;
  final DashboardIconsClient? dashboardIconsClient;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  final ValueNotifier<ThemeMode> _themeMode = ValueNotifier<ThemeMode>(
    ThemeMode.system,
  );

  @override
  void dispose() {
    _themeMode.dispose();
    super.dispose();
  }

  Future<void> _commitTheme(PaymentStore store, ThemeMode mode) async {
    final previous = _themeMode.value;
    _themeMode.value = mode;
    try {
      await store.setThemeMode(mode);
    } catch (_) {
      if (mounted) {
        _themeMode.value = previous;
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _themeMode,
      child: Builder(
        builder: (context) => PaymentsHomePage(
          openStore: widget.openStore,
          now: widget.now,
          onAddPayment: (store) => Navigator.of(context).push<bool>(
            MaterialPageRoute<bool>(
              builder: (_) => AddPaymentPage(
                store: store,
                now: widget.now,
                dashboardIconsClient: widget.dashboardIconsClient,
              ),
            ),
          ),
          onOpenExpense: (store, expense, onChanged) async {
            await Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => switch (expense) {
                  Payment() => PaymentDetailPage(
                    payment: expense,
                    store: store,
                    now: widget.now,
                    onChanged: onChanged,
                  ),
                  RecurringOccurrence() => RecurringChargeDetailPage(
                    occurrence: expense,
                    store: store,
                    now: widget.now,
                    onChanged: onChanged,
                  ),
                },
              ),
            );
          },
          onThemeLoaded: (mode) => _themeMode.value = mode,
          onOpenSettings: (store, includePreorders, onCommit) =>
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (context) => SettingsPage(
                    includePreorders: includePreorders,
                    themeMode: _themeMode,
                    onCommit: onCommit,
                    onThemeCommit: (mode) => _commitTheme(store, mode),
                    readAddOnLeft: store.readAddOnLeft,
                    onAddOnLeftCommit: store.setAddOnLeft,
                    onOpenSources: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => SourcesPage(
                          store: store,
                          dashboardIconsClient: widget.dashboardIconsClient,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        ),
      ),
      builder: (context, themeMode, child) => MaterialApp(
        title: 'tana',
        locale: const Locale('fr', 'FR'),
        supportedLocales: const [Locale('fr', 'FR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: HaloTheme.light,
        darkTheme: HaloTheme.dark,
        themeMode: themeMode,
        themeAnimationDuration: Duration.zero,
        home: child,
      ),
    );
  }
}
