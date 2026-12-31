import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show CheckedState, SemanticsAction, SemanticsRole, Tristate;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart'
    show AssetBundle, LogicalKeyboardKey, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/halo/halo.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/l10n/l10n.dart';
import 'package:tana/main.dart';
import 'package:tana/payments/installment.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_format.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/payments_home.dart';
import 'package:tana/payments/recurrence.dart';
import 'package:tana/payments/source_logo_catalog.dart';
import 'package:tana/settings/settings_page.dart';
import 'package:tana/settings/source_logo_picker_page.dart';
import 'package:tana/settings/sources_page.dart';

const _fr = Locale('fr', 'FR');

void _systemLocale(WidgetTester tester, Locale locale) {
  tester.platformDispatcher.localesTestValue = [locale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
}

/// The Home month controls are `material_ui` [Tooltip]s with their semantics
/// excluded, so `find.byTooltip` (which reads the framework tooltip) misses
/// them.
Finder _monthControl(String label) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == label,
);

/// Today is marked on its shelf even if a pinned month became current.
Color _todayColor(WidgetTester tester) =>
    (tester
                .widget<Container>(find.byKey(const ValueKey('shelf-today')))
                .decoration
            as BoxDecoration)
        .color!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    await initializePaymentDateFormatting();
  });

  late Directory? tempDirectory;
  late PaymentStore? store;

  void registerStoreCleanup() {
    addTearDown(() async {
      try {
        await store?.close();
      } catch (_) {
        // The home widget normally closed it on dispose.
      }
      try {
        if (tempDirectory?.existsSync() ?? false) {
          await tempDirectory!.delete(recursive: true);
        }
      } catch (_) {
        // Best-effort cleanup of a temporary directory.
      }
      store = null;
      tempDirectory = null;
    });
  }

  Future<void> openTestStore(
    WidgetTester tester, {
    DateTime Function() now = DateTime.now,
  }) async {
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_home_test_');
      store = await PaymentStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: '${tempDirectory!.path}/tana.db',
        now: now,
      );
    });
    registerStoreCleanup();
  }

  Future<void> openBrokenTestStore(WidgetTester tester, _ReadGate gate) async {
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp(
        'tana_home_broken_',
      );
      final path = '${tempDirectory!.path}/tana.db';
      final raw = await databaseFactoryFfiNoIsolate.openDatabase(path);
      await raw.execute(
        'CREATE TABLE payments('
        'id INTEGER PRIMARY KEY, name TEXT NOT NULL, paid_on TEXT NOT NULL)',
      );
      await raw.setVersion(1);
      await raw.close();
      store = await PaymentStore.open(
        factory: _GatedDatabaseFactory(databaseFactoryFfiNoIsolate, gate),
        path: path,
      );
    });
    registerStoreCleanup();
  }

  Future<void> openGatedStore(
    WidgetTester tester,
    _ReadGate gate, {
    DateTime Function() now = DateTime.now,
    _PreferenceGate? preferences,
  }) async {
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_home_gated_');
      store = await PaymentStore.open(
        factory: _GatedDatabaseFactory(
          databaseFactoryFfiNoIsolate,
          gate,
          preferences: preferences,
        ),
        path: '${tempDirectory!.path}/tana.db',
        now: now,
      );
    });
    registerStoreCleanup();
  }

  Widget buildApp({
    required Future<PaymentStore> Function() openStore,
    required DateTime Function() now,
    Future<bool?> Function(PaymentStore store)? onAddPayment,
    Future<void> Function(
      PaymentStore store,
      LedgerExpense expense,
      Future<void> Function() onChanged,
    )?
    onOpenExpense,
    ThemeMode themeMode = ThemeMode.light,
    double textScale = 1,
    bool reduceMotion = false,
  }) {
    return MaterialApp(
      locale: const Locale('fr', 'FR'),
      supportedLocales: supportedAppLocales,
      localizationsDelegates: appLocalizationsDelegates,
      theme: HaloTheme.light,
      darkTheme: HaloTheme.dark,
      themeMode: themeMode,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: Builder(
        builder: (context) => PaymentsHomePage(
          openStore: openStore,
          now: now,
          onAddPayment: onAddPayment ?? (_) async => null,
          onOpenExpense: onOpenExpense ?? (_, _, _) async {},
          onThemeLoaded: (_) {},
          onLanguageLoaded: (_) {},
          onOpenSettings: (openedStore, preferences, commit, commitLimit) =>
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (context) => SettingsPage(
                    preferences: preferences,
                    themeMode: AlwaysStoppedAnimation<ThemeMode>(themeMode),
                    onCommit: commit,
                    onThemeCommit: openedStore.setThemeMode,
                    language: const AlwaysStoppedAnimation(AppLanguage.fr),
                    onLanguageCommit: openedStore.setLanguage,
                    readAddOnLeft: openedStore.readAddOnLeft,
                    onAddOnLeftCommit: openedStore.setAddOnLeft,
                    readDefaultLimit: openedStore.readDefaultLimit,
                    onDefaultLimitCommit: commitLimit,
                    onOpenSources: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => SourcesPage(store: openedStore),
                      ),
                    ),
                  ),
                ),
              ),
        ),
      ),
    );
  }

  Future<void> pumpUntilIdle(WidgetTester tester) async {
    for (var frame = 0; frame < 40; frame++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpUntilCaptures(
    WidgetTester tester,
    _ReadGate gate,
    int count,
  ) async {
    for (var attempt = 0; attempt < 100 && gate.captured < count; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(gate.captured, greaterThanOrEqualTo(count));
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  void setSurface(WidgetTester tester, Size logicalSize) {
    tester.view.physicalSize = logicalSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  const excludePreorders = (includePreorders: false, splitTotal: false);

  /// Café (2 €, 10 Feb), Netflix (3 € monthly from 15 Jan), Jeu preorder
  /// (4 €, 20 Feb) and Casque in 3 installments from 31 Jan 2027, whose
  /// February due is 33,33 € on 28 Feb.
  Future<void> seedFebruaryMix(
    WidgetTester tester, {
    bool includePreorders = true,
  }) async {
    await tester.runAsync(() async {
      if (!includePreorders) {
        await store!.setLedgerPreferences(excludePreorders);
      }
      await store!.addPayment(
        name: 'Café',
        amountCents: 200,
        date: DateTime(2027, 2, 10),
      );
      await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Netflix',
        amountCents: 300,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 1, 15),
      );
      await store!.addPayment(
        name: 'Jeu',
        amountCents: 400,
        date: DateTime(2027, 2, 20),
        isPreorder: true,
      );
      await store!.addInstallmentPurchase(
        name: 'Casque',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime(2027, 1, 31),
        ),
      );
    });
  }

  testWidgets('shelf FAB honours persisted side, settings and safe edges', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    tester.view.padding = const FakeViewPadding(left: 6, right: 8, bottom: 22);
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.setAddOnLeft(true);
      for (var i = 1; i <= 12; i++) {
        await store!.addPayment(
          name: 'Achat $i',
          amountCents: 100,
          date: DateTime(2026, 12, i),
        );
      }
    });
    final adding = Completer<bool?>();
    var adds = 0;
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (_) {
          adds++;
          return adding.future;
        },
      ),
    );
    await pumpUntilIdle(tester);
    final fab = find.bySemanticsLabel('Ajouter une dépense');
    expect(tester.getRect(fab), const Rect.fromLTWH(26, 746, 56, 56));
    await tester.tap(find.bySemanticsLabel('Réglages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Droite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(tester.getRect(fab), const Rect.fromLTWH(306, 746, 56, 56));
    await tester.drag(find.text('À recevoir'), const Offset(0, -1600));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('Achat 12')).dy,
      lessThan(tester.getTopLeft(fab).dy),
    );
    await tester.tap(fab);
    await tester.tap(fab);
    await tester.pump();
    expect(adds, 1);
    adding.complete(true);
    await pumpUntilIdle(tester);
    expect(
      tester
          .getRect(find.text('Fiche enregistrée.'))
          .overlaps(tester.getRect(fab)),
      isFalse,
    );
    await disposeApp(tester);
  });

  for (final (height, bottom) in [(440.0, 0.0), (440.0, 24.0), (640.0, 0.0)]) {
    testWidgets(
      'six-week fold stays clear of FAB fade at 320 × $height (inset $bottom)',
      (tester) async {
        setSurface(tester, Size(320, height));
        tester.view.padding = FakeViewPadding(bottom: bottom);
        await openTestStore(tester);
        await tester.pumpWidget(
          buildApp(
            openStore: () async => store!,
            now: () => DateTime(2026, 8, 1),
          ),
        );
        await pumpUntilIdle(tester);
        final collapsed = find.text('Voir tout le mois');
        final title = find.text('Août 2026');
        final initialTop = tester.getTopLeft(title).dy;
        expect(find.text('31'), findsNothing);

        await tester.tap(collapsed);
        await tester.pumpAndSettle();
        expect(find.text('31'), findsOneWidget);
        final fold = find.widgetWithText(TextButton, 'Replier le mois');
        expect(
          tester.getRect(fold).bottom,
          lessThanOrEqualTo(height - bottom - 80),
        );
        if (height == 640) expect(tester.getTopLeft(title).dy, initialTop);

        await tester.tap(fold);
        await tester.pumpAndSettle();
        expect(find.text('31'), findsNothing);
        expect(collapsed.hitTestable(), findsOneWidget);
        expect(title, findsOneWidget);

        await disposeApp(tester);
      },
    );
  }

  testWidgets('shelf exclusive preorder and gestures at 320 dp', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.setLedgerPreferences(excludePreorders);
      await store!.addPayment(
        name: 'Vinyle',
        amountCents: 2500,
        isPreorder: true,
        date: DateTime(2026, 12, 6),
      );
    });
    final detail = Completer<void>();
    var opens = 0;
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 6),
        onOpenExpense: (_, expense, _) {
          opens++;
          return detail.future;
        },
      ),
    );
    await pumpUntilIdle(tester);
    final slot = find.bySemanticsLabel(
      '6 décembre 2026 · Précommande · Vinyle · Hors total',
    );
    expect(tester.getSize(slot).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(slot).height, greaterThanOrEqualTo(44));
    await tester.tap(slot);
    await tester.tap(slot);
    await tester.pump();
    expect(opens, 1);
    detail.complete();
    await pumpUntilIdle(tester);
    expect(
      tester.getSemantics(slot).getSemanticsData().flagsCollection.isFocused,
      Tristate.isTrue,
    );
    await tester.drag(find.text('4'), const Offset(-55, 0));
    await tester.drag(find.text('4'), const Offset(-80, 50));
    await tester.drag(find.text('Vinyle'), const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(find.text('Décembre 2026'), findsOneWidget);
    await tester.drag(find.text('4'), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsNothing);
    expect(slot, findsNothing);
    await disposeApp(tester);
  });

  testWidgets('keyboard Back restores each list row and its scroll position', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    await openTestStore(tester);
    await tester.runAsync(() async {
      for (var i = 1; i <= 12; i++) {
        await store!.addPayment(
          name: 'Achat $i',
          amountCents: 100,
          date: DateTime(2026, 12, i),
        );
      }
      await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Mensuel',
        amountCents: 200,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2026, 12, 13),
      );
    });
    _systemLocale(tester, _fr);
    await tester.pumpWidget(
      MainApp(openStore: () async => store!, now: () => DateTime(2026, 12, 12)),
    );
    await pumpUntilIdle(tester);

    for (final name in ['Achat 8', 'Mensuel']) {
      final row = find.text(name);
      await tester.ensureVisible(row);
      final opener = Focus.of(tester.element(row));
      opener.requestFocus();
      await tester.pumpAndSettle();
      final top = tester.getTopLeft(row).dy;
      expect(find.text('Décembre 2026').hitTestable(), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      final back = find.text('Retour');
      Focus.of(tester.element(back)).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(back, findsNothing);
      expect(opener.hasPrimaryFocus, isTrue, reason: name);
      expect(tester.getTopLeft(row).dy, top);
    }

    await disposeApp(tester);
  });

  for (final fromDay in [true, false]) {
    testWidgets(
      'shelf falls back to the heading when its ${fromDay ? 'day' : 'row'} opener was deleted',
      (tester) async {
        setSurface(tester, const Size(390, 844));
        await openTestStore(tester);
        await tester.runAsync(() async {
          await store!.addPayment(
            name: 'Effacé',
            amountCents: 100,
            date: DateTime(2026, 12, 12),
          );
        });
        await tester.pumpWidget(
          buildApp(
            openStore: () async => store!,
            now: () => DateTime(2026, 12, 12),
            onOpenExpense: (store, expense, onChanged) async {
              await store.deletePayment(expense.id);
              await onChanged();
            },
          ),
        );
        await pumpUntilIdle(tester);
        await tester.tap(
          fromDay
              ? find.bySemanticsLabel(RegExp('12 décembre 2026 ·'))
              : find.text('Effacé'),
        );
        await pumpUntilIdle(tester);
        expect(find.text('Effacé'), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'home-month-title',
        );
        expect(tester.takeException(), isNull);
        await disposeApp(tester);
      },
    );
  }

  testWidgets(
    'shelf keeps an exact spoken total with large text and no motion',
    (tester) async {
      setSurface(tester, const Size(320, 640));
      await openTestStore(tester);
      const cents = 9223372036854775807;
      await tester.runAsync(() async {
        for (final name in ['Carnet', 'Ticket']) {
          await store!.addPayment(
            name: name,
            amountCents: cents,
            date: DateTime(2026, 12, 12),
          );
        }
      });
      await tester.pumpWidget(
        buildApp(
          openStore: () async => store!,
          now: () => DateTime(2026, 12, 12),
          textScale: 1.6,
          reduceMotion: true,
        ),
      );
      await pumpUntilIdle(tester);
      final amount = formatPaymentAmount(BigInt.from(cents) * BigInt.two, _fr);
      expect(
        find.bySemanticsLabel(
          RegExp('Total du mois en cours ${RegExp.escape(amount)}'),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(find.text(amount)).height, greaterThan(40));
      expect(tester.getSize(find.text(amount)).width, lessThanOrEqualTo(288));
      final fab = find.bySemanticsLabel('Ajouter une dépense');
      final gesture = await tester.startGesture(tester.getCenter(fab));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester
            .widget<AnimatedScale>(
              find.descendant(of: fab, matching: find.byType(AnimatedScale)),
            )
            .scale,
        1,
      );
      await gesture.cancel();
      await tester.drag(find.text('10'), const Offset(-90, 0));
      await pumpUntilIdle(tester);
      expect(find.text('Janvier 2027'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp('Total du mois en cours ${RegExp.escape(amount)}'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    },
  );

  testWidgets('shelf follows Monday weeks without filtering the month', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Hors semaine',
        amountCents: 100,
        date: DateTime(2026, 12, 1),
      );
      await store!.addPayment(
        name: 'Livre',
        amountCents: 225,
        date: DateTime(2026, 12, 13),
        isPreorder: true,
      );
      await store!.addPayment(
        name: 'Café',
        amountCents: 300,
        date: DateTime(2026, 12, 13),
      );
      await store!.addPayment(
        name: 'Plus tard',
        amountCents: 400,
        date: DateTime(2027, 1, 18),
      );
      await store!.setLedgerPreferences(excludePreorders);
    });
    final opened = <String>[];
    var now = DateTime(2026, 12, 13, 23, 59, 59);
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => now,
        onOpenExpense: (_, expense, _) async => opened.add(expense.name),
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('14'), findsNothing);
    expect(find.text('Hors semaine'), findsOneWidget);
    expect(find.text('4,00\u00a0€'), findsOneWidget);
    final one = find.bySemanticsLabel(
      '1 décembre 2026 · Paiement · Hors semaine · 1,00\u00a0€',
    );
    final many = find.bySemanticsLabel(
      '13 décembre 2026 · Précommande · Livre, Paiement · Café · 3,00\u00a0€',
    );
    expect(one, findsNothing);
    await tester.tap(many);
    await tester.pumpAndSettle();
    expect(find.text('13 décembre 2026'), findsOneWidget);
    expect(find.text('Hors semaine'), findsNothing);
    await tester.tap(find.text('Livre'));
    await tester.pump();
    expect(opened, ['Livre']);
    expect(
      Focus.of(tester.element(find.text('Livre'))).hasPrimaryFocus,
      isTrue,
    );
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(many).getSemanticsData().flagsCollection.isFocused,
      Tristate.isTrue,
    );
    await tester.tap(find.text('Voir tout le mois'));
    await tester.pumpAndSettle();
    expect(find.text('31'), findsOneWidget);
    await tester.tap(one);
    await tester.pump();
    expect(opened, ['Livre', 'Hors semaine']);
    await tester.tap(find.text('Replier le mois'));
    await tester.pumpAndSettle();
    now = DateTime(2026, 12, 14);
    await tester.pump(const Duration(seconds: 1));
    await pumpUntilIdle(tester);
    expect(find.text('14'), findsOneWidget);
    expect(many, findsNothing);
    await tester.drag(find.text('14'), const Offset(-96, 4));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('18 janvier 2027 ·')), findsOneWidget);
    await tester.tap(find.text('Voir tout le mois'));
    await tester.pumpAndSettle();
    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Voir tout le mois'), findsOneWidget);
    expect(find.text('14'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('empty month shows total, add action and both empty panels', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    expect(find.text('Aucune précommande ce mois-ci.'), findsOneWidget);
    expect(find.text('Aucune ce mois-ci.'), findsOneWidget);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsOneWidget);
    expect(find.text('00'), findsNWidgets(2));

    expect(
      tester.getBottomRight(find.text('0,00\u00a0€')).dy,
      lessThanOrEqualTo(844),
    );
    expect(
      tester.getBottomRight(find.bySemanticsLabel('Ajouter une dépense')).dy,
      lessThanOrEqualTo(844),
    );

    await disposeApp(tester);
  });

  testWidgets('lists the month in save order and opens a saved payment', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Début décembre',
        amountCents: 120,
        date: DateTime(2026, 12, 1),
      );
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 12),
      );
      await store!.addPayment(
        name: 'Fin décembre',
        amountCents: 800,
        date: DateTime(2026, 12, 31),
      );
      await store!.addPayment(
        name: 'Janvier',
        amountCents: 500,
        date: DateTime(2027, 1, 1),
      );
    });

    LedgerExpense? openedExpense;
    var openCount = 0;
    final pendingOpen = Completer<void>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onOpenExpense: (store, expense, onChanged) {
          openedExpense = expense;
          openCount++;
          return pendingOpen.future;
        },
      ),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('21,70\u00a0€'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('Janvier'), findsNothing);
    expect(find.text('03'), findsOneWidget);
    expect(find.text('Paiement'), findsNWidgets(3));

    final debut = tester.getTopLeft(find.text('1 déc.'));
    final cafe = tester.getTopLeft(find.text('12 déc.'));
    final fin = tester.getTopLeft(find.text('31 déc.'));
    expect(debut.dy, lessThan(cafe.dy));
    expect(cafe.dy, lessThan(fin.dy));

    await tester.tap(find.text('Café'));
    await tester.pump();

    expect(openCount, 1);
    expect(openedExpense?.name, 'Café');
    expect(openedExpense?.amountCents, 1250);
    expect(openedExpense?.date, DateTime.utc(2026, 12, 12));

    // A second tap while the detail route is still open must not open it again.
    await tester.tap(find.text('Café'));
    await tester.pump();
    expect(openCount, 1);

    // Once the detail closes, the same row can be opened again.
    pendingOpen.complete();
    await tester.pump();
    await tester.tap(find.text('Café'));
    await tester.pump();
    expect(openCount, 2);

    await disposeApp(tester);
  });

  testWidgets('refreshes the month when the add route returns a payment', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    final addResult = Completer<bool?>();
    PaymentStore? addStore;
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (openedWith) {
          addStore = openedWith;
          return addResult.future;
        },
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Ajouter une dépense'));
    await tester.pump();
    expect(addStore, same(store));

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 12),
      );
    });
    addResult.complete(true);
    await pumpUntilIdle(tester);

    expect(find.text('Café'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
    expect(find.text('Fiche enregistrée.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Fiche enregistrée.'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('does not reload the month when the add route is cancelled', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    final addResult = Completer<bool?>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (_) => addResult.future,
      ),
    );
    await pumpUntilIdle(tester);

    await tester.tap(find.bySemanticsLabel('Ajouter une dépense'));
    await tester.pump();

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 12),
      );
    });
    addResult.complete(null);
    await pumpUntilIdle(tester);

    expect(find.text('Café'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    expect(find.text('Fiche enregistrée.'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('rolls to the next month at the local month boundary', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    var now = DateTime(2026, 12, 31, 23, 59, 59);
    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => now),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Train',
        amountCents: 800,
        date: DateTime(2027, 1, 1),
      );
    });

    now = DateTime(2027, 1, 1, 0, 0, 0, 100);
    await tester.pump(const Duration(seconds: 2));
    await pumpUntilIdle(tester);

    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Train'), findsOneWidget);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));

    await disposeApp(tester);
  });

  testWidgets('re-reads the current month when the app resumes', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    var now = DateTime(2026, 12, 12);
    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => now),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Train',
        amountCents: 800,
        date: DateTime(2027, 1, 1),
      );
    });
    now = DateTime(2027, 1, 1, 8);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilIdle(tester);

    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Train'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('a newer read supersedes a stale pending snapshot', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate();
    await openGatedStore(tester, gate);

    final addResult = Completer<bool?>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (_) => addResult.future,
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Ajouter une dépense'));
    await tester.pump();

    // Resume starts a read that snapshots the still-empty month and stays
    // pending while the subscription is committed.
    gate.hold = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilCaptures(tester, gate, 1);

    await tester.runAsync(() async {
      await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Netflix',
        amountCents: 1250,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2026, 12, 12),
      );
    });
    addResult.complete(true);
    await tester.pump();
    await pumpUntilCaptures(tester, gate, 2);

    // Release the newest post-save refresh (B) first: it applies fresh rows.
    expect(gate.releaseAt(1), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));

    // The stale resume snapshot (A) completing late must not revert the saved
    // state.
    expect(gate.releaseAt(0), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));

    await disposeApp(tester);
  });

  testWidgets(
    'a committed detail write hides stale rows until its read lands',
    (tester) async {
      setSurface(tester, const Size(390, 844));
      final gate = _ReadGate();
      await openGatedStore(tester, gate);

      late Payment seeded;
      await tester.runAsync(() async {
        seeded = await store!.addPayment(
          name: 'Café',
          amountCents: 1250,
          date: DateTime(2026, 12, 12),
        );
      });

      Future<void> Function()? onChanged;
      final detailOpen = Completer<void>();
      await tester.pumpWidget(
        buildApp(
          openStore: () async => store!,
          now: () => DateTime(2026, 12, 12),
          onOpenExpense: (openedStore, expense, changed) {
            onChanged = changed;
            return detailOpen.future;
          },
        ),
      );
      await pumpUntilIdle(tester);
      expect(find.text('Café'), findsOneWidget);
      expect(find.text('12,50\u00a0€'), findsNWidgets(2));

      // A resume read snapshots the pre-edit month and stays pending.
      gate.hold = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpUntilCaptures(tester, gate, 1);

      await tester.tap(find.text('Café'));
      await tester.pump();

      await tester.runAsync(() async {
        await store!.updatePayment(
          payment: seeded,
          name: 'Café',
          amountCents: 1525,
          date: DateTime(2026, 12, 12),
        );
      });

      unawaited(onChanged!());
      await pumpUntilCaptures(tester, gate, 2);

      // Home drops the pre-edit snapshot instead of showing it while loading.
      expect(find.text('Chargement…'), findsOneWidget);
      expect(find.text('Café'), findsNothing);
      expect(find.text('12,50\u00a0€'), findsNothing);

      // Closing Detail while the post-write read is pending keeps them hidden.
      detailOpen.complete();
      await tester.pump();
      expect(find.text('Café'), findsNothing);
      expect(find.text('12,50\u00a0€'), findsNothing);

      // The stale resume snapshot completing late cannot restore them.
      expect(gate.releaseAt(0), isTrue);
      await pumpUntilIdle(tester);
      expect(find.text('Chargement…'), findsOneWidget);
      expect(find.text('Café'), findsNothing);
      expect(find.text('12,50\u00a0€'), findsNothing);

      // The post-write read renders the committed rows and total.
      expect(gate.releaseNext(), isTrue);
      await pumpUntilIdle(tester);
      expect(find.text('Chargement…'), findsNothing);
      expect(find.text('Café'), findsOneWidget);
      expect(find.text('15,25\u00a0€'), findsNWidgets(2));
      expect(
        Focus.of(tester.element(find.text('Café'))).hasPrimaryFocus,
        isTrue,
      );
      await disposeApp(tester);
    },
  );

  testWidgets('keeps add unavailable during the initial read', (tester) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate()..hold = true;
    await openGatedStore(tester, gate);

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilCaptures(tester, gate, 1);

    expect(find.bySemanticsLabel('Ajouter une dépense'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsNothing);

    expect(gate.releaseNext(), isTrue);
    await pumpUntilIdle(tester);

    expect(find.bySemanticsLabel('Ajouter une dépense'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('arms the boundary before the first query completes', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate()..hold = true;
    await openGatedStore(tester, gate);

    var now = DateTime(2026, 12, 31, 23, 59, 59);
    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => now),
    );
    await pumpUntilCaptures(tester, gate, 1);
    // The capture landed after the gate's last frame; one more pump lifts
    // the blank language-loading gate and shows the pending month.
    await tester.pump();
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsNothing);

    now = DateTime(2027, 1, 1, 0, 0, 1);
    await tester.pump(const Duration(seconds: 2));
    await pumpUntilCaptures(tester, gate, 2);
    expect(find.text('Janvier 2027'), findsOneWidget);

    // The stale December completion must not put December back.
    expect(gate.releaseAt(0), isTrue);
    await tester.pump();
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Décembre 2026'), findsNothing);

    expect(gate.releaseNext(), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('stays on the old month while backgrounded, then resumes', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    var now = DateTime(2026, 12, 31, 23, 59, 58);
    final opener = Completer<PaymentStore>();
    await tester.pumpWidget(
      buildApp(openStore: () => opener.future, now: () => now),
    );
    await tester.pump();

    // Backgrounded before the store opens: the blank language-loading gate
    // shows neither month while paused, and no frame rolls the month over.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    opener.complete(store);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsNothing);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsNothing);

    now = DateTime(2027, 1, 1, 0, 0, 5);
    await tester.pump(const Duration(seconds: 10));
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsNothing);
    expect(find.text('Janvier 2027'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('browses adjacent months and resets to the live month', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Novembre',
        amountCents: 900,
        date: DateTime(2026, 11, 4),
      );
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 12),
      );
      await store!.addPayment(
        name: 'Janvier',
        amountCents: 500,
        date: DateTime(2027, 1, 6),
      );
    });

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    expect(find.text('Café'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsNothing);
    expect(_todayColor(tester), HaloColors.light.lacquer);
    expect(
      tester.widget<Text>(find.text('Décembre 2026')).style!.color,
      HaloColors.light.ink,
    );

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('Novembre'), findsOneWidget);
    expect(find.text('Café'), findsNothing);
    expect(find.text('9,00\u00a0€'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsNothing,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Novembre 2026')).style!.color,
      HaloColors.light.ink,
    );
    expect(find.byKey(const ValueKey('shelf-today')), findsNothing);
    expect(_monthControl('Mois en cours'), findsOneWidget);
    expect(
      tester.getBottomRight(find.bySemanticsLabel('Ajouter une dépense')).dy,
      lessThanOrEqualTo(844),
    );

    // Stepping back onto the live month follows the clock again.
    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    expect(_monthControl('Mois en cours'), findsNothing);

    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Janvier'), findsOneWidget);
    expect(find.text('5,00\u00a0€'), findsNWidgets(2));

    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('Novembre'), findsNothing);
    expect(_monthControl('Mois en cours'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('month controls keep focus, expose 44px targets and announce', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);

    final heading = find.bySemanticsLabel('Décembre 2026');
    expect(heading, findsOneWidget);
    expect(find.byType(Tooltip), findsNWidgets(2));
    expect(
      tester
          .getSemantics(heading)
          .getSemanticsData()
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    expect(tester.getSemantics(heading).getSemanticsData().headingLevel, 1);

    final previous = find.bySemanticsLabel('Mois précédent');
    expect(previous, findsOneWidget);
    expect(tester.getSize(previous).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(previous).height, greaterThanOrEqualTo(44));
    final next = find.bySemanticsLabel('Mois suivant');
    expect(next, findsOneWidget);
    expect(tester.getSize(next).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(next).height, greaterThanOrEqualTo(44));

    Tristate isFocused(Finder finder) => tester
        .getSemantics(finder)
        .getSemanticsData()
        .flagsCollection
        .isFocused;

    final titleFocus = find.byKey(const ValueKey('home-month-title-focus'));
    expect(tester.widget<Focus>(titleFocus).focusNode!.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(isFocused(previous), Tristate.isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(isFocused(previous), Tristate.isTrue);
    expect(find.byType(Tooltip), findsNWidgets(3));

    final reset = find.bySemanticsLabel('Mois en cours');
    expect(reset, findsOneWidget);
    expect(tester.getSize(reset).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(reset).height, greaterThanOrEqualTo(44));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(isFocused(next), Tristate.isTrue);

    // The reset control sits immediately before the arrows.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(isFocused(previous), Tristate.isTrue);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(isFocused(reset), Tristate.isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsNothing);
    expect(tester.widget<Focus>(titleFocus).focusNode!.hasFocus, isTrue);

    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('a pinned month survives resume and month rollover', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Novembre',
        amountCents: 900,
        date: DateTime(2026, 11, 4),
      );
    });

    var now = DateTime(2026, 12, 31, 23, 59, 59);
    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => now),
    );
    await pumpUntilIdle(tester);
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);

    // The device month rolls over, but the pinned month must stay.
    now = DateTime(2027, 1, 1, 0, 0, 1);
    await tester.pump(const Duration(seconds: 2));
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('Décembre 2026'), findsNothing);

    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Novembre 2026'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('a pinned future month stays pinned when the clock reaches it', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Janvier',
        amountCents: 500,
        date: DateTime(2027, 1, 4),
      );
      await store!.addPayment(
        name: 'Février',
        amountCents: 700,
        date: DateTime(2027, 2, 3),
      );
    });

    var now = DateTime(2026, 12, 31, 23, 59, 59);
    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => now),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Décembre 2026')).style!.color,
      HaloColors.light.ink,
    );
    expect(_todayColor(tester), HaloColors.light.lacquer);

    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Janvier'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsNothing,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Janvier 2027')).style!.color,
      HaloColors.light.ink,
    );
    expect(find.byKey(const ValueKey('shelf-today')), findsNothing);

    // The clock enters the pinned month: the pin must survive the rollover.
    now = DateTime(2027, 1, 1, 0, 0, 1);
    await tester.pump(const Duration(seconds: 2));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Février 2027'), findsNothing);
    expect(_monthControl('Mois en cours'), findsOneWidget);
    // The spoken label, not only the color, marks the calendar month.
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')), findsNothing);
    expect(
      tester.widget<Text>(find.text('Janvier 2027')).style!.color,
      HaloColors.light.ink,
    );
    // The solid cue belongs to the calendar month even while the pin keeps
    // the arrows in place.
    expect(_todayColor(tester), HaloColors.light.lacquer);

    // A later rollover still keeps the same pinned month.
    now = DateTime(2027, 2, 1, 0, 0, 1);
    await tester.pump(const Duration(days: 32));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Février 2027'), findsNothing);
    expect(_monthControl('Mois en cours'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsNothing,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Janvier 2027')).style!.color,
      HaloColors.light.ink,
    );
    expect(find.byKey(const ValueKey('shelf-today')), findsNothing);

    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Février 2027'), findsOneWidget);
    expect(find.text('Février'), findsOneWidget);
    expect(find.text('Janvier'), findsNothing);
    expect(_monthControl('Mois en cours'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.text('Février 2027')).style!.color,
      HaloColors.light.ink,
    );
    expect(_todayColor(tester), HaloColors.light.lacquer);

    await disposeApp(tester);
  });

  testWidgets('a pinned month survives a failed read and its retry', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate();
    await openBrokenTestStore(tester, gate);

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Impossible de charger les dépenses.'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsOneWidget);

    await tester.runAsync(() async {
      final raw = await databaseFactoryFfi.openDatabase(
        '${tempDirectory!.path}/tana.db',
      );
      await raw.execute('ALTER TABLE payments ADD COLUMN amount_cents INTEGER');
      await raw.close();
    });

    await tester.tap(find.text('Réessayer'));
    await pumpUntilIdle(tester);
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('a pinned month keeps its rows after an add save', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Novembre',
        amountCents: 900,
        date: DateTime(2026, 11, 4),
      );
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 12),
      );
    });

    final addResult = Completer<bool?>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (_) => addResult.future,
      ),
    );
    await pumpUntilIdle(tester);
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(find.text('9,00\u00a0€'), findsNWidgets(2));

    await tester.tap(find.bySemanticsLabel('Ajouter une dépense'));
    await tester.pump();
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Train',
        amountCents: 800,
        date: DateTime(2026, 12, 12),
      );
    });
    addResult.complete(true);
    await pumpUntilIdle(tester);

    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('Train'), findsNothing);
    expect(find.text('9,00\u00a0€'), findsNWidgets(2));

    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Train'), findsOneWidget);
    expect(find.text('20,50\u00a0€'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('a stale month read cannot replace a newer selection', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate();
    await openGatedStore(tester, gate);

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Novembre',
        amountCents: 900,
        date: DateTime(2026, 11, 4),
      );
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 12),
      );
    });

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Café'), findsOneWidget);

    gate.hold = true;
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pump();
    await pumpUntilCaptures(tester, gate, 1);
    expect(find.text('Novembre 2026'), findsOneWidget);
    expect(find.text('Chargement…'), findsOneWidget);
    expect(find.text('Café'), findsNothing);
    expect(find.text('12,50\u00a0€'), findsNothing);

    await tester.tap(_monthControl('Mois suivant'));
    await tester.pump();
    await pumpUntilCaptures(tester, gate, 2);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Chargement…'), findsOneWidget);

    // The newer December read applies first; the stale November one is
    // ignored even though it resolves later.
    expect(gate.releaseAt(1), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));

    expect(gate.releaseAt(0), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('Novembre'), findsNothing);
    expect(find.text('Chargement…'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('disables the previous arrow at the first supported month', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(1, 1, 5)),
    );
    await pumpUntilIdle(tester);

    expect(
      find.bySemanticsLabel(formatPaymentMonth(DateTime(1, 1), _fr)),
      findsOneWidget,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Mois précédent'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isFalse,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Mois suivant'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );

    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('disables the next arrow at the last supported month', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(9999, 12, 5)),
    );
    await pumpUntilIdle(tester);

    expect(
      find.bySemanticsLabel(formatPaymentMonth(DateTime(9999, 12), _fr)),
      findsOneWidget,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Mois précédent'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Mois suivant'))
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isFalse,
    );

    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('month navigation reaches saved entries beyond 2100', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Fiche future',
        amountCents: 500,
        date: DateTime(2101, 1, 3),
      );
    });
    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(2100, 12, 5)),
    );
    await pumpUntilIdle(tester);

    await tester.tap(find.bySemanticsLabel('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2101'), findsOneWidget);
    expect(find.text('Fiche future'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Mois précédent'));
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2100'), findsOneWidget);
    expect(find.text('Fiche future'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('month navigation fits a 320x640 screen', (tester) async {
    setSurface(tester, const Size(320, 640));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 6, 12),
      );
    });

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(2026, 6, 12)),
    );
    await pumpUntilIdle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Juin 2026'), findsOneWidget);
    expect(
      tester.getBottomRight(find.text('12,50\u00a0€').first).dy,
      lessThanOrEqualTo(640),
    );
    expect(
      tester.getBottomRight(find.bySemanticsLabel('Ajouter une dépense')).dy,
      lessThanOrEqualTo(640),
    );

    final eyebrowTop = tester
        .getTopLeft(find.bySemanticsLabel(RegExp('Total du mois en cours')))
        .dy;

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Mai 2026'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsNothing,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')),
      findsOneWidget,
    );
    final reset = _monthControl('Mois en cours');
    expect(reset, findsOneWidget);
    // The reset control lives in the heading row, never in a block of its own.
    expect(
      tester.getCenter(reset).dy,
      tester.getCenter(find.bySemanticsLabel('Réglages')).dy,
    );
    // The test font wraps the title when the reset appears, so the month block
    // may grow by at most one wrapped line, never by a 44 px control row.
    expect(
      tester
              .getTopLeft(find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')))
              .dy -
          eyebrowTop,
      lessThan(24),
    );
    expect(
      tester.getBottomRight(find.bySemanticsLabel('Ajouter une dépense')).dy,
      lessThanOrEqualTo(640),
    );

    await disposeApp(tester);
  });

  testWidgets('resetting the month keeps the total and arrows in place', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(2026, 6, 12)),
    );
    await pumpUntilIdle(tester);
    expect(find.text('Juin 2026'), findsOneWidget);

    final eyebrowTop = tester
        .getTopLeft(find.bySemanticsLabel(RegExp('Total du mois en cours')))
        .dy;
    final nextRight = tester.getRect(_monthControl('Mois suivant')).right;

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(find.text('Mai 2026'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsOneWidget);
    expect(
      tester
          .getTopLeft(find.bySemanticsLabel(RegExp(r'Total du mois [0-9]')))
          .dy,
      eyebrowTop,
    );
    expect(tester.getRect(_monthControl('Mois suivant')).right, nextRight);

    await disposeApp(tester);
  });

  testWidgets('pinned month heading survives large text at 320x640', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    await openTestStore(tester);

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 6, 12),
        textScale: 1.3,
      ),
    );
    await pumpUntilIdle(tester);

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await pumpUntilIdle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Mai 2026'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsOneWidget);

    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Juin 2026'), findsOneWidget);
    expect(_monthControl('Mois en cours'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('a failed read shows retry and a later retry recovers', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate();
    await openBrokenTestStore(tester, gate);

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Impossible de charger les dépenses.'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Réglages'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('Impossible de charger les dépenses.'), findsOneWidget);

    await tester.runAsync(() async {
      // A distinct factory keeps this repair connection separate from the
      // store connection owned by the Home widget.
      final raw = await databaseFactoryFfi.openDatabase(
        '${tempDirectory!.path}/tana.db',
      );
      await raw.execute('ALTER TABLE payments ADD COLUMN amount_cents INTEGER');
      await raw.close();
    });

    // The retry clears the failed state and cached data: loading, no Add.
    gate.hold = true;
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(find.text('Impossible de charger les dépenses.'), findsNothing);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsNothing);
    await pumpUntilCaptures(tester, gate, 1);

    expect(gate.releaseNext(), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsOneWidget);

    await disposeApp(tester);
  });

  const includedNote = 'Précommandes du mois incluses.';
  const excludedNote = 'Précommandes du mois exclues.';
  const withPreorders = 'Avec précommandes';
  const withoutPreorders = 'Sans précommandes';
  const splitByDate = 'À ce jour et à venir';
  late final settings = find.bySemanticsLabel('Réglages');

  Finder totalRadio(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((widget) => widget is RawRadio),
  );

  void expectPreference(WidgetTester tester, String selected) {
    for (final label in [withPreorders, withoutPreorders, splitByDate]) {
      final data = tester.getSemantics(totalRadio(label)).getSemanticsData();
      expect(
        data.flagsCollection.isChecked,
        label == selected ? CheckedState.isTrue : CheckedState.isFalse,
        reason: label,
      );
    }
  }

  void expectSplit(String toDate, String upcoming) {
    for (final (label, amount) in [
      ('À ce jour', toDate),
      ('À venir', upcoming),
    ]) {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(Wrap),
      );
      expect(
        find.descendant(of: row, matching: find.text('$amount\u00a0€')),
        findsOneWidget,
      );
    }
  }

  for (final language in [true, false]) {
    final stage = language ? 'language' : 'ledger preferences';
    for (final unmount in [false, true]) {
      testWidgets(
        unmount
            ? 'closes the connection if Home unmounts while reading $stage'
            : 'closes a failed $stage read and retries with a new connection',
        (tester) async {
          await openTestStore(tester);
          final path = '${tempDirectory!.path}/tana.db';
          await tester.runAsync(() async {
            await store!.setLedgerPreferences(excludePreorders);
            await store!.setLanguage(AppLanguage.fr);
            await store!.close();
            store = null;
          });
          _systemLocale(tester, const Locale('en', 'US'));
          final pending = Completer<void>();
          final preferences = _PreferenceGate();
          if (language) {
            preferences.languageRead = pending;
          } else {
            preferences.read = pending;
          }
          final factory = _GatedDatabaseFactory(
            databaseFactoryFfiNoIsolate,
            _ReadGate(),
            preferences: preferences,
          );
          await tester.runAsync(() async {
            store = await PaymentStore.open(factory: factory, path: path);
          });
          await tester.pumpWidget(
            MainApp(
              openStore: () async => store!,
              now: () => DateTime(2026, 12, 12),
            ),
          );
          await pumpUntilIdle(tester);
          expect(preferences.languageReads, 1);
          expect(preferences.reads, language ? 0 : 1);
          final unadopted = factory.lastOpened;
          expect(unadopted.isOpen, isTrue);
          expect(find.text(includedNote), findsNothing);
          expect(find.text(excludedNote), findsNothing);
          void expectBlankHome() {
            expect(find.byType(Text), findsNothing);
            for (final label in [
              'Settings',
              'Réglages',
              'Add an expense',
              'Ajouter une dépense',
            ]) {
              expect(find.bySemanticsLabel(label), findsNothing);
            }
          }

          final fold = find.widgetWithText(TextButton, 'Voir tout le mois');
          if (language) {
            expectBlankHome();
          } else {
            expect(tester.widget<TextButton>(fold).onPressed, isNull);
            await tester.tap(settings);
            await tester.pump();
            expect(find.byType(SettingsPage), findsNothing);
          }

          if (unmount) {
            await disposeApp(tester);
            pending.complete();
            await pumpUntilIdle(tester);
            expect(unadopted.isOpen, isFalse);
          } else {
            pending.completeError(StateError('preference unavailable'));
            await pumpUntilIdle(tester);
            expect(unadopted.isOpen, isFalse);
            expect(
              find.text(
                language
                    ? 'Could not load expenses.'
                    : 'Impossible de charger les dépenses.',
              ),
              findsOneWidget,
            );
            expect(find.text(includedNote), findsNothing);

            final retryLanguage = Completer<void>();
            preferences.languageRead = retryLanguage;
            preferences.read = null;
            await tester.runAsync(() async {
              store = await PaymentStore.open(factory: factory, path: path);
            });
            await tester.tap(find.text(language ? 'Retry' : 'Réessayer'));
            await pumpUntilIdle(tester);
            expect(preferences.languageReads, 2);
            expectBlankHome();
            retryLanguage.complete();
            await pumpUntilIdle(tester);
            expect(preferences.reads, language ? 1 : 2);
            expect(tester.widget<TextButton>(fold).onPressed, isNotNull);
            expect(find.text(excludedNote), findsOneWidget);
            expect(
              find.bySemanticsLabel('Ajouter une dépense'),
              findsOneWidget,
            );
            await disposeApp(tester);
          }
        },
      );
    }
  }

  testWidgets('a pending setting blocks Back and repeat taps, then retries', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    final semantics = tester.ensureSemantics();
    final monthReads = _ReadGate();
    final preferences = _PreferenceGate();
    DateTime now() => DateTime(2026, 12, 12);
    await openGatedStore(
      tester,
      monthReads,
      now: now,
      preferences: preferences,
    );
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Carnet',
        amountCents: 1700,
        date: DateTime(2026, 12, 31),
        isPreorder: true,
      );
    });
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: now,
        textScale: 1.6,
        themeMode: ThemeMode.dark,
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text(includedNote), findsOneWidget);

    monthReads.hold = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilCaptures(tester, monthReads, 1);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    Future<void> failThenRetry(String from, String to) async {
      final original = totalRadio(from);
      final target = totalRadio(to);
      await tester.ensureVisible(totalRadio(withPreorders));
      await tester.pumpAndSettle();
      expectPreference(tester, from);
      expect(tester.getSize(original).height, greaterThanOrEqualTo(44));
      expect(
        tester.getRect(original).intersect(const Rect.fromLTWH(0, 0, 320, 640)),
        tester.getRect(original),
      );
      final focus = Focus.of(tester.element(find.text(from)));
      focus.requestFocus();
      await tester.pumpAndSettle();
      final writes = preferences.writes;
      final write = Completer<void>();
      preferences.write = write;
      final openSources = tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Sources'),
          )
          .onPressed!;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      openSources();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retour'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.tapAt(tester.getCenter(target));
      await tester.pumpAndSettle();
      expect(preferences.writes, writes + 1);
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.byType(SourcesPage), findsNothing);
      expectPreference(tester, from);
      expect(focus.hasPrimaryFocus, isTrue);
      expect(
        tester
            .getSemantics(target)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isFalse,
      );

      const error = 'Impossible d’enregistrer la préférence.';
      write.completeError(StateError('write interrupted'));
      await tester.pumpAndSettle();
      expectPreference(tester, from);
      expect(focus.hasPrimaryFocus, isTrue);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(error))
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );

      final retry = Completer<void>();
      preferences.write = retry;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(preferences.writes, writes + 2);
      expectPreference(tester, from);
      expect(find.text(error), findsNothing);
      retry.complete();
      await tester.pumpAndSettle();
      expectPreference(tester, to);
      expect(Focus.of(tester.element(find.text(to))).hasPrimaryFocus, isTrue);
    }

    expect(
      find.text('Les précommandes restent visibles dans « À recevoir ».'),
      findsOneWidget,
    );
    await failThenRetry(withPreorders, withoutPreorders);

    await tester.ensureVisible(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-settings');
    expect(find.text(excludedNote), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    expect(find.text('Carnet'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await failThenRetry(withoutPreorders, splitByDate);
    expect(find.text(excludedNote), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    expectSplit('0,00', '0,00');
    expect(monthReads.captured, 1);
    expect(monthReads.releaseNext(), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text(excludedNote), findsOneWidget);
    expectSplit('0,00', '0,00');
    expect(find.text('Carnet'), findsOneWidget);
    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('source writes guard both routes before the next frame', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final writes = _SourceWriteGate();
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_sources_');
      store = await PaymentStore.open(
        factory: _GatedDatabaseFactory(
          databaseFactoryFfiNoIsolate,
          _ReadGate(),
          sourceWrites: writes,
        ),
        path: '${tempDirectory!.path}/tana.db',
      );
    });
    registerStoreCleanup();
    addTearDown(() {
      for (final gate in [writes.insert, writes.delete]) {
        if (!gate.isCompleted) gate.complete();
      }
    });
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final sources = find.text('Sources');
    await tester.ensureVisible(sources);
    await tester.pumpAndSettle();
    await tester.tap(sources);
    await tester.pumpAndSettle();

    final create = find.text('Créer une source');
    await tester.tap(create);
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final submit = find.widgetWithText(TextButton, 'Créer');
    final cancel = find.widgetWithText(TextButton, 'Annuler');
    final name = find.byType(TextField);
    await tester.enterText(name, 'Atelier Tana');
    await tester.tap(submit);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: 'Un autre nom'),
    );
    await tester.tap(submit);
    await tester.tap(cancel);
    await tester.tapAt(const Offset(12, 12));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(tester.widget<TextField>(name).readOnly, isTrue);
    expect(find.text('Atelier Tana'), findsOneWidget);
    expect(writes.inserts, 1);
    expect(find.text('Source créée.'), findsNothing);

    final firstInsert = writes.insert;
    writes.insert = Completer<void>();
    firstInsert.completeError(StateError('insert interrupted'));
    await tester.pumpAndSettle();
    expect(find.text('Impossible de créer la source.'), findsOneWidget);
    expect(find.text('Atelier Tana'), findsOneWidget);
    expect(tester.widget<TextField>(name).readOnly, isFalse);
    expect(tester.widget<TextField>(name).focusNode!.hasPrimaryFocus, isTrue);
    await tester.tap(submit);
    expect(writes.inserts, 2);

    writes.insert.complete();
    await pumpUntilIdle(tester);
    expect(dialog, findsNothing);
    expect(find.text('Source créée.'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-create');
    final remove = find.widgetWithText(TextButton, 'Supprimer');
    await tester.tap(remove);
    await tester.pumpAndSettle();
    final confirm = find.descendant(
      of: dialog,
      matching: find.widgetWithText(TextButton, 'Supprimer'),
    );
    await tester.tap(confirm);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(writes.deletes, 1);
    expect(find.byType(SourcesPage), findsOneWidget);
    expect(dialog, findsNothing);
    expect(find.text('Atelier Tana'), findsOneWidget);
    await tester.tap(find.text('Retour'));
    await tester.tap(create);
    await tester.tap(remove);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SourcesPage), findsOneWidget);
    expect(dialog, findsNothing);
    expect(writes.inserts, 2);
    expect(writes.deletes, 1);
    expect(find.text('Source supprimée.'), findsNothing);

    final firstDelete = writes.delete;
    writes.delete = Completer<void>();
    firstDelete.completeError(StateError('delete interrupted'));
    await tester.pumpAndSettle();
    expect(find.text('Impossible de supprimer la source.'), findsOneWidget);
    expect(
      tester.widget<TextButton>(remove).focusNode!.hasPrimaryFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(writes.deletes, 2);

    writes.delete.complete();
    await pumpUntilIdle(tester);
    expect(find.text('Source supprimée.'), findsOneWidget);
    expect(find.text('Atelier Tana'), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-create');
    await disposeApp(tester);
  });

  testWidgets('favorite writes guard the row before the next frame', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    final semantics = tester.ensureSemantics();
    final writes = _SourceWriteGate();
    const longName = 'Atelier des collectionneurs de cartes postales';
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_favorite_');
      store = await PaymentStore.open(
        factory: _GatedDatabaseFactory(
          databaseFactoryFfiNoIsolate,
          _ReadGate(),
          sourceWrites: writes,
        ),
        path: '${tempDirectory!.path}/tana.db',
      );
    });
    registerStoreCleanup();
    addTearDown(() {
      for (final gate in [writes.insert, writes.delete, writes.update]) {
        if (!gate.isCompleted) gate.complete();
      }
    });

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);
    await tester.tap(find.bySemanticsLabel('Réglages'));
    await tester.pumpAndSettle();
    final sourcesEntry = find.text('Sources');
    await tester.ensureVisible(sourcesEntry);
    await tester.pumpAndSettle();
    await tester.tap(sourcesEntry);
    await tester.pumpAndSettle();

    writes.insert.complete();
    await tester.tap(find.text('Créer une source'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), longName);
    await tester.tap(find.widgetWithText(TextButton, 'Créer'));
    await pumpUntilIdle(tester);

    const addLabel = 'Ajouter $longName aux favoris';
    const removeLabel = 'Retirer $longName des favoris';
    Finder starNode(String label) => find.bySemanticsLabel(label);
    starData(String label) =>
        tester.getSemantics(starNode(label)).getSemanticsData();

    expect(starNode(addLabel), findsOneWidget);
    await tester.ensureVisible(starNode(addLabel));
    await tester.pumpAndSettle();
    expect(find.text('Favoris'), findsNothing);
    expect(find.text('Mes sources'), findsOneWidget);
    expect(starData(addLabel).flagsCollection.isToggled, Tristate.isFalse);

    // The long wrapping name leaves room for the trailing favorite control.
    final nameRect = tester.getRect(find.text(longName));
    final starRect = tester.getRect(starNode(addLabel));
    expect(
      tester
          .renderObject<RenderParagraph>(find.text(longName))
          .didExceedMaxLines,
      isFalse,
    );
    expect(nameRect.right, lessThanOrEqualTo(starRect.left));
    expect(starRect.left, greaterThanOrEqualTo(0));
    expect(starRect.right, lessThanOrEqualTo(320));
    expect(starRect.bottom, lessThanOrEqualTo(640));
    expect(starData(addLabel).hasAction(SemanticsAction.tap), isTrue);

    var tabs = 0;
    while (tabs < 40 &&
        starData(addLabel).flagsCollection.isFocused != Tristate.isTrue) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      tabs++;
    }
    expect(
      starData(addLabel).flagsCollection.isFocused,
      Tristate.isTrue,
      reason: 'star focus',
    );

    // One write, then a repeat activation and system Back before the frame.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.binding.handlePopRoute();
    expect(writes.updates, 1);
    await tester.pump();
    expect(find.byType(SourcesPage), findsOneWidget);
    expect(writes.updates, 1);
    expect(find.text('Favoris'), findsNothing);
    expect(find.text('Mes sources'), findsOneWidget);
    expect(starData(addLabel).flagsCollection.isToggled, Tristate.isFalse);
    expect(starData(addLabel).flagsCollection.isEnabled, Tristate.isFalse);
    expect(starData(addLabel).hasAction(SemanticsAction.tap), isFalse);
    final createButton = tester.widget<HaloPrimaryButton>(
      find.ancestor(
        of: find.text('Créer une source'),
        matching: find.byType(HaloPrimaryButton),
      ),
    );
    expect(createButton.onPressed, isNull);
    expect(
      tester.widget<HaloPageHeader>(find.byType(HaloPageHeader)).onBack,
      isNull,
    );
    await tester.ensureVisible(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(find.byType(SourcesPage), findsOneWidget);
    expect(writes.updates, 1);
    expect(starData(addLabel).flagsCollection.isToggled, Tristate.isFalse);

    // The failed write keeps the confirmed state and restores star focus.
    final firstUpdate = writes.update;
    writes.update = Completer<void>();
    firstUpdate.completeError(StateError('favorite interrupted'));
    await tester.pumpAndSettle();
    expect(find.text('Impossible de modifier les favoris.'), findsOneWidget);
    expect(find.text('Favoris'), findsNothing);
    expect(find.text('Mes sources'), findsOneWidget);
    expect(starData(addLabel).flagsCollection.isToggled, Tristate.isFalse);
    expect(starData(addLabel).hasAction(SemanticsAction.tap), isTrue);
    expect(starData(addLabel).flagsCollection.isFocused, Tristate.isTrue);

    // A keyboard retry moves the row into Favoris exactly once.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(writes.updates, 2);
    writes.update.complete();
    await pumpUntilIdle(tester);
    expect(find.text('Source ajoutée aux favoris.'), findsOneWidget);
    expect(find.text('Impossible de modifier les favoris.'), findsNothing);
    expect(find.text('Favoris'), findsOneWidget);
    expect(find.text('Mes sources'), findsNothing);
    expect(find.text(longName), findsOneWidget);
    expect(starNode(removeLabel), findsOneWidget);
    expect(starData(removeLabel).flagsCollection.isToggled, Tristate.isTrue);
    expect(starData(removeLabel).hasAction(SemanticsAction.tap), isTrue);
    final favorisTop = tester.getTopLeft(find.text('Favoris')).dy;
    final nameTop = tester.getTopLeft(find.text(longName)).dy;
    final builtInTop = tester.getTopLeft(find.text('Sources intégrées')).dy;
    expect(favorisTop, lessThan(nameTop));
    expect(nameTop, lessThan(builtInTop));
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-create');
    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('logo updates guard the edit route before the next frame', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final writes = _SourceWriteGate();
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_logo_gate_');
      store = await PaymentStore.open(
        factory: _GatedDatabaseFactory(
          databaseFactoryFfiNoIsolate,
          _ReadGate(),
          sourceWrites: writes,
        ),
        path: '${tempDirectory!.path}/tana.db',
      );
      writes.insert.complete();
    });
    registerStoreCleanup();
    addTearDown(() {
      for (final gate in [writes.insert, writes.delete, writes.update]) {
        if (!gate.isCompleted) gate.complete();
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr', 'FR'),
        supportedLocales: supportedAppLocales,
        localizationsDelegates: appLocalizationsDelegates,
        theme: HaloTheme.light,
        home: SourcesPage(store: store!),
        builder: (context, child) => _withLogoAssets(child!),
      ),
    );
    await pumpUntilIdle(tester);
    await tester.tap(find.text('Créer une source'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mon serveur');
    await tester.tap(find.widgetWithText(TextButton, 'Créer'));
    await pumpUntilIdle(tester);
    expect(find.text('Mon serveur'), findsOneWidget);
    await tester.tap(find.text('Modifier le logo'));
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Modifier le logo')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Mon serveur')),
      findsOneWidget,
    );
    await tester.tap(find.text('Choisir un logo'));
    await tester.pumpAndSettle();
    expect(find.byType(SourceLogoPickerPage), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'source-logo-query');
    final query = find.descendant(
      of: find.byType(SourceLogoPickerPage),
      matching: find.byType(TextField),
    );
    await tester.enterText(query, 'jellyfin');
    await tester.pumpAndSettle();
    expect(find.text('Jellyfin'), findsOneWidget);
    await tester.tap(find.text('Jellyfin'));
    await tester.pumpAndSettle();
    expect(find.byType(SourceLogoPickerPage), findsNothing);
    expect(dialog, findsOneWidget);
    expect(writes.updates, 0);
    expect(find.byType(SourceLogoImage), findsOneWidget);
    expect(find.text('Changer le logo'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');

    final submit = _buttonAction(tester, 'Enregistrer');
    final cancel = _buttonAction(tester, 'Annuler');
    final launcherButton = _buttonAction(tester, 'Changer le logo');
    final removeLogo = _buttonAction(tester, 'Retirer le logo');
    expect(submit, isNotNull);
    expect(cancel, isNotNull);
    expect(launcherButton, isNotNull);
    expect(removeLogo, isNotNull);
    await tester.tap(find.text('Changer le logo'));
    await tester.pumpAndSettle();
    await tester.enterText(query, 'debian');
    await tester.pumpAndSettle();
    expect(find.text('Debian'), findsOneWidget);
    await tester.ensureVisible(find.text('Debian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Debian'));
    submit!();
    cancel!();
    launcherButton!();
    removeLogo!();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SourceLogoPickerPage), findsNothing);
    expect(dialog, findsOneWidget);
    expect(writes.updates, 0);
    expect(find.byType(SourceLogoImage), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');

    final firstUpdate = writes.update;
    await tester.tap(find.text('Enregistrer'));
    _buttonAction(tester, 'Enregistrer')!();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(writes.updates, 1);
    expect(dialog, findsOneWidget);
    expect(find.text('Impossible de modifier le logo.'), findsNothing);

    firstUpdate.completeError(StateError('update interrupted'));
    await tester.pumpAndSettle();
    expect(find.text('Impossible de modifier le logo.'), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('Mon serveur')),
      findsOneWidget,
    );
    expect(find.text('Changer le logo'), findsOneWidget);
    expect(
      tester.widget<SourceLogoImage>(find.byType(SourceLogoImage)).logo,
      SourceLogo.debian,
    );

    writes.update = Completer<void>();
    await tester.tap(find.text('Enregistrer'));
    expect(writes.updates, 2);
    writes.update.complete();
    await pumpUntilIdle(tester);
    expect(dialog, findsNothing);
    expect(find.text('Logo mis à jour.'), findsOneWidget);
    expect(find.text('Impossible de modifier le logo.'), findsNothing);
    expect(
      tester.widget<SourceLogoImage>(find.byType(SourceLogoImage)).logo,
      SourceLogo.debian,
    );
    await disposeApp(tester);
  });

  testWidgets('source name validation stays visible above a compact IME', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    tester.view.viewPadding = const FakeViewPadding(top: 96, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 96);
    await openTestStore(tester);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr', 'FR'),
        supportedLocales: supportedAppLocales,
        localizationsDelegates: appLocalizationsDelegates,
        theme: HaloTheme.dark,
        home: SourcesPage(store: store!),
        builder: (context, child) => _withLogoAssets(child!),
      ),
    );
    await pumpUntilIdle(tester);
    await tester.tap(find.text('Créer une source'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 294);
    await tester.pumpAndSettle();

    final dialog = find.byType(AlertDialog);
    final submit = find.widgetWithText(TextButton, 'Créer');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    final error = find.text('Indiquez un nom.');
    final scroll = find.ancestor(
      of: error,
      matching: find.byType(SingleChildScrollView),
    );
    final viewport = tester.getRect(scroll);
    final title = find.descendant(
      of: dialog,
      matching: find.text('Créer une source'),
    );
    for (final finder in [title, find.byType(TextField), error]) {
      final rect = tester.getRect(finder);
      expect(viewport.intersect(rect), rect);
    }
    expect(tester.getRect(submit).bottom, lessThanOrEqualTo(346));
    expect(tester.getSize(submit).height, greaterThanOrEqualTo(44));

    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Annuler')),
    );
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.text('Créer une source').hitTestable(), findsOneWidget);
    await disposeApp(tester);
  });

  for (final size in const <Size>[Size(390, 844), Size(320, 640)]) {
    for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      for (final count in <int>[0, 1, 6]) {
        testWidgets('$count preorders fit at ${size.width.toInt()}x'
            '${size.height.toInt()} in ${mode.name}', (tester) async {
          setSurface(tester, size);
          final semantics = tester.ensureSemantics();
          await openTestStore(tester);
          final entries = <Payment>[];
          await tester.runAsync(() async {
            for (var index = count - 1; index >= 0; index--) {
              final name = switch ((count, index.isEven)) {
                (6, true) => 'Équipement pour le voyage ' * 3,
                (6, false) => 'A' * 80,
                _ => 'Carnet',
              };
              entries.add(
                await store!.addPayment(
                  name: '$name ${index + 1}',
                  amountCents: 1250 + index,
                  date: DateTime(2026, 12, index + 1),
                  isPreorder: true,
                ),
              );
            }
          });
          final opened = <LedgerExpense>[];
          await tester.pumpWidget(
            buildApp(
              openStore: () async => store!,
              now: () => DateTime(2026, 12, 12),
              themeMode: mode,
              onOpenExpense: (_, expense, _) async => opened.add(expense),
            ),
          );
          await pumpUntilIdle(tester);
          expect(
            _todayColor(tester),
            mode == ThemeMode.dark
                ? HaloColors.dark.lacquer
                : HaloColors.light.lacquer,
          );
          expect(
            tester.widget<Text>(find.text('Décembre 2026')).style!.color,
            mode == ThemeMode.dark ? HaloColors.dark.ink : HaloColors.light.ink,
          );

          final total = entries.fold(
            BigInt.zero,
            (sum, payment) => sum + BigInt.from(payment.amountCents),
          );
          final totalText = find.text(formatPaymentAmount(total, _fr));
          expect(totalText, count == 1 ? findsNWidgets(2) : findsOneWidget);
          if (size.height == 844) {
            for (final control in [
              find.bySemanticsLabel('Ajouter une dépense'),
              totalText.first,
            ]) {
              expect(tester.getRect(control).top, greaterThanOrEqualTo(0));
              expect(
                tester.getRect(control).bottom,
                lessThanOrEqualTo(size.height),
              );
            }
          }
          expect(
            find.text('Aucune précommande ce mois-ci.'),
            count == 0 ? findsOneWidget : findsNothing,
          );
          final section = find
              .ancestor(of: find.text('À recevoir'), matching: find.byType(Row))
              .first;
          expect(
            find.descendant(
              of: section,
              matching: find.text(count.toString().padLeft(2, '0')),
            ),
            findsOneWidget,
          );
          var previousBottom = 0.0;
          for (final entry in entries.reversed) {
            final card = find.byKey(ValueKey('preorder:${entry.id}'));
            final rect = tester.getRect(card);
            expect(rect.top, greaterThanOrEqualTo(previousBottom));
            previousBottom = rect.bottom;
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(size.width));
            expect(rect.height, greaterThanOrEqualTo(44));
            final amount = formatPaymentAmount(
              BigInt.from(entry.amountCents),
              _fr,
            );
            final name = find.text(entry.name);
            if (count == 6) {
              expect(tester.getSize(name).height, greaterThan(20));
            }
            for (final child in [name, find.text(amount), find.byType(Icon)]) {
              final inside = find.descendant(of: card, matching: child);
              final bounds = tester.getRect(inside);
              expect(bounds.intersect(rect), bounds);
            }
          }
          if (entries.isNotEmpty) {
            final last = entries.first;
            final card = find.byKey(ValueKey('preorder:${last.id}'));
            final name = find.text(last.name);
            await tester.ensureVisible(card);
            await tester.pumpAndSettle();
            expect(name.hitTestable(), findsOneWidget);
            final label = find.bySemanticsLabel(
              'Sortie le ${formatPaymentLongDate(last.date, _fr)}, ${last.name}, '
              '${formatPaymentAmount(BigInt.from(last.amountCents), _fr)}',
            );
            expect(label, findsOneWidget);
            expect(
              tester
                  .getSemantics(label)
                  .getSemanticsData()
                  .hasAction(SemanticsAction.tap),
              isTrue,
            );
            await tester.tap(name);
            await tester.pump();
            final focus = Focus.of(tester.element(name));
            focus.requestFocus();
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.sendKeyEvent(LogicalKeyboardKey.space);
            await tester.pumpAndSettle();
            expect(opened.map((entry) => (entry as Payment).id), [
              last.id,
              last.id,
              last.id,
            ]);
            final ring =
                tester
                        .widget<AnimatedContainer>(
                          find.descendant(
                            of: card,
                            matching: find.byType(AnimatedContainer),
                          ),
                        )
                        .foregroundDecoration!
                    as BoxDecoration;
            expect(
              (ring.border! as Border).top.color,
              HaloColors.of(tester.element(card)).focus,
            );
          }
          expect(tester.takeException(), isNull);
          await disposeApp(tester);
          semantics.dispose();
        });
      }
    }
  }

  testWidgets('exposes headings and focuses the month title only on entry', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);

    final titleFocus = find.byKey(const ValueKey('home-month-title-focus'));
    expect(titleFocus, findsOneWidget);
    expect(tester.widget<Focus>(titleFocus).focusNode!.hasFocus, isTrue);
    expect(tester.widget<Focus>(titleFocus).focusNode!.skipTraversal, isTrue);

    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Décembre 2026'))
          .getSemanticsData()
          .flagsCollection
          .isHeader,
      isTrue,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Dépenses'))
          .getSemanticsData()
          .flagsCollection
          .isHeader,
      isTrue,
    );

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilIdle(tester);
    expect(tester.widget<Focus>(titleFocus).focusNode!.hasFocus, isFalse);

    // Leaving and returning to Home restores title focus once.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Détail')),
      ),
    );
    await tester.pumpAndSettle();
    final hiddenTitleFocus = find.byKey(
      const ValueKey('home-month-title-focus'),
      skipOffstage: false,
    );
    expect(tester.widget<Focus>(hiddenTitleFocus).focusNode!.hasFocus, isFalse);

    navigator.pop();
    await tester.pumpAndSettle();
    expect(tester.widget<Focus>(titleFocus).focusNode!.hasFocus, isTrue);

    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('reduced motion drops the press translation, keeps feedback', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr', 'FR'),
        supportedLocales: supportedAppLocales,
        localizationsDelegates: appLocalizationsDelegates,
        theme: HaloTheme.light,
        home: Scaffold(
          body: Center(
            child: MediaQuery(
              data: const MediaQueryData(
                disableAnimations: true,
                size: Size(390, 844),
              ),
              child: HaloPrimaryButton(
                label: 'Valider',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Valider')),
    );
    await tester.pump();
    final padding = tester.widget<AnimatedPadding>(
      find.descendant(
        of: find.byType(HaloPrimaryButton),
        matching: find.byType(AnimatedPadding),
      ),
    );
    expect((padding.padding as EdgeInsets).top, 0);
    await gesture.up();
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('shows a retryable error when storage cannot be opened', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    var attempts = 0;
    await tester.pumpWidget(
      buildApp(
        openStore: () async {
          attempts++;
          if (attempts == 1) {
            throw StateError('storage unavailable');
          }
          return store!;
        },
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Impossible de charger les dépenses.'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsNothing);

    await tester.tap(find.text('Réessayer'));
    await pumpUntilIdle(tester);

    expect(attempts, 2);
    expect(find.text('Impossible de charger les dépenses.'), findsNothing);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.bySemanticsLabel('Ajouter une dépense'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('keeps add unavailable until storage is ready', (tester) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);

    final opener = Completer<PaymentStore>();
    await tester.pumpWidget(
      buildApp(
        openStore: () => opener.future,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Ajouter une dépense'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsNothing);

    opener.complete(store);
    await pumpUntilIdle(tester);

    expect(find.bySemanticsLabel('Ajouter une dépense'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('labels and opens one-off and recurring rows from the ledger', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        date: DateTime(2026, 12, 5),
      );
      await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Netflix',
        amountCents: 1250,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2026, 11, 30),
      );
      await store!.addRecurringCharge(
        kind: RecurringKind.payment,
        name: 'Loyer',
        amountCents: 800,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2026, 1, 31),
      );
    });

    LedgerExpense? openedExpense;
    var openCount = 0;
    var pendingOpen = Completer<void>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onOpenExpense: (store, expense, onChanged) {
          openedExpense = expense;
          openCount++;
          return pendingOpen.future;
        },
      ),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('33,00\u00a0€'), findsOneWidget);
    expect(find.text('Paiement'), findsNWidgets(2));
    expect(find.text('Abonnement'), findsOneWidget);
    expect(find.text('03'), findsOneWidget);
    expect(find.text('5 déc.'), findsOneWidget);
    expect(find.text('30 déc.'), findsOneWidget);
    expect(find.text('31 déc.'), findsOneWidget);

    expect(
      find.bySemanticsLabel(
        '30 décembre 2026, Netflix, Abonnement, 12,50\u00a0€',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('31 décembre 2026, Loyer, Paiement, 8,00\u00a0€'),
      findsOneWidget,
    );

    await tester.tap(find.text('Netflix'));
    await tester.pump();
    expect(openCount, 1);
    expect(openedExpense, isA<RecurringOccurrence>());
    final netflix = openedExpense! as RecurringOccurrence;
    expect(netflix.charge.kind, RecurringKind.subscription);
    expect(netflix.charge.firstChargeOn, DateTime.utc(2026, 11, 30));
    expect(netflix.date, DateTime.utc(2026, 12, 30));
    pendingOpen.complete();
    await tester.pump();

    // The one-off and the subscription share ID 1 in their own tables; each
    // row must still open its own record.
    pendingOpen = Completer<void>();
    await tester.tap(find.text('Café'));
    await tester.pump();
    expect(openCount, 2);
    expect(openedExpense, isA<Payment>());
    expect(openedExpense?.id, 1);
    expect(openedExpense?.date, DateTime.utc(2026, 12, 5));
    pendingOpen.complete();
    await tester.pump();

    pendingOpen = Completer<void>();
    await tester.tap(find.text('Loyer'));
    await tester.pump();
    expect(openCount, 3);
    expect(openedExpense, isA<RecurringOccurrence>());
    expect(
      (openedExpense! as RecurringOccurrence).charge.kind,
      RecurringKind.payment,
    );
    pendingOpen.complete();
    await tester.pump();

    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets(
    'split follows midnight and resume while preserving a pinned month',
    (tester) async {
      setSurface(tester, const Size(390, 844));
      var today = DateTime(2027, 2, 14, 23, 59, 59);
      DateTime now() => today;
      await openTestStore(tester, now: now);
      await seedFebruaryMix(tester);
      await tester.runAsync(() async {
        await store!.setLedgerPreferences((
          includePreorders: true,
          splitTotal: true,
        ));
      });
      await tester.pumpWidget(
        buildApp(openStore: () async => store!, now: now),
      );
      await pumpUntilIdle(tester);
      expectSplit('2,00', '40,33');

      today = DateTime(2027, 2, 15);
      await tester.pump(const Duration(seconds: 1));
      await pumpUntilIdle(tester);
      expectSplit('5,00', '37,33');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      today = DateTime(2027, 2, 20);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpUntilIdle(tester);
      expectSplit('9,00', '33,33');

      for (final day in [27, 28]) {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        today = DateTime(2027, 2, day);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await pumpUntilIdle(tester);
        expect(find.text('Février 2027'), findsOneWidget);
        if (day == 27) {
          expectSplit('9,00', '33,33');
        } else {
          expectSplit('42,33', '0,00');
        }
        expect(find.text('Mensualité 2/3'), findsOneWidget);
      }

      await tester.tap(_monthControl('Mois suivant'));
      await pumpUntilIdle(tester);
      expectSplit('0,00', '36,34');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      today = DateTime(2027, 4, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpUntilIdle(tester);
      expect(find.text('Mars 2027'), findsOneWidget);
      expectSplit('36,34', '0,00');
      await tester.tap(_monthControl('Mois précédent'));
      await pumpUntilIdle(tester);
      expectSplit('42,33', '0,00');
      await disposeApp(tester);
    },
  );

  testWidgets('shows an installment due included in the month total', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();
    await seedFebruaryMix(tester);

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(2027, 2, 28)),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Février 2027'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    // 2,00 + 3,00 + 33,33 expenses + 4,00 preorder.
    expect(find.text('42,33\u00a0€'), findsOneWidget);
    expect(find.text('Précommandes du mois incluses.'), findsOneWidget);
    expect(find.text('Casque'), findsOneWidget);
    expect(find.text('Mensualité 2/3'), findsOneWidget);
    expect(find.text('33,33\u00a0€'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        '28 février 2027, Casque, Mensualité 2/3, 33,33\u00a0€',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        '28 février 2027 · Mensualité 2/3 · Casque · 33,33\u00a0€',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('keeps an installment due when preorders leave the total', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await seedFebruaryMix(tester, includePreorders: false);

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(2027, 2, 28)),
    );
    await pumpUntilIdle(tester);

    expect(find.text('Février 2027'), findsOneWidget);
    // 2,00 + 3,00 + 33,33 expenses; the 4,00 preorder is excluded.
    expect(find.text('38,33\u00a0€'), findsOneWidget);
    expect(find.text('42,33\u00a0€'), findsNothing);
    expect(find.text('Précommandes du mois exclues.'), findsOneWidget);
    expect(find.text('Jeu'), findsOneWidget);
    expect(find.text('Casque'), findsOneWidget);
    expect(find.text('Mensualité 2/3'), findsOneWidget);
    expect(find.text('33,33\u00a0€'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });

  testWidgets('orders a mixed day, badges it and restores focus from it', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 200,
        date: DateTime(2027, 2, 28),
      );
      await store!.addPayment(
        name: 'Jeu',
        amountCents: 400,
        date: DateTime(2027, 2, 28),
        isPreorder: true,
      );
      await store!.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Netflix',
        amountCents: 300,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime(2027, 1, 28),
      );
      await store!.addInstallmentPurchase(
        name: 'Casque',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime(2027, 1, 31),
        ),
      );
    });

    LedgerExpense? openedExpense;
    var pendingOpen = Completer<void>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2027, 2, 28),
        onOpenExpense: (store, expense, onChanged) {
          openedExpense = expense;
          return pendingOpen.future;
        },
      ),
    );
    await pumpUntilIdle(tester);

    // 2,00 + 3,00 + 33,33 expenses + 4,00 preorder, all on 28 February.
    expect(find.text('42,33\u00a0€'), findsOneWidget);
    final day = find.bySemanticsLabel(
      '28 février 2027 · Paiement · Café, Précommande · Jeu, '
      'Abonnement · Netflix, Mensualité 2/3 · Casque · 42,33\u00a0€',
    );
    expect(day, findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.data == '4' &&
            widget.style?.fontSize == 11,
      ),
      findsOneWidget,
      reason: 'the day badge counts all four entries',
    );

    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(find.text('28 février 2027'), findsOneWidget);

    // Payment (preorder included), recurring, then installment.
    final tops = [
      for (final name in ['Café', 'Jeu', 'Netflix', 'Casque'])
        tester.getTopLeft(find.text(name)).dy,
    ];
    expect(tops, orderedEquals(tops.toList()..sort()));
    expect(find.text('Mensualité 2/3'), findsOneWidget);
    expect(find.text('33,33\u00a0€'), findsOneWidget);

    await tester.tap(find.text('Casque'));
    await tester.pump();
    expect(openedExpense, isA<InstallmentOccurrence>());
    final occurrence = openedExpense! as InstallmentOccurrence;
    expect(occurrence.purchase.name, 'Casque');
    expect(occurrence.due.number, 2);
    expect(occurrence.purchase.schedule.count, 3);
    expect(occurrence.due.amountCents, 3333);
    expect(occurrence.date, DateTime.utc(2027, 2, 28));

    pendingOpen.complete();
    await tester.pump();
    expect(
      Focus.of(tester.element(find.text('Casque'))).hasPrimaryFocus,
      isTrue,
      reason: 'the day row keeps focus when its detail returns',
    );

    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('28 février 2027'), findsNothing);
    expect(
      tester.getSemantics(day).getSemanticsData().flagsCollection.isFocused,
      Tristate.isTrue,
      reason: 'the calendar day keeps focus after Retour',
    );
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('opens a lone installment day directly and restores focus', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    final semantics = tester.ensureSemantics();
    await tester.runAsync(() async {
      await store!.addInstallmentPurchase(
        name: 'Casque',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime(2027, 1, 31),
        ),
      );
    });

    LedgerExpense? openedExpense;
    var pendingOpen = Completer<void>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2027, 2, 28),
        onOpenExpense: (store, expense, onChanged) {
          openedExpense = expense;
          return pendingOpen.future;
        },
      ),
    );
    await pumpUntilIdle(tester);

    final day = find.bySemanticsLabel(
      '28 février 2027 · Mensualité 2/3 · Casque · 33,33\u00a0€',
    );
    expect(day, findsOneWidget);
    await tester.tap(day);
    await tester.pump();

    // A single-entry day opens its detail without an intermediate day page.
    expect(openedExpense, isA<InstallmentOccurrence>());
    expect(find.text('28 février 2027'), findsNothing);
    expect((openedExpense! as InstallmentOccurrence).due.number, 2);

    pendingOpen.complete();
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(day).getSemanticsData().flagsCollection.isFocused,
      Tristate.isTrue,
      reason: 'the calendar day keeps focus when the detail returns',
    );
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
    semantics.dispose();
  });

  testWidgets('a future purchase leaves the current month untouched', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    await openTestStore(tester);
    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 200,
        date: DateTime(2027, 1, 10),
      );
      await store!.addInstallmentPurchase(
        name: 'Casque',
        schedule: InstallmentSchedule(
          totalCents: 10000,
          count: 3,
          firstPaymentOn: DateTime(2027, 2, 28),
        ),
      );
    });

    await tester.pumpWidget(
      buildApp(openStore: () async => store!, now: () => DateTime(2027, 1, 15)),
    );
    await pumpUntilIdle(tester);

    // January stays displayed with its own total; February's due is absent.
    // The 2,00 € total and the Café row show the same amount.
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('2,00\u00a0€'), findsNWidgets(2));
    expect(find.text('Casque'), findsNothing);
    expect(find.textContaining('Mensualité'), findsNothing);

    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Février 2027'), findsOneWidget);
    expect(find.text('Casque'), findsOneWidget);
    expect(find.text('Mensualité 1/3'), findsOneWidget);
    expect(find.text('33,33\u00a0€'), findsNWidgets(2));

    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Mars 2027'), findsOneWidget);
    expect(find.text('Mensualité 2/3'), findsOneWidget);
    expect(find.text('33,33\u00a0€'), findsNWidgets(2));

    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Avril 2027'), findsOneWidget);
    expect(find.text('Mensualité 3/3'), findsOneWidget);
    expect(find.text('33,34\u00a0€'), findsNWidgets(2));

    await tester.tap(_monthControl('Mois suivant'));
    await pumpUntilIdle(tester);
    expect(find.text('Mai 2027'), findsOneWidget);
    expect(find.text('Casque'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await tester.tap(_monthControl('Mois en cours'));
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('2,00\u00a0€'), findsNWidgets(2));
    expect(find.text('Casque'), findsNothing);
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });

  for (final size in const <Size>[Size(390, 844), Size(320, 640)]) {
    for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('keeps rows reachable at ${size.width.toInt()}x'
          '${size.height.toInt()} in ${mode.name}', (tester) async {
        setSurface(tester, size);
        await openTestStore(tester);
        final semantics = tester.ensureSemantics();

        final longName = 'A' * 80;
        await tester.runAsync(() async {
          await store!.addPayment(
            name: 'Café',
            amountCents: 1250,
            date: DateTime(2026, 12, 12),
          );
          await store!.addRecurringCharge(
            kind: RecurringKind.subscription,
            name: longName,
            amountCents: 1250,
            cadence: RecurrenceCadence.monthly,
            firstChargeOn: DateTime(2026, 12, 12),
          );
        });

        LedgerExpense? openedExpense;
        await tester.pumpWidget(
          buildApp(
            openStore: () async => store!,
            now: () => DateTime(2026, 12, 12),
            themeMode: mode,
            onOpenExpense: (store, expense, onChanged) async {
              openedExpense = expense;
            },
          ),
        );
        await pumpUntilIdle(tester);

        expect(tester.takeException(), isNull);
        expect(find.text(longName), findsOneWidget);
        expect(find.text('Abonnement'), findsOneWidget);
        expect(find.text('25,00\u00a0€'), findsOneWidget);

        expect(
          tester.getTopLeft(find.text('Café')).dy,
          lessThan(tester.getTopLeft(find.text(longName)).dy),
        );

        final row = find.bySemanticsLabel(
          '12 décembre 2026, $longName, Abonnement, 12,50\u00a0€',
        );
        expect(row, findsOneWidget);
        expect(tester.getSize(row).height, greaterThanOrEqualTo(44));

        await tester.ensureVisible(
          find.bySemanticsLabel('Ajouter une dépense'),
        );
        await pumpUntilIdle(tester);
        expect(
          tester
              .getBottomRight(find.bySemanticsLabel('Ajouter une dépense'))
              .dy,
          lessThanOrEqualTo(size.height),
        );

        await tester.ensureVisible(find.text(longName));
        await pumpUntilIdle(tester);
        await tester.tap(find.text(longName));
        await tester.pump();
        expect(openedExpense, isA<RecurringOccurrence>());
        expect(
          (openedExpense! as RecurringOccurrence).charge.kind,
          RecurringKind.subscription,
        );

        await disposeApp(tester);
        semantics.dispose();
      });
    }
  }

  Finder themeRadio(ThemeMode mode) => find.byWidgetPredicate(
    (widget) => widget is RawRadio<ThemeMode> && widget.value == mode,
  );

  String themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'Système',
    ThemeMode.light => 'Clair',
    ThemeMode.dark => 'Sombre',
  };

  CheckedState checkedTheme(WidgetTester tester, ThemeMode mode) => tester
      .getSemantics(themeRadio(mode))
      .getSemanticsData()
      .flagsCollection
      .isChecked;

  bool themeSaveSettled(WidgetTester tester, ThemeMode mode) {
    final radio = themeRadio(mode);
    if (radio.evaluate().isEmpty) return false;
    final data = tester.getSemantics(radio).getSemanticsData();
    return data.hasAction(SemanticsAction.tap) &&
        data.flagsCollection.isChecked == CheckedState.isTrue;
  }

  Future<void> waitForThemeSave(WidgetTester tester, ThemeMode mode) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await tester.pump(const Duration(milliseconds: 5));
      if (themeSaveSettled(tester, mode)) return;
    }
    fail('the $mode theme write did not settle');
  }

  for (final size in const <Size>[Size(390, 844), Size(320, 640)]) {
    for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      testWidgets('theme selector is reachable and operable at '
          '${size.width.toInt()}x${size.height.toInt()} in ${mode.name}', (
        tester,
      ) async {
        setSurface(tester, size);
        final semantics = tester.ensureSemantics();
        await openTestStore(tester);
        await tester.runAsync(() async {
          await store!.setThemeMode(mode);
          await store!.addPayment(
            name: 'Café',
            amountCents: 1250,
            date: DateTime(2026, 12, 12),
          );
        });
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.platformDispatcher.platformBrightnessTestValue =
            mode == ThemeMode.dark ? Brightness.light : Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        _systemLocale(tester, _fr);
        await tester.pumpWidget(
          MainApp(
            openStore: () async => store!,
            now: () => DateTime(2026, 12, 12),
          ),
        );
        await pumpUntilIdle(tester);
        final expected = mode == ThemeMode.dark
            ? HaloColors.dark
            : HaloColors.light;
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          expected.paper,
        );

        await tester.tap(find.bySemanticsLabel('Réglages'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          expected.paper,
        );
        expect(tester.takeException(), isNull);

        expect(find.bySemanticsLabel('Thème'), findsOneWidget);
        expect(
          tester
              .getSemantics(find.bySemanticsLabel('Thème'))
              .getSemanticsData()
              .role,
          SemanticsRole.radioGroup,
        );
        expect(
          find.byWidgetPredicate((widget) => widget is RawRadio<ThemeMode>),
          findsNWidgets(3),
        );
        final checked = <ThemeMode>[];
        for (final choice in ThemeMode.values) {
          final label = find.descendant(
            of: themeRadio(choice),
            matching: find.text(themeLabel(choice)),
          );
          expect(label, findsOneWidget);
          expect(themeRadio(choice), findsOneWidget);
          await tester.ensureVisible(themeRadio(choice));
          expect(themeRadio(choice).hitTestable(), findsOneWidget);
          expect(
            tester.getSize(themeRadio(choice)).width,
            greaterThanOrEqualTo(44),
          );
          expect(
            tester.getSize(themeRadio(choice)).height,
            greaterThanOrEqualTo(44),
          );
          expect(
            tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
            isFalse,
          );
          if (checkedTheme(tester, choice) == CheckedState.isTrue) {
            checked.add(choice);
          }
        }
        expect(checked, <ThemeMode>[mode]);
        expect(tester.takeException(), isNull);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<RawRadio<ThemeMode>>(themeRadio(mode))
              .focusNode
              .hasPrimaryFocus,
          isTrue,
        );
        final ring = tester
            .widgetList<Container>(
              find.descendant(
                of: themeRadio(mode),
                matching: find.byType(Container),
              ),
            )
            .where((container) {
              final decoration = container.foregroundDecoration;
              return decoration is BoxDecoration &&
                  decoration.border is Border &&
                  (decoration.border! as Border).top.width == 3;
            })
            .toList();
        expect(ring, hasLength(1));
        expect(
          ((ring.single.foregroundDecoration! as BoxDecoration).border!
                  as Border)
              .top
              .color,
          HaloColors.of(tester.element(themeRadio(mode))).focus,
        );

        final next =
            ThemeMode.values[(ThemeMode.values.indexOf(mode) + 1) %
                ThemeMode.values.length];
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        await waitForThemeSave(tester, next);
        expect(
          tester
              .widget<RawRadio<ThemeMode>>(themeRadio(next))
              .focusNode
              .hasPrimaryFocus,
          isTrue,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'settings-add-right',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          Focus.of(tester.element(find.text(withPreorders))).hasPrimaryFocus,
          isTrue,
        );
        expect(
          tester
              .getSemantics(totalRadio(withPreorders))
              .getSemanticsData()
              .flagsCollection
              .isChecked,
          CheckedState.isTrue,
        );

        await tester.ensureVisible(find.text('Retour'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retour'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsNothing);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-settings');

        await tester.tap(find.bySemanticsLabel('Réglages'));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsNothing);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'home-settings');
        expect(tester.takeException(), isNull);

        await disposeApp(tester);
        semantics.dispose();
      });
    }
  }
}

/// Returns the activation callback of the Halo button hosting [label].
VoidCallback? _buttonAction(WidgetTester tester, String label) {
  final finder = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (widget) => widget is TextButton || widget is HaloTextButton,
    ),
  );
  return switch (tester.widget(finder.first)) {
    final TextButton button => button.onPressed,
    final HaloTextButton button => button.onPressed,
    _ => null,
  };
}

/// Serves the real logo files with immediate futures under fake async.
class _LogoAssets extends AssetBundle {
  static const String _root = 'assets/source_logos/';

  @override
  Future<ByteData> load(String key) async {
    if (!key.startsWith(_root)) return rootBundle.load(key);
    return ByteData.sublistView(_read(key));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (!key.startsWith(_root)) return rootBundle.loadString(key, cache: cache);
    return utf8.decode(_read(key));
  }

  Uint8List _read(String key) =>
      File('${Directory.current.path}/$key').readAsBytesSync();
}

Widget _withLogoAssets(Widget child) =>
    DefaultAssetBundle(bundle: _LogoAssets(), child: child);

/// Holds completed reads so a test can order their completions deterministically.
class _ReadGate {
  bool hold = false;
  int captured = 0;
  final List<Completer<void>> _releases = <Completer<void>>[];

  Future<void> afterQuery() {
    if (!hold) {
      return Future<void>.value();
    }
    captured++;
    final release = Completer<void>();
    _releases.add(release);
    return release.future;
  }

  bool releaseAt(int index) {
    if (index < 0 || index >= _releases.length) {
      return false;
    }
    _releases.removeAt(index).complete();
    return true;
  }

  bool releaseNext() => releaseAt(0);
}

class _PreferenceGate {
  Completer<void>? languageRead;
  int languageReads = 0;

  Future<void> beforeLanguageRead() async {
    languageReads++;
    await languageRead?.future;
  }

  Completer<void>? read;
  Completer<void>? write;
  int reads = 0;
  int writes = 0;

  Future<void> beforeRead() async {
    reads++;
    await read?.future;
  }

  Future<void> beforeWrite() async {
    writes++;
    await write?.future;
  }
}

class _SourceWriteGate {
  var insert = Completer<void>();
  var delete = Completer<void>();
  var update = Completer<void>();
  int inserts = 0;
  int deletes = 0;
  int updates = 0;
}

class _GatedDatabaseFactory implements DatabaseFactory {
  _GatedDatabaseFactory(
    this._inner,
    this._gate, {
    this.preferences,
    this.sourceWrites,
  });

  final DatabaseFactory _inner;
  final _ReadGate _gate;
  final _PreferenceGate? preferences;
  final _SourceWriteGate? sourceWrites;
  late Database lastOpened;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    return lastOpened = _GatedDatabase(
      await _inner.openDatabase(path, options: options),
      _gate,
      preferences,
      sourceWrites,
    );
  }

  @override
  Future<String> getDatabasesPath() => _inner.getDatabasesPath();

  @override
  Future<void> setDatabasesPath(String path) => _inner.setDatabasesPath(path);

  @override
  Future<void> deleteDatabase(String path) => _inner.deleteDatabase(path);

  @override
  Future<bool> databaseExists(String path) => _inner.databaseExists(path);

  @override
  Future<void> writeDatabaseBytes(String path, Uint8List bytes) =>
      _inner.writeDatabaseBytes(path, bytes);

  @override
  Future<Uint8List> readDatabaseBytes(String path) =>
      _inner.readDatabaseBytes(path);
}

class _GatedDatabase implements Database {
  _GatedDatabase(
    this._inner,
    this._gate,
    this._preferences,
    this._sourceWrites,
  );

  final Database _inner;
  final _ReadGate _gate;
  final _PreferenceGate? _preferences;
  final _SourceWriteGate? _sourceWrites;

  @override
  String get path => _inner.path;

  @override
  bool get isOpen => _inner.isOpen;

  @override
  Future<void> close() => _inner.close();

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    final result = await _inner.transaction(action, exclusive: exclusive);
    if (result is MonthExpenses) {
      await _gate.afterQuery();
    }
    return result;
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _inner.execute(sql, arguments);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    if (table == 'ledger_preferences') {
      await _preferences?.beforeWrite();
    }
    final gate = _sourceWrites;
    if (table == 'expense_sources' && gate != null) {
      gate.inserts++;
      await gate.insert.future;
    }
    return _inner.insert(
      table,
      values,
      nullColumnHack: nullColumnHack,
      conflictAlgorithm: conflictAlgorithm,
    );
  }

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final gate = _sourceWrites;
    if (table == 'expense_sources' && gate != null) {
      gate.deletes++;
      await gate.delete.future;
    }
    return _inner.delete(table, where: where, whereArgs: whereArgs);
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final gate = _sourceWrites;
    if (table == 'expense_sources' && gate != null) {
      gate.updates++;
      await gate.update.future;
    }
    return _inner.update(
      table,
      values,
      where: where,
      whereArgs: whereArgs,
      conflictAlgorithm: conflictAlgorithm,
    );
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    if (table == 'language_preferences') {
      await _preferences?.beforeLanguageRead();
    } else if (table == 'ledger_preferences') {
      await _preferences?.beforeRead();
    }
    return _inner.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) => _inner.rawQuery(sql, arguments);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
