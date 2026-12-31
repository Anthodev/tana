import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/main.dart';
import 'package:tana/payments/currency.dart';
import 'package:tana/payments/payment_format.dart';
import 'package:tana/payments/payment_store.dart';

final _today = DateTime(2026, 12, 14);

class _Rates implements FxProvider {
  int calls = 0;
  Completer<List<FxRate>>? pending;
  List<FxRate> rates = [
    FxRate(
      date: DateTime.utc(2026, 12, 11),
      sourceRate: '1',
      targetRate: '1.25',
    ),
    FxRate(
      date: DateTime.utc(2026, 12, 14),
      sourceRate: '1',
      targetRate: '1.50',
    ),
  ];

  @override
  Future<List<FxRate>> fetch(LedgerCurrency from, LedgerCurrency to) async {
    calls++;
    return pending?.future ?? rates;
  }
}

class _App {
  _App(this.tester);
  final WidgetTester tester;
  final rates = _Rates();
  late Directory directory;
  late PaymentStore store;

  Future<void> start({bool populated = false}) async {
    directory = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('tana_fx_'),
    ))!;
    addTearDown(() async {
      await store.close();
      await directory.delete(recursive: true);
    });
    await _open();
    await tester.runAsync(() async {
      await store.setLanguage(populated ? AppLanguage.en : AppLanguage.fr);
      if (populated) {
        await store.addPayment(
          name: 'Past',
          amountCents: 1000,
          date: DateTime(2026, 12, 13),
        );
        await store.addPayment(
          name: 'Future',
          amountCents: 500,
          date: DateTime(2026, 12, 15),
        );
        await store.setSpendingLimit(4000);
      }
    });
    await _launch();
  }

  Future<void> _open() async {
    store = (await tester.runAsync(
      () => PaymentStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: '${directory.path}/ledger.db',
        now: () => _today,
      ),
    ))!;
  }

  Future<void> _launch() async {
    await tester.pumpWidget(
      MainApp(
        openStore: () async => store,
        now: () => _today,
        fxProvider: rates,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> relaunch() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _open();
    await _launch();
  }

  Future<void> tap(String label) async {
    final finder = switch (label) {
      'Settings' ||
      'Réglages' ||
      'Add an expense' => find.bySemanticsLabel(label),
      _ => find.text(label),
    };
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> chooseDollar() async {
    await tap('Currency');
    await tap('USD · US dollar');
  }
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await initializePaymentDateFormatting();
  });

  testWidgets(
    'empty ledger switches offline, yen entry stays exact across language and restart',
    (tester) async {
      final app = _App(tester);
      await app.start();
      await app.tap('Réglages');
      await app.tap('Devise');
      await app.tap('JPY · Yen japonais');
      expect(find.text('JPY'), findsOneWidget);
      expect(app.rates.calls, 0);
      await app.tap('English');
      await app.tap('Back');
      expect(find.text('¥0'), findsOneWidget);

      await app.tap('Add an expense');
      await app.tap('Payment');
      await tester.enterText(find.byType(EditableText), 'Tea');
      await app.tap('Next');
      expect(find.text('Amount (¥)'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '9.99');
      await app.tap('Next');
      expect(
        find.text('Enter a whole number greater than zero.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(EditableText), '1234');
      await app.tap('Next');
      await app.tap('Once');
      expect(find.text('¥1,234'), findsOneWidget);
      await app.tap('Save');
      await app.relaunch();
      expect(find.text('¥1,234'), findsWidgets);
      await app.tap('Tea');
      expect(find.text('¥1,234'), findsOneWidget);
      await app.tap('Edit');
      expect(find.text('1234'), findsOneWidget);
      expect(app.rates.calls, 0);
    },
  );

  testWidgets(
    'a limit alone requires review with both published legs in French',
    (tester) async {
      final app = _App(tester);
      await app.start();
      await app.tap('Réglages');
      await app.tap('Devise');
      await app.tap('USD · Dollar américain');
      await app.tap('Plafond mensuel par défaut');
      expect(find.text(r'Montant ($)'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '10,50');
      await app.tap('Enregistrer');
      app.rates.rates = [
        FxRate(
          date: DateTime.utc(2026, 12, 14),
          sourceRate: '1.50',
          targetRate: '0.75',
        ),
      ];
      await app.tap('Devise');
      await app.tap('GBP · Livre sterling');
      expect(find.text('Aperçu de la conversion'), findsOneWidget);
      expect(find.textContaining('BCE'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('1 EUR = 1,50 USD = 0,75 GBP'), findsOneWidget);
      await app.tap('Confirmer la conversion');
      expect(find.text('5,25\u00a0£'), findsOneWidget);
      expect(find.text('GBP'), findsOneWidget);
      expect(app.rates.calls, 1);
    },
  );

  testWidgets(
    'published dates, preview, cancel and confirm refresh both amounts and limits',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = _App(tester);
      await app.start(populated: true);
      await app.tap('Settings');
      await app.chooseDollar();
      expect(find.text('Conversion preview'), findsOneWidget);
      expect(find.text('€15.00'), findsOneWidget);
      expect(find.text(r'$20.00'), findsOneWidget);
      expect(find.textContaining('ECB'), findsOneWidget);
      expect(find.textContaining('not live quotes'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('11 December 2026'), findsOneWidget);
      expect(find.text('1 EUR = 1.25 USD'), findsOneWidget);
      expect(find.text('14 December 2026'), findsOneWidget);
      expect(find.text('1 EUR = 1.50 USD'), findsOneWidget);
      await app.tap('Cancel');
      expect(find.text('EUR'), findsOneWidget);
      expect(find.text('€40.00'), findsOneWidget);
      await app.chooseDollar();
      expect(find.text('€15.00'), findsOneWidget);
      app.rates.rates = [];
      await app.tap('Confirm conversion');
      expect(app.rates.calls, 2);
      expect(find.text('USD'), findsOneWidget);
      expect(find.text(r'$60.00'), findsOneWidget);
      await app.tap('Back');
      expect(find.text(r'$20.00'), findsOneWidget);
      expect(find.text(r'$12.50'), findsOneWidget);
      expect(find.text(r'$7.50'), findsOneWidget);
      expect(find.textContaining(r'/ $60'), findsOneWidget);
      await app.relaunch();
      expect(find.text(r'$20.00'), findsOneWidget);
      expect(app.rates.calls, 2);
    },
  );

  testWidgets(
    'a failed commit requires a new preview and leaves the currency unchanged',
    (tester) async {
      final app = _App(tester);
      await app.start(populated: true);
      await app.tap('Settings');
      await app.chooseDollar();
      // Invalidate the snapshot before confirmation.
      await tester.runAsync(() => app.store.setSpendingLimit(3000));
      await app.tap('Confirm conversion');
      expect(
        find.textContaining('Could not save the conversion'),
        findsOneWidget,
      );
      expect(find.text('Confirm conversion'), findsNothing);
      await app.tap('Retry');
      expect(app.rates.calls, 2);
      expect(find.text('€15.00'), findsOneWidget);
      await app.tap('Cancel');
      expect(find.text('EUR'), findsOneWidget);
    },
  );

  testWidgets(
    'cancel pending fetch, missing rates and retry never apply without review',
    (tester) async {
      final app = _App(tester);
      await app.start(populated: true);
      final pending = Completer<List<FxRate>>();
      app.rates.pending = pending;
      await app.tap('Settings');
      await app.chooseDollar();
      await app.tap('Cancel');
      pending.complete(app.rates.rates);
      await tester.pumpAndSettle();
      expect(find.text('EUR'), findsOneWidget);
      app.rates.pending = null;
      final rates = app.rates.rates;
      app.rates.rates = [rates.last];
      await app.chooseDollar();
      expect(
        find.textContaining('Some rates may be unavailable'),
        findsOneWidget,
      );
      expect(find.text('Confirm conversion'), findsNothing);
      app.rates.rates = rates;
      await app.tap('Retry');
      expect(find.text('Conversion preview'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await app.tap('Back');
      expect(find.text('€15.00'), findsOneWidget);
    },
  );
}
