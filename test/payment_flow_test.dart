import 'dart:io';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/main.dart';
import 'package:tana/payments/payment_format.dart';
import 'package:tana/payments/payment_store.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await initializePaymentDateFormatting();
  });

  _flowTest('records a payment, preserves draft on Back, and reopens detail', (
    app,
  ) async {
    final tester = app.tester;
    app.expectFold('0,00\u00a0€');
    expect(find.text('Aucune précommande ce mois-ci.'), findsOneWidget);
    expect(find.text('Aucune ce mois-ci.'), findsOneWidget);

    await app.tap('Ajouter une dépense');
    expect(find.text('Étape 01 · Type'), findsOneWidget);
    expect(find.text('Abonnement'), findsNothing);
    final title = tester.element(find.text('Type de dépense'));
    expect(Focus.of(title).hasPrimaryFocus, isTrue);
    await app.tap('Paiement');
    expect(find.text('Étape 02 · Nom'), findsOneWidget);
    expect(find.text('Précommande'), findsNothing);
    expect(app.input.focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await app.enter('   ');
    await app.submitField();
    expect(find.text('Indiquez un nom.'), findsOneWidget);
    expect(find.text('Étape 02 · Nom'), findsOneWidget);
    expect(app.input.focusNode.hasPrimaryFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    await app.enter('Café');
    await app.tap('Suivant');
    expect(find.text('Étape 03 · Montant'), findsOneWidget);
    expect(app.input.focusNode.hasFocus, isTrue);
    expect(
      app.input.keyboardType,
      const TextInputType.numberWithOptions(decimal: true),
    );
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('0,00'), findsOneWidget);
    await app.enter('1,234');
    await app.submitField();
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    expect(find.text('Étape 03 · Montant'), findsOneWidget);
    expect(app.input.focusNode.hasPrimaryFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await app.enter('0');
    await app.tap('Suivant');
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    expect(find.text('Étape 03 · Montant'), findsOneWidget);

    await app.enter('12,50');
    await app.tap('Retour');
    expect(app.input.controller.text, 'Café');
    await app.submitField();
    expect(app.input.controller.text, '12,50');
    await app.submitField();
    expect(find.text('Étape 04 · Récurrence'), findsOneWidget);
    expect(find.text('Tous les mois'), findsNothing);
    expect(find.text('Tous les ans'), findsNothing);
    await app.systemBack();
    expect(find.text('Étape 03 · Montant'), findsOneWidget);
    expect(app.input.controller.text, '12,50');
    await app.tap('Suivant');
    await app.tap('Une seule fois');
    expect(find.text('Étape 05 · Récapitulatif'), findsOneWidget);
    expect(find.text('12 décembre 2026'), findsOneWidget);
    var previousRowTop = 0.0;
    for (final label in [
      'Type',
      'Nom',
      'Montant',
      'Récurrence',
      'Date du paiement',
    ]) {
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(top, greaterThan(previousRowTop));
      previousRowTop = top;
    }
    await app.tap('Date du paiement');
    final picker = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
    expect(picker.firstDate, DateTime(1));
    expect(picker.lastDate, DateTime(9999, 12, 31));
    expect(picker.currentDate, DateTime(2026, 12, 12));
    expect(picker.initialDate, picker.currentDate);
    await app.tap('Annuler');
    expect(find.text('12 décembre 2026'), findsOneWidget);

    await app.save();
    await app.waitFor(find.text('Café'));
    await tester.pumpAndSettle();
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
    expect(
      tester
          .getSemantics(find.text('Fiche enregistrée.'))
          .getSemanticsData()
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await app.tap('Café');
    app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    expect(find.text('Fiche enregistrée.'), findsNothing);
    await app.systemBack();

    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    await app.enter('Brouillon');
    await app.systemBack();
    expect(find.text('Étape 01 · Type'), findsOneWidget);
    await app.tap('Paiement');
    expect(app.input.controller.text, 'Brouillon');
    await app.tap('Retour');
    await app.systemBack();
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('Brouillon'), findsNothing);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
    await app.tap('Ajouter une dépense');
    await app.tap('Retour');
    expect(find.text('Décembre 2026'), findsOneWidget);
  });

  _flowTest('keyboard activation of Retour focuses the previous input', (
    app,
  ) async {
    final tester = app.tester;
    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    await app.enter('Café');
    await app.submitField();
    expect(find.text('Étape 03 · Montant'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    final back = tester.element(find.text('Retour'));
    expect(Focus.of(back).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Étape 02 · Nom'), findsOneWidget);
    expect(app.input.controller.text, 'Café');
    expect(app.input.focusNode.hasPrimaryFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  _flowTest('saves an off-month payment and reads that month on resume', (
    app,
  ) async {
    await app.recap('Café', '12,50');
    await app.save();
    await app.waitFor(find.text('Café'));
    await app.tester.pumpAndSettle();

    await app.recap('Train', '8,00');
    await app.tap('Date du paiement');
    final dialog = find.byType(DatePickerDialog);
    await app.tester.tap(find.byTooltip('Mois suivant'));
    await app.tester.pumpAndSettle();
    final firstOfMonth = find
        .descendant(of: dialog, matching: find.text('1'))
        .hitTestable();
    await app.tester.tap(firstOfMonth);
    await app.tester.pumpAndSettle();
    await app.tap('OK');
    expect(find.text('1 janvier 2027'), findsOneWidget);
    await app.tap('Retour');
    await app.tap('Une seule fois');
    expect(find.text('1 janvier 2027'), findsOneWidget);
    await app.save();
    await app.tester.pumpAndSettle();
    expect(find.text('Fiche enregistrée.'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('Train'), findsNothing);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));

    // The off-month payment is committed and persisted even though the
    // displayed month excludes it.
    final january = await app.tester.runAsync(
      () => app.store.readMonth(DateTime(2027, 1)),
    );
    expect(january?.payments.single.name, 'Train');
    expect(january?.totalCents, BigInt.from(800));

    final binding = app.tester.binding;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    app.now = DateTime(2027, 1, 1);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await app.waitFor(find.text('Train'));
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Café'), findsNothing);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));
  });

  _flowTest(
    'changes month at midnight without a lifecycle event',
    (app) async {
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(find.text('Café'), findsOneWidget);
      expect(find.text('Train'), findsNothing);
      app.now = DateTime(2027, 1, 1);
      await app.tester.pump(const Duration(seconds: 1));
      await app.waitFor(find.text('Train'));
      expect(find.text('Janvier 2027'), findsOneWidget);
      expect(find.text('Café'), findsNothing);
      expect(find.text('8,00\u00a0€'), findsNWidgets(2));
    },
    initialNow: () => DateTime(2026, 12, 31, 23, 59, 59),
    seed: (store) async {
      await store.addPayment(
        name: 'Café',
        amountCents: 1250,
        paidOn: DateTime(2026, 12, 31),
      );
      await store.addPayment(
        name: 'Train',
        amountCents: 800,
        paidOn: DateTime(2027, 1, 1),
      );
    },
  );

  _flowTest('a failed home refresh does not relabel an already saved payment', (
    app,
  ) async {
    await app.execute('''
      CREATE TRIGGER create_corrupt_test_row AFTER INSERT ON payments
      WHEN NEW.name <> 'test corrupt row'
      BEGIN
        INSERT INTO payments (name, amount_cents, paid_on)
        VALUES ('test corrupt row', 'not an integer', NEW.paid_on);
      END
    ''');
    await app.recap('Café', '12,50');
    await app.save();
    expect(find.text('Fiche enregistrée.'), findsOneWidget);
    const readError = 'Impossible de charger les dépenses.';
    await app.waitFor(find.text(readError, skipOffstage: false));
    expect(find.text('Fiche enregistrée.'), findsOneWidget);
    expect(find.text('Café'), findsNothing);

    await app.execute('DROP TRIGGER create_corrupt_test_row');
    await app.execute("DELETE FROM payments WHERE name = 'test corrupt row'");
    await app.press('Réessayer');
    await app.waitFor(find.text('Café'));
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
  });

  _flowTest('keeps a failed draft and commits only once on rapid taps', (
    app,
  ) async {
    await app.execute('''
      CREATE TRIGGER reject_test_insert BEFORE INSERT ON payments
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
    await app.recap('Café', '12,50');
    await app.press('Enregistrer');
    await app.waitFor(find.text('Impossible d’enregistrer le paiement.'));
    expect(find.text('Étape 05 · Récapitulatif'), findsOneWidget);
    expect(find.text('Fiche enregistrée.'), findsNothing);
    expect(find.text('Café'), findsWidgets);
    expect(find.text('12,50\u00a0€'), findsOneWidget);
    expect(find.text('12 décembre 2026'), findsOneWidget);

    await app.execute('DROP TRIGGER reject_test_insert');
    final save = find.text('Enregistrer');
    await app.tester.ensureVisible(save);
    final savePosition = app.tester.getCenter(save);
    final backPosition = app.tester.getCenter(find.text('Retour'));
    // Deliver attempts to save, leave, and save again before the write settles.
    for (final (index, position) in [
      savePosition,
      backPosition,
      savePosition,
    ].indexed) {
      final pointer = index + 42;
      app.tester.binding.handlePointerEvent(
        PointerDownEvent(pointer: pointer, position: position),
      );
      app.tester.binding.handlePointerEvent(
        PointerUpEvent(pointer: pointer, position: position),
      );
    }
    await app.waitFor(find.text('Fiche enregistrée.'));
    await app.tester.pumpAndSettle();
    await app.waitFor(find.text('Café'));
    await app.tester.pumpAndSettle();
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
    expect(find.text('25,00\u00a0€'), findsNothing);
    await app.tap('Café');
    app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    await app.tap('Retour');
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
  });

  for (final brightness in Brightness.values) {
    _flowTest('wraps a long payment at both sizes in ${brightness.name}', (
      app,
    ) async {
      final tester = app.tester;
      final name = 'Collection' * 12;
      app.expectFold('0,00\u00a0€');
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      app.expectFold('0,00\u00a0€');
      expect(
        Theme.of(tester.element(find.text('Total du mois'))).brightness,
        brightness,
      );

      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      await app.enter(name);
      await app.tap('Suivant');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(find.text('Montant (€)').hitTestable(), findsOneWidget);
      await app.enter('12,50');
      await app.tap('Suivant');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await app.tap('Une seule fois');
      expect(tester.getSize(find.text(name).last).height, greaterThan(48));
      await app.save();
      await app.waitFor(find.text(name));
      await tester.pumpAndSettle();
      app.expectFold('12,50\u00a0€');
      expect(tester.getSize(find.text(name)).height, greaterThan(32));
      expect(tester.takeException(), isNull);
      final rowAmount = find.text('12,50\u00a0€').last;
      await tester.ensureVisible(rowAmount);
      await tester.tap(rowAmount);
      await tester.pumpAndSettle();
      app.expectDetail(name, '12,50\u00a0€', '12 décembre 2026');
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.text(name)).height, greaterThan(62));
      expect(tester.takeException(), isNull);
    }, brightness: brightness);
  }
}

void _flowTest(
  String description,
  Future<void> Function(_Flow app) body, {
  Brightness brightness = Brightness.light,
  DateTime Function()? initialNow,
  Future<void> Function(PaymentStore)? seed,
}) {
  testWidgets(description, (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final app = (await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp('tana_flow_test_');
      final path = '${directory.path}/tana.db';
      final store = await PaymentStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: path,
      );
      await seed?.call(store);
      return _Flow(
        tester,
        directory,
        path,
        store,
        initialNow?.call() ?? DateTime(2026, 12, 12),
      );
    }))!;
    try {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MainApp(openStore: () async => app.store, now: () => app.now),
      );
      await app.waitFor(find.text('Dépenses'));
      await tester.pumpAndSettle();
      await body(app);
    } finally {
      // Cancel MainApp's pending month-boundary timer before tearing down the DB.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() => app.directory.delete(recursive: true));
    }
  });
}

class _Flow {
  _Flow(this.tester, this.directory, this.path, this.store, this.now);

  final WidgetTester tester;
  final Directory directory;
  final String path;
  final PaymentStore store;
  DateTime now;

  Finder get _entry => find.byType(EditableText);
  EditableText get input => tester.widget<EditableText>(_entry);

  Future<void> waitFor(Finder finder) async {
    for (var frame = 0; frame < 60 && finder.evaluate().isEmpty; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      // Allow real SQLite/file work to advance without settling a loading spinner.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(finder, findsOneWidget);
  }

  Future<void> tap(String label) async {
    await press(label);
    await tester.pumpAndSettle();
  }

  Future<void> press(String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
  }

  Future<void> enter(String text) => tester.enterText(_entry, text);

  Future<void> submitField() async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> systemBack() async {
    tester.testTextInput.hide();
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
  }

  Future<void> recap(String name, String amount) async {
    await tap('Ajouter une dépense');
    await tap('Paiement');
    await enter(name);
    await tap('Suivant');
    await enter(amount);
    await tap('Suivant');
    await tap('Une seule fois');
  }

  Future<void> save() async {
    await press('Enregistrer');
    await waitFor(find.text('Fiche enregistrée.'));
    await tester.pumpAndSettle();
  }

  void expectFold(String amount) {
    expect(find.text('Décembre 2026').hitTestable(), findsOneWidget);
    expect(find.text('Total du mois').hitTestable(), findsOneWidget);
    expect(find.text(amount).hitTestable(), findsWidgets);
    expect(find.text('Ajouter une dépense').hitTestable(), findsOneWidget);
  }

  void expectDetail(String name, String amount, String date) {
    for (final label in [
      'Retour',
      'Paiement',
      name,
      amount,
      'Récurrence',
      'Ponctuelle',
      'Date du paiement',
      date,
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Modifier'), findsNothing);
  }

  Future<void> execute(String sql) async {
    await tester.runAsync(() async {
      final database = await databaseFactoryFfiNoIsolate.openDatabase(
        path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        await database.execute(sql);
      } finally {
        await database.close();
      }
    });
  }
}
