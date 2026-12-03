import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/halo/halo.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_format.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/payments_home.dart';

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

  Future<void> openTestStore(WidgetTester tester) async {
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_home_test_');
      store = await PaymentStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: '${tempDirectory!.path}/tana.db',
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

  Future<void> openGatedStore(WidgetTester tester, _ReadGate gate) async {
    await tester.runAsync(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tana_home_gated_');
      store = await PaymentStore.open(
        factory: _GatedDatabaseFactory(databaseFactoryFfiNoIsolate, gate),
        path: '${tempDirectory!.path}/tana.db',
      );
    });
    registerStoreCleanup();
  }

  Widget buildApp({
    required Future<PaymentStore> Function() openStore,
    required DateTime Function() now,
    Future<Payment?> Function(PaymentStore store)? onAddPayment,
    Future<void> Function(
      PaymentStore store,
      Payment payment,
      Future<void> Function() onChanged,
    )?
    onOpenPayment,
    ThemeMode themeMode = ThemeMode.light,
  }) {
    return MaterialApp(
      locale: const Locale('fr', 'FR'),
      supportedLocales: const <Locale>[Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: HaloTheme.light,
      darkTheme: HaloTheme.dark,
      themeMode: themeMode,
      home: PaymentsHomePage(
        openStore: openStore,
        now: now,
        onAddPayment: onAddPayment ?? (_) async => null,
        onOpenPayment: onOpenPayment ?? (_, _, _) async {},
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
    expect(find.text('Ajouter une dépense'), findsOneWidget);
    expect(find.text('00'), findsNWidgets(2));

    expect(
      tester.getBottomRight(find.text('0,00\u00a0€')).dy,
      lessThanOrEqualTo(844),
    );
    expect(
      tester.getBottomRight(find.text('Ajouter une dépense')).dy,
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
        paidOn: DateTime(2026, 12, 1),
      );
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
      );
      await store!.addPayment(
        name: 'Fin décembre',
        amountCents: 800,
        paidOn: DateTime(2026, 12, 31),
      );
      await store!.addPayment(
        name: 'Janvier',
        amountCents: 500,
        paidOn: DateTime(2027, 1, 1),
      );
    });

    Payment? openedPayment;
    var openCount = 0;
    final pendingOpen = Completer<void>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onOpenPayment: (store, payment, onChanged) {
          openedPayment = payment;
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
    expect(openedPayment?.name, 'Café');
    expect(openedPayment?.amountCents, 1250);
    expect(openedPayment?.paidOn, DateTime.utc(2026, 12, 12));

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

    final addResult = Completer<Payment>();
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

    await tester.tap(find.text('Ajouter une dépense'));
    await tester.pump();
    expect(addStore, same(store));

    Payment? inserted;
    await tester.runAsync(() async {
      inserted = await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
      );
    });
    addResult.complete(inserted);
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

    final addResult = Completer<Payment?>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (_) => addResult.future,
      ),
    );
    await pumpUntilIdle(tester);

    await tester.tap(find.text('Ajouter une dépense'));
    await tester.pump();

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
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
        paidOn: DateTime(2027, 1, 1),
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
        paidOn: DateTime(2027, 1, 1),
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

    final addResult = Completer<Payment>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onAddPayment: (_) => addResult.future,
      ),
    );
    await pumpUntilIdle(tester);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await tester.tap(find.text('Ajouter une dépense'));
    await tester.pump();

    // Resume starts a read that snapshots the still-empty month and stays
    // pending while the payment is committed.
    gate.hold = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilCaptures(tester, gate, 1);

    Payment? inserted;
    await tester.runAsync(() async {
      inserted = await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
      );
    });
    addResult.complete(inserted);
    await tester.pump();
    await pumpUntilCaptures(tester, gate, 2);

    // Release the newest post-insert refresh (B) first: it applies fresh rows.
    expect(gate.releaseAt(1), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));

    // The stale resume snapshot (A) completing late must not revert the saved
    // state.
    expect(gate.releaseAt(0), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));

    await disposeApp(tester);
  });

  testWidgets('a committed detail write hides stale rows until its read lands', (
    tester,
  ) async {
    setSurface(tester, const Size(390, 844));
    final gate = _ReadGate();
    await openGatedStore(tester, gate);

    late Payment seeded;
    await tester.runAsync(() async {
      seeded = await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
      );
    });

    Future<void> Function()? onChanged;
    final detailOpen = Completer<void>();
    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        onOpenPayment: (openedStore, payment, changed) {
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
        id: seeded.id,
        name: 'Café',
        amountCents: 1525,
        paidOn: DateTime(2026, 12, 12),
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

    await disposeApp(tester);
  });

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

    expect(find.text('Ajouter une dépense'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsNothing);

    expect(gate.releaseNext(), isTrue);
    await pumpUntilIdle(tester);

    expect(find.text('Ajouter une dépense'), findsOneWidget);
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
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Ajouter une dépense'), findsNothing);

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

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    opener.complete(store);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);

    now = DateTime(2027, 1, 1, 0, 0, 5);
    await tester.pump(const Duration(seconds: 10));
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Janvier 2027'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntilIdle(tester);
    expect(find.text('Janvier 2027'), findsOneWidget);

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
    expect(find.text('Ajouter une dépense'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsNothing);
    await pumpUntilCaptures(tester, gate, 1);

    expect(gate.releaseNext(), isTrue);
    await pumpUntilIdle(tester);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    expect(find.text('Ajouter une dépense'), findsOneWidget);

    await disposeApp(tester);
  });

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
    expect(find.text('Ajouter une dépense'), findsNothing);

    await tester.tap(find.text('Réessayer'));
    await pumpUntilIdle(tester);

    expect(attempts, 2);
    expect(find.text('Impossible de charger les dépenses.'), findsNothing);
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Ajouter une dépense'), findsOneWidget);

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

    expect(find.text('Ajouter une dépense'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsNothing);

    opener.complete(store);
    await pumpUntilIdle(tester);

    expect(find.text('Ajouter une dépense'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('renders the home in light theme at 320 without overflow', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    await openTestStore(tester);

    await tester.runAsync(() async {
      await store!.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
      );
    });

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
      ),
    );
    await pumpUntilIdle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsNothing);
    expect(find.text('Ajouter une dépense'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('wraps a long payment name without overflow at 320 in dark', (
    tester,
  ) async {
    setSurface(tester, const Size(320, 640));
    await openTestStore(tester);

    final longName = 'A' * 80;
    await tester.runAsync(() async {
      await store!.addPayment(
        name: longName,
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 12),
      );
    });

    await tester.pumpWidget(
      buildApp(
        openStore: () async => store!,
        now: () => DateTime(2026, 12, 12),
        themeMode: ThemeMode.dark,
      ),
    );
    await pumpUntilIdle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(longName), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
    expect(find.text('Ajouter une dépense'), findsOneWidget);

    await disposeApp(tester);
  });
}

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

class _GatedDatabaseFactory implements DatabaseFactory {
  _GatedDatabaseFactory(this._inner, this._gate);

  final DatabaseFactory _inner;
  final _ReadGate _gate;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    return _GatedDatabase(
      await _inner.openDatabase(path, options: options),
      _gate,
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
  _GatedDatabase(this._inner, this._gate);

  final Database _inner;
  final _ReadGate _gate;

  @override
  String get path => _inner.path;

  @override
  bool get isOpen => _inner.isOpen;

  @override
  Future<void> close() => _inner.close();

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _inner.execute(sql, arguments);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) => _inner.insert(
    table,
    values,
    nullColumnHack: nullColumnHack,
    conflictAlgorithm: conflictAlgorithm,
  );

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) => _inner.update(
    table,
    values,
    where: where,
    whereArgs: whereArgs,
    conflictAlgorithm: conflictAlgorithm,
  );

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
    final rows = await _inner.query(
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
    await _gate.afterQuery();
    return rows;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
