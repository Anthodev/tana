import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:material_ui/material_ui.dart' hide ValueNotifier;
import 'package:sqflite/sqflite.dart' as sqflite;

import 'halo/halo.dart';
import 'l10n/app_language.dart';
import 'l10n/l10n.dart';
import 'payments/add_payment_page.dart';
import 'payments/currency.dart';
import 'payments/currency_scope.dart';
import 'payments/dashboard_icons.dart';
import 'payments/payment.dart';
import 'payments/payment_detail_page.dart';
import 'payments/payment_format.dart';
import 'payments/payment_store.dart';
import 'payments/payments_home.dart';
import 'settings/currency_page.dart';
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
    this.fxProvider = const EcbProvider(),
  });

  final PaymentStoreOpener openStore;
  final DateTime Function() now;
  final DashboardIconsClient? dashboardIconsClient;
  final FxProvider fxProvider;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  final _currency = ValueNotifier(LedgerCurrency.eur);
  final _language = ValueNotifier<AppLanguage>(AppLanguage.system);
  final ValueNotifier<ThemeMode> _themeMode = ValueNotifier<ThemeMode>(
    ThemeMode.system,
  );

  @override
  void dispose() {
    _currency.dispose();
    _language.dispose();
    _themeMode.dispose();
    super.dispose();
  }

  Future<void> _commitLanguage(PaymentStore store, AppLanguage language) async {
    await store.setLanguage(language);
    if (mounted) _language.value = language;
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
                  InstallmentOccurrence() => InstallmentDetailPage(
                    occurrence: expense,
                    store: store,
                    onChanged: onChanged,
                  ),
                },
              ),
            );
          },
          onCurrencyLoaded: (currency) => _currency.value = currency,
          onLanguageLoaded: (language) => _language.value = language,
          onThemeLoaded: (mode) => _themeMode.value = mode,
          onOpenSettings: (store, preferences, onCommit, commitLimit) =>
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (context) => SettingsPage(
                    preferences: preferences,
                    themeMode: _themeMode,
                    language: _language,
                    onLanguageCommit: (language) =>
                        _commitLanguage(store, language),
                    onCommit: onCommit,
                    onThemeCommit: (mode) => _commitTheme(store, mode),
                    readAddOnLeft: store.readAddOnLeft,
                    onAddOnLeftCommit: store.setAddOnLeft,
                    readDefaultLimit: store.readDefaultLimit,
                    onDefaultLimitCommit: commitLimit,
                    onOpenCurrency: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => CurrencyPage(
                          preview: (target) => store.previewCurrency(
                            target,
                            provider: widget.fxProvider,
                          ),
                          apply: (preview) async {
                            await store.applyCurrency(preview);
                            if (mounted) _currency.value = preview.to;
                          },
                        ),
                      ),
                    ),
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
      builder: (context, themeMode, child) =>
          ValueListenableBuilder<AppLanguage>(
            valueListenable: _language,
            child: child,
            builder: (context, language, home) => MaterialApp(
              title: 'tana',
              locale: appLocale(language),
              localeListResolutionCallback: resolveAppLocale,
              supportedLocales: supportedAppLocales,
              localizationsDelegates: appLocalizationsDelegates,
              theme: HaloTheme.light,
              darkTheme: HaloTheme.dark,
              themeMode: themeMode,
              themeAnimationDuration: Duration.zero,
              builder: (_, child) => ValueListenableBuilder<LedgerCurrency>(
                valueListenable: _currency,
                child: child,
                builder: (_, currency, navigator) =>
                    CurrencyScope(currency: currency, child: navigator!),
              ),
              home: home,
            ),
          ),
    );
  }
}
