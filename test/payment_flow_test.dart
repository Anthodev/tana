import 'dart:async';
import 'dart:io';
import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/main.dart';
import 'package:tana/halo/halo.dart';
import 'package:tana/payments/payment_format.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/recurrence.dart';

const _deleteLabel = 'Supprimer';
const _deleteTitle = 'Supprimer ce paiement ?';
const _releaseDateLabel = 'Date de sortie';
const _includePreordersLabel = 'Inclure les précommandes dans le total';

Finder _deleteDialogAction(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(TextButton, label),
);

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
    expect(find.text('Abonnement'), findsOneWidget);
    final title = tester.element(find.text('Type de dépense'));
    expect(Focus.of(title).hasPrimaryFocus, isTrue);
    await app.tap('Paiement');
    expect(find.text('Étape 02 · Nom'), findsOneWidget);
    expect(find.text('Précommande'), findsOneWidget);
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
    expect(find.text('Une seule fois'), findsOneWidget);
    expect(find.text('Tous les mois'), findsOneWidget);
    expect(find.text('Tous les ans'), findsOneWidget);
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
    final picker = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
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

  _flowTest('creates preorders only in their chosen release month', (
    app,
  ) async {
    final tester = app.tester;
    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    await app.enter('Figurine');
    await app.tap('Suivant');
    await app.enter('17');
    await app.tap('Suivant');
    await app.tap('Tous les mois');
    expect(find.text('Étape 05 · Date'), findsOneWidget);
    await app.tap('Retour');
    await app.systemBack();
    await app.tap('Retour');
    expect(app.input.controller.text, 'Figurine');

    await app.tap('Précommande');
    await app.enter('   ');
    await app.submitField();
    expect(find.text(kInvalidPaymentNameMessage), findsOneWidget);
    await app.enter('Figurine');
    await app.tap('Suivant');
    expect(app.input.controller.text, '17');
    await app.enter('0');
    await app.submitField();
    expect(find.text(kInvalidPaymentAmountMessage), findsOneWidget);
    await app.enter('17');
    await app.tap('Suivant');
    expect(find.text('Tous les mois'), findsNothing);
    expect(find.text('Tous les ans'), findsNothing);
    await app.tap('Une seule fois');
    expect(find.text('Étape 05 · Date'), findsOneWidget);
    expect(find.text(_releaseDateLabel), findsOneWidget);
    await app.tap('Choisir une date');
    expect(
      tester
          .widget<DatePickerDialog>(find.byType(DatePickerDialog))
          .initialDate,
      DateTime(2026, 12, 12),
    );
    await app.tap('Annuler');
    expect(find.text('Choisir une date'), findsOneWidget);
    final next = find.widgetWithText(HaloPrimaryButton, 'Suivant');
    BoxDecoration nextFace() => tester
        .widget<AnimatedContainer>(
          find.descendant(of: next, matching: find.byType(AnimatedContainer)),
        )
        .decoration! as BoxDecoration;
    expect(tester.widget<HaloPrimaryButton>(next).onPressed, isNull);
    final disabledFace = nextFace();
    expect(disabledFace.gradient, isNull);
    expect(disabledFace.color, isNotNull);
    expect(disabledFace.boxShadow, isEmpty);
    await app.tap('Choisir une date');
    await app.chooseDate(day: '30');
    expect(nextFace().gradient, isNotNull);
    expect(nextFace().boxShadow, isNotEmpty);
    await app.tap('Suivant');
    expect(find.text('Étape 06 · Récapitulatif'), findsOneWidget);
    await app.tap('Retour');
    expect(find.text('30 décembre 2026'), findsOneWidget);
    await app.tap('Suivant');
    await app.tap(_releaseDateLabel);
    await app.chooseDate(day: '31');
    for (final label in [
      'Type',
      'Précommande',
      'Récurrence',
      'Ponctuelle',
      _releaseDateLabel,
      '31 décembre 2026',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await app.save();
    await app.waitFor(find.text('Figurine'));
    expect(
      tester
          .getSemantics(find.text('Fiche enregistrée.'))
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    expect(find.text('17,00\u00a0€'), findsNWidgets(2));
    await app.tap('Figurine');
    app.expectDetail(
      'Figurine',
      '17,00\u00a0€',
      '31 décembre 2026',
      preorder: true,
    );
    await app.tap('Retour');

    await app.addPreorder('Sac', '30', day: '1', monthTooltip: 'Mois suivant');
    await app.waitFor(find.text('Figurine'));
    expect(find.text('Sac'), findsNothing);
    expect(find.text('17,00\u00a0€'), findsNWidgets(2));
    app.now = DateTime(2027, 1, 1);
    await app.relaunch();
    expect(find.text('Figurine'), findsNothing);
    expect(find.text('30,00\u00a0€'), findsNWidgets(2));
    await app.tap('Sac');
    app.expectDetail('Sac', '30,00\u00a0€', '1 janvier 2027', preorder: true);
  });

  _flowTest('scrolls the preorder key above the keyboard at compact size', (
    app,
  ) async {
    final tester = app.tester;
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    expect(tester.testTextInput.isVisible, isTrue);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await app.enter('Jeu');
    final preorder = find.text('Précommande');
    await tester.ensureVisible(preorder);
    expect(preorder.hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('Choisir une source'))).hasPrimaryFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(preorder)).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(preorder.hitTestable(), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Précommande'))
          .flagsCollection
          .isChecked,
      CheckedState.isTrue,
    );
    expect(tester.takeException(), isNull, reason: 'Name with keyboard');
    await app.tap('Suivant');
    expect(find.text('Étape 03 · Montant'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'Amount with keyboard');
  });

  _flowTest('edits the release date and deletes a different preorder', (
    app,
  ) async {
    final tester = app.tester;
    await app.addPreorder('Figurine', '17', day: '31');
    await app.waitFor(find.text('Figurine'));
    await app.addPreorder('Album', '3', day: '1');
    await app.waitFor(find.text('20,00\u00a0€'));
    await app.tap('Figurine');
    for (final back in [() => app.tap('Retour'), app.systemBack]) {
      await app.tap('Modifier');
      expect(find.text('Précommande'), findsWidgets);
      expect(find.text('Ponctuelle'), findsOneWidget);
      await tester.enterText(app.editName, 'Brouillon');
      await app.tap(_releaseDateLabel);
      await app.chooseDate(monthTooltip: 'Mois suivant', day: '1');
      await back();
      app.expectDetail(
        'Figurine',
        '17,00\u00a0€',
        '31 décembre 2026',
        preorder: true,
      );
      expect(find.text('Fiche enregistrée.'), findsNothing);
    }

    await app.tap('Modifier');
    await tester.enterText(app.editName, 'Figurine collector');
    await tester.enterText(app.editAmount, '18');
    await app.tap(_releaseDateLabel);
    await app.chooseDate(monthTooltip: 'Mois suivant', day: '1');
    await app.saveEdit();
    app.expectDetail(
      'Figurine collector',
      '18,00\u00a0€',
      '1 janvier 2027',
      preorder: true,
    );
    expect(
      tester
          .getSemantics(find.text('Fiche enregistrée.'))
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await app.systemBack();
    await app.waitFor(find.text('Album'));
    expect(find.text('Figurine collector'), findsNothing);
    expect(find.text('3,00\u00a0€'), findsNWidgets(2));
    await app.tap('Album');
    await app.tap(_deleteLabel);
    await app.tap('Annuler');
    app.expectDetail('Album', '3,00\u00a0€', '1 décembre 2026', preorder: true);
    await app.tap(_deleteLabel);
    await app.confirmDelete();
    final emptyShelf = find.text('Aucune précommande ce mois-ci.');
    await app.waitFor(emptyShelf);
    await tester.pumpAndSettle();
    expect(find.text('Album'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    await app.relaunch();
    expect(emptyShelf, findsOneWidget);
    expect(find.text('0,00\u00a0€'), findsOneWidget);
    app.now = DateTime(2027, 1, 1);
    await app.relaunch();
    await app.tap('Figurine collector');
    app.expectDetail(
      'Figurine collector',
      '18,00\u00a0€',
      '1 janvier 2027',
      preorder: true,
    );
  });

  _flowTest('toggles only the monthly total and persists the setting', (
    app,
  ) async {
    final tester = app.tester;
    final switchLabel = find.bySemanticsLabel(_includePreordersLabel);
    Tristate toggleState() =>
        tester.getSemantics(switchLabel).flagsCollection.isToggled;

    void expectDecember({required bool included}) {
      expect(
        find.text(included ? '40,00\u00a0€' : '20,00\u00a0€'),
        findsOneWidget,
      );
      expect(
        find.text(
          included
              ? 'Précommandes du mois incluses.'
              : 'Précommandes du mois exclues.',
        ),
        findsOneWidget,
      );
      for (final section in ['À recevoir', 'Dépenses']) {
        expect(
          find.descendant(
            of: find.ancestor(
              of: find.text(section),
              matching: find.byType(Row),
            ),
            matching: find.text('02'),
          ),
          findsOneWidget,
        );
      }
      final cards = [find.text('Album'), find.text('Figurine')];
      for (final card in cards) {
        expect(card, findsOneWidget);
      }
      expect(
        tester.getTopLeft(cards.first).dy,
        lessThan(tester.getTopLeft(cards.last).dy),
      );
      expect(find.text('Sac'), findsNothing);
      expect(find.text('Café'), findsOneWidget);
      expect(find.text('Musique'), findsOneWidget);
    }

    expectDecember(included: true);
    for (final include in [false, true, false]) {
      await app.tap('Réglages');
      expect(find.text('Préférences'), findsOneWidget);
      expect(
        find.text('Les précommandes restent visibles dans « À recevoir ».'),
        findsOneWidget,
      );
      expect(toggleState(), include ? Tristate.isFalse : Tristate.isTrue);
      await app.tap(_includePreordersLabel);
      final committed = include ? Tristate.isTrue : Tristate.isFalse;
      for (var frame = 0; frame < 60 && toggleState() != committed; frame++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(toggleState(), committed);
      await app.tap('Retour');
      expectDecember(included: include);
      expect(
        Focus.of(tester.element(find.text('Réglages'))).hasPrimaryFocus,
        isTrue,
      );
    }
    await app.relaunch();
    expectDecember(included: false);
    await app.tap('Réglages');
    expect(toggleState(), Tristate.isFalse);
    await app.systemBack();
    expectDecember(included: false);
    expect(
      Focus.of(tester.element(find.text('Réglages'))).hasPrimaryFocus,
      isTrue,
    );
  }, seed: _seedDecemberPreorders);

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

    final january = await app.tester.runAsync(
      () => app.store.readMonth(DateTime(2027, 1)),
    );
    expect(january?.expenses.single.name, 'Train');
    expect(january?.totalCents(includePreorders: true), BigInt.from(800));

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
        date: DateTime(2026, 12, 31),
      );
      await store.addPayment(
        name: 'Train',
        amountCents: 800,
        date: DateTime(2027, 1, 1),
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

  _flowTest('edits a saved payment and keeps the committed detail on screen', (
    app,
  ) async {
    final tester = app.tester;

    await app.tap('Café');
    app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    await app.tap('Modifier');
    const editTitle = 'Modifier la fiche';
    expect(
      Focus.of(tester.element(find.text(editTitle))).hasPrimaryFocus,
      isTrue,
    );
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.widget<EditableText>(app.editName).controller.text, 'Café');
    expect(
      tester.widget<EditableText>(app.editAmount).controller.text,
      '12,50',
    );
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Paiement'), findsNWidgets(2));
    expect(find.text('Récurrence'), findsOneWidget);
    expect(find.text('Ponctuelle'), findsOneWidget);
    expect(find.text('12 décembre 2026'), findsOneWidget);

    await tester.enterText(app.editName, '   ');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(app.editAmount).focusNode.hasPrimaryFocus,
      isTrue,
    );
    await tester.enterText(app.editAmount, '0');
    const save = 'Enregistrer les modifications';
    await app.tap(save);
    expect(find.text(editTitle), findsOneWidget);
    expect(find.text(kInvalidPaymentNameMessage), findsOneWidget);
    expect(find.text(kInvalidPaymentAmountMessage), findsOneWidget);
    await tester.enterText(app.editName, 'Brouillon');
    await tester.pumpAndSettle();
    expect(find.text(kInvalidPaymentNameMessage), findsNothing);
    expect(find.text(kInvalidPaymentAmountMessage), findsOneWidget);
    await tester.enterText(app.editAmount, '80');
    await tester.pumpAndSettle();
    expect(find.text(kInvalidPaymentAmountMessage), findsNothing);
    await app.tap('Retour');
    app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    expect(Focus.of(tester.element(find.text('Café'))).hasPrimaryFocus, isTrue);

    await app.tap('Modifier');
    expect(tester.widget<EditableText>(app.editName).controller.text, 'Café');
    await tester.enterText(app.editName, 'Autre brouillon');
    await app.systemBack();
    app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    expect(find.text('Fiche enregistrée.'), findsNothing);
    await app.tap('Retour');
    expect(find.text('20,50\u00a0€'), findsOneWidget);

    await app.tap('Café');
    await app.tap('Modifier');
    await tester.enterText(app.editName, '  Café et gâteau  ');
    await tester.enterText(app.editAmount, '15,25');
    await app.saveEdit();
    app.expectDetail('Café et gâteau', '15,25\u00a0€', '12 décembre 2026');
    final status = find.text('Fiche enregistrée.');
    expect(tester.getSemantics(status).flagsCollection.isLiveRegion, isTrue);
    expect(
      Focus.of(tester.element(find.text('Café et gâteau'))).hasPrimaryFocus,
      isTrue,
    );

    await app.tap('Modifier');
    expect(
      tester.widget<EditableText>(app.editName).controller.text,
      'Café et gâteau',
    );
    expect(
      tester.widget<EditableText>(app.editAmount).controller.text,
      '15,25',
    );
    await app.systemBack();
    expect(status, findsOneWidget);
    await app.tap('Retour');
    await app.waitFor(find.text('23,25\u00a0€'));
    await app.relaunch();
    expect(find.text('23,25\u00a0€'), findsOneWidget);
    await app.tap('Café et gâteau');
    app.expectDetail('Café et gâteau', '15,25\u00a0€', '12 décembre 2026');
    expect(status, findsNothing);

    await app.tap(_deleteLabel);
    expect(
      find.text('Ce paiement sera définitivement supprimé.'),
      findsOneWidget,
    );
    await app.tap('Annuler');
    app.expectDetail('Café et gâteau', '15,25\u00a0€', '12 décembre 2026');

    await app.tap(_deleteLabel);
    await app.systemBack();
    app.expectDetail('Café et gâteau', '15,25\u00a0€', '12 décembre 2026');

    await app.tap(_deleteLabel);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.text(_deleteTitle), findsNothing);
    app.expectDetail('Café et gâteau', '15,25\u00a0€', '12 décembre 2026');
    await app.tap('Retour');
    expect(find.text('23,25\u00a0€'), findsOneWidget);

    await app.tap('Café et gâteau');
    await app.tap(_deleteLabel);
    await app.confirmDelete();
    await app.waitFor(find.text('Train'));
    await tester.pumpAndSettle();
    expect(find.text('Café et gâteau'), findsNothing);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));

    await app.relaunch();
    expect(find.text('Café et gâteau'), findsNothing);
    expect(find.text('Train'), findsOneWidget);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));
  }, seed: _seedDecemberPayments);

  _flowTest('moves a saved payment to the next month', (app) async {
    await app.tap('Café');
    await app.tap('Modifier');
    await app.tap('Date du paiement');
    final dialog = find.byType(DatePickerDialog);
    final tester = app.tester;
    expect(
      tester.widget<DatePickerDialog>(dialog).initialDate,
      DateTime(2026, 12, 12),
    );
    await tester.tap(find.byTooltip('Mois suivant'));
    await tester.pumpAndSettle();
    final firstOfMonth = find
        .descendant(of: dialog, matching: find.text('1'))
        .hitTestable();
    await tester.tap(firstOfMonth);
    await tester.pumpAndSettle();
    await app.tap('Annuler');
    expect(find.text('12 décembre 2026'), findsOneWidget);

    await app.tap('Date du paiement');
    await tester.tap(find.byTooltip('Mois suivant'));
    await tester.pumpAndSettle();
    await tester.tap(firstOfMonth);
    await tester.pumpAndSettle();
    await app.tap('OK');
    await app.saveEdit();
    app.expectDetail('Café', '12,50\u00a0€', '1 janvier 2027');

    await app.systemBack();
    await app.waitFor(find.text('Train'));
    expect(find.text('Café'), findsNothing);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));
    app.now = DateTime(2027, 1, 1);
    await app.relaunch();
    expect(find.text('Janvier 2027'), findsOneWidget);
    expect(find.text('Café'), findsOneWidget);
    expect(find.text('Train'), findsNothing);
    expect(find.text('12,50\u00a0€'), findsNWidgets(2));
    await app.tap('Café');
    app.expectDetail('Café', '12,50\u00a0€', '1 janvier 2027');
  }, seed: _seedDecemberPayments);

  _flowTest('retains a failed edit and commits only once despite rapid Back', (
    app,
  ) async {
    final tester = app.tester;
    await app.execute('''
      CREATE TRIGGER reject_test_update BEFORE UPDATE ON payments
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
    await app.tap('Café');
    await app.tap('Modifier');
    await tester.enterText(app.editName, 'Café et gâteau');
    await tester.enterText(app.editAmount, '15,25');
    final error = find.text('Impossible d’enregistrer le paiement.');
    const saveLabel = 'Enregistrer les modifications';
    await app.press(saveLabel);
    await app.waitFor(error);
    expect(find.text('Modifier la fiche'), findsOneWidget);
    expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
    expect(
      tester.widget<EditableText>(app.editName).controller.text,
      'Café et gâteau',
    );
    expect(
      tester.widget<EditableText>(app.editAmount).controller.text,
      '15,25',
    );
    expect(find.text('12 décembre 2026'), findsOneWidget);

    await app.execute('DROP TRIGGER reject_test_update');
    await app.execute('''
      CREATE TRIGGER reject_second_test_update BEFORE UPDATE ON payments
      WHEN OLD.name = 'Café et gâteau'
      BEGIN
        UPDATE payments SET name = 'Duplicate write' WHERE id = OLD.id;
        SELECT RAISE(IGNORE);
      END
    ''');
    await app.whileWritesBlocked(() async {
      final save = find.text(saveLabel);
      await tester.ensureVisible(save);
      final savePosition = tester.getCenter(save);
      final backPosition = tester.getCenter(find.text('Retour'));
      for (final (index, position) in [
        savePosition,
        backPosition,
        savePosition,
      ].indexed) {
        final pointer = index + 42;
        tester.binding.handlePointerEvent(
          PointerDownEvent(pointer: pointer, position: position),
        );
        tester.binding.handlePointerEvent(
          PointerUpEvent(pointer: pointer, position: position),
        );
      }
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Modifier la fiche'), findsOneWidget);
      await app.systemBack();
      expect(find.text('Modifier la fiche'), findsOneWidget);
      expect(find.text('Fiche enregistrée.'), findsNothing);
    });
    await app.waitFor(find.text('Fiche enregistrée.'));
    await tester.pumpAndSettle();
    app.expectDetail('Café et gâteau', '15,25\u00a0€', '12 décembre 2026');
    await app.tap('Retour');
    await app.waitFor(find.text('23,25\u00a0€'));
    expect(find.text('Café et gâteau'), findsOneWidget);
    expect(find.text('Train'), findsOneWidget);
  }, seed: _seedDecemberPayments);

  _flowTest('retries a failed deletion and blocks competing actions and Back', (
    app,
  ) async {
    final tester = app.tester;
    await app.execute('''
      CREATE TRIGGER reject_test_delete BEFORE DELETE ON payments
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
    await app.tap('Café');
    final detail = ModalRoute.of(tester.element(find.text('Modifier')))!;
    expect(detail.popDisposition, RoutePopDisposition.pop);
    await app.tap(_deleteLabel);
    await app.confirmDelete();
    final error = find.text('Impossible de supprimer le paiement.');
    await app.waitFor(error);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
    app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    expect(detail.popDisposition, RoutePopDisposition.pop);
    await app.execute('DROP TRIGGER reject_test_delete');
    await app.tap(_deleteLabel);
    expect(detail.popDisposition, RoutePopDisposition.doNotPop);
    await app.whileWritesBlocked(() async {
      final confirm = _deleteDialogAction(_deleteLabel);
      final onConfirm = tester.widget<TextButton>(confirm).onPressed!;
      await tester.tap(confirm);
      onConfirm();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text(_deleteTitle), findsNothing);
      expect(error, findsNothing);
      expect(detail.isCurrent, isTrue);
      expect(detail.popDisposition, RoutePopDisposition.doNotPop);
      app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');

      for (final label in ['Retour', 'Modifier', _deleteLabel]) {
        await app.tap(label);
        expect(find.text('Modifier la fiche'), findsNothing);
        expect(find.text(_deleteTitle), findsNothing);
        app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
      }
      await app.systemBack();
      app.expectDetail('Café', '12,50\u00a0€', '12 décembre 2026');
    });
    await app.waitFor(find.text('Train'));
    await tester.pumpAndSettle();
    expect(find.text('Café'), findsNothing);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));
  }, seed: _seedDecemberPayments);

  _flowTest('a failed home refresh does not relabel a committed deletion', (
    app,
  ) async {
    await app.execute('''
      CREATE TRIGGER corrupt_after_test_delete AFTER DELETE ON payments
      WHEN OLD.name = 'Café'
      BEGIN
        INSERT INTO payments (name, amount_cents, paid_on)
        VALUES ('test corrupt row', 'not an integer', OLD.paid_on);
      END
    ''');
    await app.tap('Café');
    await app.tap(_deleteLabel);
    await app.confirmDelete();
    await app.waitFor(find.text('Impossible de charger les dépenses.'));
    await app.tester.pumpAndSettle();
    expect(find.text('Impossible de supprimer le paiement.'), findsNothing);
    expect(find.text('Modifier'), findsNothing);
    expect(find.text('Café'), findsNothing);

    await app.execute("DELETE FROM payments WHERE name = 'test corrupt row'");
    await app.press('Réessayer');
    await app.waitFor(find.text('Train'));
    expect(find.text('Café'), findsNothing);
    expect(find.text('8,00\u00a0€'), findsNWidgets(2));
  }, seed: _seedDecemberPayments);

  _flowTest(
    'changes payment sources without overwriting a manual title',
    (app) async {
      final tester = app.tester;
      const chooseSource = 'Choisir une source';

      bool launcherFocused(String label) => tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, label))
          .focusNode!
          .hasPrimaryFocus;

      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      expect(app.input.focusNode.hasPrimaryFocus, isTrue);
      await app.tap(chooseSource);
      expect(
        Focus.of(tester.element(find.text(chooseSource))).hasPrimaryFocus,
        isTrue,
      );
      expect(find.text('Autre'), findsNothing);
      for (final label in ['Netflix', 'Spotify', 'YouTube Premium']) {
        expect(find.text(label), findsOneWidget);
      }
      await app.tap('Retour');
      expect(app.input.controller.text, isEmpty);
      expect(launcherFocused(chooseSource), isTrue);

      await app.tap('Suivant');
      expect(find.text(kInvalidPaymentNameMessage), findsOneWidget);
      await app.tap(chooseSource);
      await app.waitFor(find.text('Fnac'));
      await app.tap('Fnac');
      expect(app.input.controller.text, 'Fnac');
      expect(find.text(kInvalidPaymentNameMessage), findsNothing);
      expect(launcherFocused('Source : Fnac'), isTrue);

      await app.tap('Source : Fnac');
      final selectSpotify = tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Spotify'),
          )
          .onPressed!;
      selectSpotify();
      selectSpotify();
      await tester.pumpAndSettle();
      expect(app.input.controller.text, 'Spotify');
      await app.tap('Retirer la source');
      expect(app.input.controller.text, 'Spotify');
      expect(launcherFocused(chooseSource), isTrue);

      await app.enter('Casque');
      await app.tap(chooseSource);
      final staleSelection = tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Netflix'),
          )
          .onPressed!;
      expect(await tester.binding.handlePopRoute(), isTrue);
      staleSelection();
      await tester.pumpAndSettle();
      expect(app.input.controller.text, 'Casque');
      expect(launcherFocused(chooseSource), isTrue);
      await app.tap(chooseSource);
      await app.tap('Netflix');
      expect(app.input.controller.text, 'Casque');
      await app.tap('Source : Netflix');
      await app.waitFor(find.text('Fnac'));
      await app.tap('Fnac');
      expect(app.input.controller.text, 'Casque');

      await app.tap('Suivant');
      await app.enter('24,99');
      await app.tap('Suivant');
      await app.tap('Une seule fois');
      expect(find.text('Source'), findsOneWidget);
      expect(find.text('Fnac'), findsOneWidget);
      await app.save();
      await app.waitFor(find.text('Casque'));
      await app.tap('Casque');
      expect(find.text('Source'), findsOneWidget);
      expect(find.text('Fnac'), findsOneWidget);
      await app.tap('Modifier');
      await tester.enterText(app.editName, 'Écouteurs');
      await app.saveEdit();
      expect(find.text('Écouteurs'), findsOneWidget);
      expect(find.text('Source'), findsOneWidget);
      expect(find.text('Fnac'), findsOneWidget);
    },
    seed: (store) async {
      await store.createSource('Fnac');
    },
  );

  _flowTest(
    'uses a custom subscription source directly and preserves its draft on reselection',
    (app) async {
      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.waitFor(find.text('Fnac'));
      await app.tap('Fnac');
      expect(find.text('Étape 03 · Montant'), findsOneWidget);
      await app.enter('4,99');
      await app.tap('Retour');
      await app.waitFor(find.text('Fnac'));
      await app.tap('Fnac');
      expect(app.input.controller.text, '4,99');
      await app.tap('Suivant');
      await app.tap('Tous les mois');
      await app.tap('Suivant');
      expect(find.text('Source'), findsNothing);
      await app.save();
      await app.waitFor(find.text('Fnac'));
      await app.tap('Fnac');
      expect(find.text('Source'), findsNothing);
      expect(find.text('4,99\u00a0€'), findsOneWidget);
    },
    seed: (store) async {
      await store.createSource('Fnac');
    },
  );

  _flowTest('manages sources from Settings and keeps labels after deletion', (
    app,
  ) async {
    final tester = app.tester;
    const sourcesRow = 'Sources';
    const createSource = 'Créer une source';
    const createError = 'Impossible de créer la source.';
    const deleteTitle = 'Supprimer cette source ?';

    Finder dialogText(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(label),
    );
    Finder sourcesButton() => find.widgetWithText(OutlinedButton, sourcesRow);
    bool sourcesFocused() => tester
        .widget<OutlinedButton>(sourcesButton())
        .focusNode!
        .hasPrimaryFocus;
    bool launcherFocused(String label) =>
        Focus.of(tester.element(find.text(label))).hasPrimaryFocus;
    void expectLive(String text) => expect(
      tester.getSemantics(find.text(text)).flagsCollection.isLiveRegion,
      isTrue,
    );

    await app.tap('Réglages');
    await app.tap(sourcesRow);
    await app.waitFor(find.text('Aucune source personnalisée.'));
    await tester.pumpAndSettle();
    expect(launcherFocused(sourcesRow), isTrue);
    for (final label in ['Netflix', 'Spotify', 'YouTube Premium']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text(_deleteLabel), findsNothing);

    await app.tap(createSource);
    expect(app.input.focusNode.hasPrimaryFocus, isTrue);
    await app.tap('Créer');
    await app.waitFor(find.text('Indiquez un nom.'));
    await app.enter('  Fnac  ');
    await app.tap('Créer');
    await app.waitFor(find.text('Source créée.'));
    await tester.pumpAndSettle();
    await app.waitFor(find.text('Fnac'));
    expectLive('Source créée.');
    expect(launcherFocused(createSource), isTrue);

    await app.tap(createSource);
    await app.enter('fNaC');
    await app.tap('Créer');
    await app.waitFor(find.text('Ce nom de source existe déjà.'));
    await app.tap('Annuler');
    expect(find.byType(AlertDialog), findsNothing);

    await app.execute('''
      CREATE TRIGGER reject_test_source BEFORE INSERT ON expense_sources
      WHEN NEW.name = 'Cassé'
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
    await app.tap(createSource);
    await app.enter('Cassé');
    await app.tap('Créer');
    await app.waitFor(find.text(createError));
    expect(app.input.controller.text, 'Cassé');
    expect(dialogText(createSource), findsOneWidget);
    expectLive(createError);
    await app.tap('Annuler');
    expect(find.byType(AlertDialog), findsNothing);
    final afterFailure = (await tester.runAsync(
      () => app.store.listCustomSources(),
    ))!;
    expect(afterFailure.map((source) => source.name), ['Fnac']);

    await app.tap('Retour');
    expect(sourcesFocused(), isTrue);
    await app.tap('Retour');
    await app.waitFor(find.text('Décembre 2026'));

    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    await app.tap('Choisir une source');
    await app.waitFor(find.text('Fnac'));
    for (final label in ['Netflix', 'Spotify', 'YouTube Premium']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Autre'), findsNothing);
    await app.tap('Retour');
    expect(app.input.controller.text, isEmpty);
    expect(launcherFocused('Choisir une source'), isTrue);

    await app.tap('Choisir une source');
    await app.waitFor(find.text('Fnac'));
    await app.tap('Fnac');
    expect(app.input.controller.text, 'Fnac');
    expect(launcherFocused('Source : Fnac'), isTrue);

    await app.tap('Retirer la source');
    expect(app.input.controller.text, 'Fnac');
    expect(launcherFocused('Choisir une source'), isTrue);

    await app.tap('Choisir une source');
    await app.waitFor(find.text('Fnac'));
    await app.tap('Fnac');
    await app.enter('Casque');

    await app.tap('Source : Fnac');
    await app.waitFor(find.text('Netflix'));
    await app.tap('Netflix');
    expect(app.input.controller.text, 'Casque');
    await app.tap('Source : Netflix');
    await app.waitFor(find.text('Fnac'));
    await app.tap('Fnac');
    expect(app.input.controller.text, 'Casque');

    await app.tap('Suivant');
    await app.enter('24,99');
    await app.tap('Suivant');
    await app.tap('Une seule fois');
    expect(find.text('Source'), findsOneWidget);
    expect(find.text('Fnac'), findsOneWidget);
    await app.save();
    await app.waitFor(find.text('Casque'));
    await tester.pumpAndSettle();
    app.expectFold('24,99\u00a0€');

    await app.tap('Casque');
    expect(find.text('Source'), findsOneWidget);
    expect(find.text('Fnac'), findsOneWidget);
    await app.systemBack();

    await app.relaunch();
    await app.waitFor(find.text('Casque'));
    await app.tap('Ajouter une dépense');
    await app.tap('Abonnement');
    await app.waitFor(find.text('Fnac'));
    for (final label in ['Autre', 'Netflix', 'Spotify', 'YouTube Premium']) {
      expect(find.text(label), findsOneWidget);
    }
    await app.tap('Fnac');
    expect(find.text('Étape 03 · Montant'), findsOneWidget);
    await app.enter('4,99');
    await app.tap('Suivant');
    await app.tap('Tous les mois');
    await app.tap('Suivant');
    expect(find.text('Étape 06 · Récapitulatif'), findsOneWidget);
    expect(find.text('Source'), findsNothing);
    await app.save();
    await app.waitFor(find.text('Fnac'));
    await tester.pumpAndSettle();
    app.expectFold('29,98\u00a0€');
    await app.tap('Fnac');
    expect(find.text('Source'), findsNothing);
    await app.systemBack();

    await app.tap('Réglages');
    await app.tap(sourcesRow);
    await app.waitFor(find.text('Fnac'));
    await app.tap(_deleteLabel);
    expect(find.text(deleteTitle), findsOneWidget);
    expect(
      find.text('Les fiches existantes seront conservées.'),
      findsOneWidget,
    );
    expect(
      Focus.of(tester.element(dialogText('Annuler'))).hasPrimaryFocus,
      isTrue,
    );
    await app.tap('Annuler');
    expect(find.text(deleteTitle), findsNothing);
    expect(find.text('Fnac'), findsOneWidget);
    final kept = (await tester.runAsync(() => app.store.listCustomSources()))!;
    expect(kept.map((source) => source.name), ['Fnac']);

    await app.tap(_deleteLabel);
    await tester.tap(_deleteDialogAction(_deleteLabel));
    await app.waitFor(find.text('Source supprimée.'));
    await tester.pumpAndSettle();
    await app.waitFor(find.text('Aucune source personnalisée.'));
    expect(find.text('Fnac'), findsNothing);
    expect(find.text('Netflix'), findsOneWidget);
    expectLive('Source supprimée.');

    await app.tap('Retour');
    expect(sourcesFocused(), isTrue);
    await app.tap('Retour');
    await app.waitFor(find.text('Décembre 2026'));

    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    await app.tap('Choisir une source');
    await app.waitFor(find.text('Netflix'));
    expect(find.text('Fnac'), findsNothing);
    for (final label in ['Netflix', 'Spotify', 'YouTube Premium']) {
      expect(find.text(label), findsOneWidget);
    }
    await app.tap('Retour');
    await app.tap('Retour');
    await app.tap('Retour');
    await app.waitFor(find.text('Décembre 2026'));

    await app.tap('Ajouter une dépense');
    await app.tap('Abonnement');
    await app.waitFor(find.text('Netflix'));
    expect(find.text('Fnac'), findsNothing);
    expect(find.text('Autre'), findsOneWidget);
    await app.tap('Retour');
    await app.tap('Retour');
    await app.waitFor(find.text('Décembre 2026'));

    await app.relaunch();
    await app.waitFor(find.text('Casque'));
    app.expectFold('29,98\u00a0€');
    expect(find.text('Fnac'), findsOneWidget);
    await app.tap('Casque');
    expect(find.text('Source'), findsOneWidget);
    expect(find.text('Fnac'), findsOneWidget);
    await app.systemBack();
    await app.tap('Fnac');
    expect(find.text('Source'), findsNothing);
    await app.systemBack();
  });

  _flowTest(
    'saves a known monthly subscription due this month and reopens it',
    (app) async {
      final tester = app.tester;
      expect(find.text('Février 2027'), findsOneWidget);
      expect(find.text('0,00\u00a0€'), findsWidgets);

      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      expect(find.text('Étape 02 · Service'), findsOneWidget);
      for (final label in ['Autre', 'Netflix', 'Spotify', 'YouTube Premium']) {
        expect(find.text(label), findsOneWidget);
      }
      await app.tap('Netflix');
      expect(find.text('Étape 03 · Montant'), findsOneWidget);
      expect(find.text('Nom de la dépense'), findsNothing);
      expect(app.input.focusNode.hasFocus, isTrue);
      expect(
        app.input.keyboardType,
        const TextInputType.numberWithOptions(decimal: true),
      );
      expect(tester.testTextInput.isVisible, isTrue);

      await app.enter('12,50');
      await app.tap('Retour');
      expect(find.text('Étape 02 · Service'), findsOneWidget);
      await app.tap('Netflix');
      expect(find.text('Étape 03 · Montant'), findsOneWidget);
      expect(app.input.controller.text, '12,50');
      expect(app.input.focusNode.hasPrimaryFocus, isTrue);

      await app.tap('Suivant');
      expect(find.text('Étape 04 · Récurrence'), findsOneWidget);
      expect(find.text('Une seule fois'), findsNothing);
      expect(find.text('Tous les mois'), findsOneWidget);
      expect(find.text('Tous les ans'), findsOneWidget);
      await app.tap('Tous les mois');

      expect(find.text('Étape 05 · Date'), findsOneWidget);
      expect(find.text('Date du premier prélèvement'), findsOneWidget);
      expect(find.text('12 février 2027'), findsOneWidget);
      await app.tap('Date');
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.firstDate, DateTime(1));
      expect(picker.lastDate, DateTime(9999, 12, 31));
      expect(picker.currentDate, DateTime(2027, 2, 12));
      expect(picker.initialDate, picker.currentDate);
      await app.chooseDate(monthTooltip: 'Mois précédent', day: '31');
      expect(find.text('31 janvier 2027'), findsOneWidget);

      await app.tap('Retour');
      expect(find.text('Étape 04 · Récurrence'), findsOneWidget);
      await app.tap('Tous les mois');
      expect(find.text('Étape 05 · Date'), findsOneWidget);
      expect(find.text('31 janvier 2027'), findsOneWidget);
      await app.tap('Date');
      await app.tap('Annuler');
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('31 janvier 2027'), findsOneWidget);

      await app.tap('Suivant');
      expect(find.text('Étape 06 · Récapitulatif'), findsOneWidget);
      var previousRowTop = 0.0;
      for (final label in ['Type', 'Nom', 'Montant', 'Récurrence']) {
        final top = tester.getTopLeft(find.text(label)).dy;
        expect(top, greaterThan(previousRowTop));
        previousRowTop = top;
      }
      expect(find.text('Abonnement'), findsOneWidget);
      expect(find.text('Netflix'), findsWidgets);
      expect(find.text('Mensuelle'), findsOneWidget);
      expect(find.text('31 janvier 2027'), findsOneWidget);
      await app.tap('31 janvier 2027');
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('31 janvier 2027'), findsOneWidget);

      await app.save();
      await app.waitFor(find.text('Netflix'));
      await tester.pumpAndSettle();
      expect(find.text('Février 2027'), findsOneWidget);
      expect(find.textContaining('28 févr'), findsOneWidget);
      expect(find.text('12,50\u00a0€'), findsNWidgets(2));

      await app.tap('Netflix');
      for (final label in [
        'Retour',
        'Abonnement',
        'Netflix',
        '12,50\u00a0€',
        'Récurrence',
        'Mensuelle',
        'Date du premier prélèvement',
        '31 janvier 2027',
        'Échéance ce mois-ci',
        '28 février 2027',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Modifier'), findsNothing);
      expect(find.text(_deleteLabel), findsNothing);
      await app.systemBack();

      await app.relaunch();
      expect(find.text('Février 2027'), findsOneWidget);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('12,50\u00a0€'), findsNWidgets(2));
      await app.tap('Netflix');
      expect(find.text('Abonnement'), findsOneWidget);
      expect(find.text('31 janvier 2027'), findsOneWidget);
      expect(find.text('28 février 2027'), findsOneWidget);
      expect(find.text('Modifier'), findsNothing);
    },
    initialNow: () => DateTime(2027, 2, 12),
  );

  _flowTest('saves a custom yearly subscription that starts next month', (
    app,
  ) async {
    final tester = app.tester;
    await app.tap('Ajouter une dépense');
    await app.tap('Abonnement');
    await app.tap('Autre');
    expect(find.text('Précommande'), findsNothing);
    expect(find.text('Étape 03 · Nom'), findsOneWidget);
    expect(find.text('Nom du service'), findsOneWidget);
    expect(app.input.focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await app.enter('   ');
    await app.submitField();
    expect(find.text('Indiquez un nom.'), findsOneWidget);
    expect(find.text('Étape 03 · Nom'), findsOneWidget);
    await app.enter('Salle de sport');
    await app.tap('Suivant');
    expect(find.text('Étape 04 · Montant'), findsOneWidget);
    await app.enter('1,234');
    await app.submitField();
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    await app.enter('45,00');
    await app.tap('Suivant');
    expect(find.text('Étape 05 · Récurrence'), findsOneWidget);
    expect(find.text('Une seule fois'), findsNothing);
    await app.tap('Tous les ans');
    expect(find.text('Étape 06 · Date'), findsOneWidget);
    await app.tap('Date');
    await app.chooseDate(monthTooltip: 'Mois suivant', day: '1');
    expect(find.text('1 mars 2027'), findsOneWidget);
    await app.tap('Suivant');
    expect(find.text('Étape 07 · Récapitulatif'), findsOneWidget);
    expect(find.text('Annuelle'), findsOneWidget);

    await app.save();
    await tester.pumpAndSettle();
    expect(find.text('Fiche enregistrée.'), findsOneWidget);
    expect(find.text('Février 2027'), findsOneWidget);
    expect(find.text('Salle de sport'), findsNothing);
    expect(find.text('0,00\u00a0€'), findsWidgets);

    final binding = tester.binding;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    app.now = DateTime(2027, 3, 1);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await app.waitFor(find.text('Salle de sport'));
    await tester.pumpAndSettle();
    expect(find.text('Mars 2027'), findsOneWidget);
    expect(find.textContaining('1 mars'), findsOneWidget);
    expect(find.text('45,00\u00a0€'), findsNWidgets(2));

    await app.tap('Salle de sport');
    for (final label in [
      'Abonnement',
      'Salle de sport',
      '45,00\u00a0€',
      'Récurrence',
      'Annuelle',
      'Date du premier prélèvement',
      'Échéance ce mois-ci',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('1 mars 2027'), findsNWidgets(2));
    expect(find.text('Modifier'), findsNothing);
  }, initialNow: () => DateTime(2027, 2, 12));

  _flowTest(
    'saves a yearly payment from the name path and shows its occurrence',
    (app) async {
      final tester = app.tester;
      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      expect(find.text('Étape 02 · Nom'), findsOneWidget);
      await app.enter('Assurance');
      await app.tap('Suivant');
      await app.enter('120,00');
      await app.tap('Suivant');
      expect(find.text('Étape 04 · Récurrence'), findsOneWidget);
      for (final label in ['Une seule fois', 'Tous les mois', 'Tous les ans']) {
        expect(find.text(label), findsOneWidget);
      }
      await app.tap('Une seule fois');
      await app.tap('Date du paiement');
      await app.chooseDate(day: '18');
      await app.tap('Retour');
      await app.tap('Tous les ans');
      expect(find.text('Étape 05 · Date'), findsOneWidget);
      expect(find.text('Date du premier prélèvement'), findsOneWidget);
      expect(find.text('12 février 2027'), findsOneWidget);
      await app.tap('Date');
      await app.chooseDate(day: '20');
      expect(find.text('20 février 2027'), findsOneWidget);
      await app.tap('Retour');
      await app.tap('Une seule fois');
      expect(find.text('18 février 2027'), findsOneWidget);
      expect(find.text('120,00\u00a0€'), findsOneWidget);
      await app.tap('Retour');
      await app.tap('Tous les ans');
      expect(find.text('20 février 2027'), findsOneWidget);
      await app.tap('Suivant');
      expect(find.text('Étape 06 · Récapitulatif'), findsOneWidget);
      expect(find.text('Annuelle'), findsOneWidget);
      expect(find.text('Paiement'), findsOneWidget);

      await app.save();
      await app.waitFor(find.text('Assurance'));
      await tester.pumpAndSettle();
      expect(find.text('Février 2027'), findsOneWidget);
      expect(find.textContaining('20 févr'), findsOneWidget);
      expect(find.text('120,00\u00a0€'), findsNWidgets(2));

      await app.tap('Assurance');
      for (final label in [
        'Paiement',
        'Assurance',
        '120,00\u00a0€',
        'Récurrence',
        'Annuelle',
        'Date du paiement',
        '20 février 2027',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Échéance ce mois-ci'), findsNothing);
      expect(find.text('Modifier'), findsNothing);
      expect(find.text(_deleteLabel), findsNothing);
    },
    initialNow: () => DateTime(2027, 2, 12),
  );

  _flowTest('clears downstream drafts when switching type or service', (
    app,
  ) async {
    await app.tap('Ajouter une dépense');
    await app.press('Abonnement');
    await app.press('Abonnement');
    await app.tester.pumpAndSettle();
    expect(find.text('Étape 02 · Service'), findsOneWidget);
    await app.tap('Autre');
    await app.enter('Brouillon');
    await app.tap('Suivant');
    await app.enter('9,50');
    await app.tap('Suivant');
    await app.tap('Tous les mois');
    await app.tap('Date');
    await app.chooseDate(day: '20');
    for (var step = 0; step < 4; step++) {
      await app.tap('Retour');
    }

    await app.tap('Spotify');
    expect(app.input.controller.text, isEmpty);
    await app.enter('8,00');
    await app.tap('Suivant');
    await app.tap('Tous les ans');
    expect(find.text('12 février 2027'), findsOneWidget);
    for (var step = 0; step < 4; step++) {
      await app.tap('Retour');
    }

    await app.tap('Paiement');
    expect(app.input.controller.text, isEmpty);
    await app.enter('Cotisation');
    await app.tap('Suivant');
    expect(app.input.controller.text, isEmpty);
    await app.tap('Retour');
    await app.tap('Retour');
    await app.tap('Abonnement');
    expect(find.text('Étape 02 · Service'), findsOneWidget);
    await app.tap('Autre');
    expect(app.input.controller.text, isEmpty);
  }, initialNow: () => DateTime(2027, 2, 12));

  _flowTest(
    'keeps a failed subscription draft and commits only once on rapid taps',
    (app) async {
      final tester = app.tester;
      await app.execute('''
        CREATE TRIGGER reject_test_recurring_insert BEFORE INSERT ON recurring_charges
        BEGIN SELECT RAISE(ABORT, 'test rejection'); END
      ''');
      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.tap('Netflix');
      await app.enter('12,50');
      await app.tap('Suivant');
      await app.tap('Tous les mois');
      await app.tap('Suivant');
      expect(find.text('Étape 06 · Récapitulatif'), findsOneWidget);
      const saveError = 'Impossible d’enregistrer l’abonnement.';
      await app.press('Enregistrer');
      await app.waitFor(find.text(saveError));
      expect(find.text('Étape 06 · Récapitulatif'), findsOneWidget);
      expect(find.text('Fiche enregistrée.'), findsNothing);
      expect(
        tester.getSemantics(find.text(saveError)).flagsCollection.isLiveRegion,
        isTrue,
      );
      expect(find.text('12,50\u00a0€'), findsOneWidget);

      await app.execute('DROP TRIGGER reject_test_recurring_insert');
      final save = find.text('Enregistrer');
      await tester.ensureVisible(save);
      final savePosition = tester.getCenter(save);
      final backPosition = tester.getCenter(find.text('Retour'));
      for (final (index, position) in [
        savePosition,
        backPosition,
        savePosition,
      ].indexed) {
        final pointer = index + 42;
        tester.binding.handlePointerEvent(
          PointerDownEvent(pointer: pointer, position: position),
        );
        tester.binding.handlePointerEvent(
          PointerUpEvent(pointer: pointer, position: position),
        );
      }
      await app.waitFor(find.text('Fiche enregistrée.'));
      await tester.pumpAndSettle();
      await app.waitFor(find.text('Netflix'));
      await tester.pumpAndSettle();
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(find.text('12,50\u00a0€'), findsNWidgets(2));
      expect(find.text('25,00\u00a0€'), findsNothing);
      final december = await tester.runAsync(
        () => app.store.readMonth(DateTime(2026, 12)),
      );
      expect(december?.expenses.single.name, 'Netflix');
    },
  );

  for (final (width, height, brightness) in [
    for (final brightness in Brightness.values)
      for (final (width, height) in [(320.0, 640.0), (390.0, 844.0)])
        (width, height, brightness),
  ]) {
    _flowTest(
      'keeps subscription choices reachable at ${width.toInt()}×${height.toInt()} in ${brightness.name}',
      (app) async {
        final tester = app.tester;
        tester.view.physicalSize = Size(width, height);
        await tester.pumpAndSettle();
        await app.tap('Ajouter une dépense');
        for (final label in ['Abonnement', 'Paiement']) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        expect(
          tester
              .getSize(
                find.ancestor(
                  of: find.text('Abonnement'),
                  matching: find.byType(OutlinedButton),
                ),
              )
              .height,
          greaterThanOrEqualTo(44),
        );
        await app.tap('Abonnement');
        for (final label in [
          'Autre',
          'Netflix',
          'Spotify',
          'YouTube Premium',
        ]) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        expect(
          tester
              .getSize(
                find.ancestor(
                  of: find.text('YouTube Premium'),
                  matching: find.byType(OutlinedButton),
                ),
              )
              .height,
          greaterThanOrEqualTo(44),
        );
        await app.tap('Autre');
        await app.enter('Abonnement annuel ' * 8);
        await app.tap('Suivant');
        await app.enter('12,50');
        await app.tap('Suivant');
        await tester.pumpAndSettle();
        for (final label in ['Tous les mois', 'Tous les ans']) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        expect(
          tester
              .getSize(
                find.ancestor(
                  of: find.text('Tous les mois'),
                  matching: find.byType(OutlinedButton),
                ),
              )
              .height,
          greaterThanOrEqualTo(44),
        );
        await app.tap('Tous les mois');
        expect(find.text('Étape 06 · Date'), findsOneWidget);
        final dateAction = find.widgetWithText(TextButton, 'Date');
        await tester.ensureVisible(dateAction);
        await tester.pumpAndSettle();
        expect(dateAction.hitTestable(), findsOneWidget);
        expect(tester.getSize(dateAction).height, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);
      },
      brightness: brightness,
    );
  }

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
      await app.tap('Modifier');
      await tester.tap(app.editAmount);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(app.editAmount).keyboardType,
        const TextInputType.numberWithOptions(decimal: true),
      );
      expect(tester.testTextInput.isVisible, isTrue);
      expect(app.editAmount.hitTestable(), findsOneWidget);
      expect(find.text('Retour').hitTestable(), findsOneWidget);
      await tester.enterText(app.editAmount, '13,25');
      await app.saveEdit();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      app.expectDetail(name, '13,25\u00a0€', '12 décembre 2026');
      await app.expectSafeDeleteConfirmation(name);
      tester.view.padding = const FakeViewPadding(bottom: 24);
      await tester.pumpAndSettle();
      await app.execute('''
        CREATE TRIGGER reject_test_delete BEFORE DELETE ON payments
        BEGIN SELECT RAISE(ABORT, 'test rejection'); END
      ''');
      await app.tap(_deleteLabel);
      await app.confirmDelete();
      final error = find.text('Impossible de supprimer le paiement.');
      await app.waitFor(error);
      await tester.pumpAndSettle();
      expect(error.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(error).bottom,
        lessThanOrEqualTo(
          tester.view.physicalSize.height - tester.view.padding.bottom,
        ),
      );
      expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
      tester.view.resetPadding();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.text(name)).height, greaterThan(62));
      await app.expectSafeDeleteConfirmation(name);
      expect(tester.takeException(), isNull);
    }, brightness: brightness);
  }

  _flowTest('applies, follows, and remembers the Halo theme across routes', (
    app,
  ) async {
    final tester = app.tester;
    void setBrightness(Brightness value) {
      tester.platformDispatcher.platformBrightnessTestValue = value;
    }

    Future<void> expectPaper(Color paper) async {
      await tester.pumpAndSettle();
      expect(_visiblePaper(tester), paper);
    }

    Future<void> openSettings() async {
      await app.tap('Réglages');
      expect(find.bySemanticsLabel(_themeGroupLabel), findsOneWidget);
    }

    Future<void> expectRoutes(Color paper) async {
      await app.tap('Retour');
      expect(find.text('Décembre 2026'), findsOneWidget);
      expect(_visiblePaper(tester), paper);
      expect(
        Focus.of(tester.element(find.text('Réglages'))).hasPrimaryFocus,
        isTrue,
      );

      await app.tap('Ajouter une dépense');
      expect(find.text('Type de dépense'), findsOneWidget);
      expect(_visiblePaper(tester), paper);
      await app.tap('Retour');

      await app.tap('Café');
      expect(find.text('Café'), findsWidgets);
      expect(_visiblePaper(tester), paper);
      await app.tap('Modifier');
      expect(find.text('Modifier la fiche'), findsOneWidget);
      expect(_visiblePaper(tester), paper);
      await app.tap('Retour');
      await app.tap('Retour');
      expect(find.text('Décembre 2026'), findsOneWidget);
    }

    expect(_visiblePaper(tester), HaloColors.light.paper);
    await openSettings();
    expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
    expect(_checkedState(tester, 'Clair'), CheckedState.isFalse);
    expect(_checkedState(tester, 'Sombre'), CheckedState.isFalse);
    expect(find.text(_themeHelp), findsOneWidget);
    expect(_visiblePaper(tester), HaloColors.light.paper);
    expect(
      await tester.runAsync(() => app.store.readThemeMode()),
      ThemeMode.system,
    );

    setBrightness(Brightness.dark);
    await expectPaper(HaloColors.dark.paper);
    expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
    setBrightness(Brightness.light);
    await expectPaper(HaloColors.light.paper);
    expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
    expect(
      await tester.runAsync(() => app.store.readThemeMode()),
      ThemeMode.system,
    );

    await app.tap('Sombre');
    expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
    expect(_visiblePaper(tester), HaloColors.dark.paper);
    await _waitForThemeCommit(app, ThemeMode.dark);

    setBrightness(Brightness.dark);
    await expectPaper(HaloColors.dark.paper);
    setBrightness(Brightness.light);
    await expectPaper(HaloColors.dark.paper);
    expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
    await expectRoutes(HaloColors.dark.paper);

    await app.relaunch();
    expect(_visiblePaper(tester), HaloColors.dark.paper);
    await openSettings();
    expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);

    setBrightness(Brightness.dark);
    await expectPaper(HaloColors.dark.paper);

    await app.tap('Clair');
    expect(_checkedState(tester, 'Clair'), CheckedState.isTrue);
    expect(_visiblePaper(tester), HaloColors.light.paper);
    await _waitForThemeCommit(app, ThemeMode.light);

    setBrightness(Brightness.light);
    await expectPaper(HaloColors.light.paper);
    setBrightness(Brightness.dark);
    await expectPaper(HaloColors.light.paper);
    expect(_checkedState(tester, 'Clair'), CheckedState.isTrue);
    await expectRoutes(HaloColors.light.paper);

    await app.relaunch();
    expect(_visiblePaper(tester), HaloColors.light.paper);
    await openSettings();
    expect(_checkedState(tester, 'Clair'), CheckedState.isTrue);

    setBrightness(Brightness.light);
    await expectPaper(HaloColors.light.paper);

    await app.tap('Système');
    expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
    expect(_visiblePaper(tester), HaloColors.light.paper);
    await _waitForThemeCommit(app, ThemeMode.system);

    await app.tap('Retour');
    await app.tap('Café');
    await app.tap('Modifier');
    expect(find.text('Modifier la fiche'), findsOneWidget);
    final name = app.editName;
    await tester.tap(name);
    await tester.pumpAndSettle();
    await tester.enterText(name, 'Brouillon');
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(name).controller.text, 'Brouillon');
    expect(tester.widget<EditableText>(name).focusNode.hasPrimaryFocus, isTrue);
    expect(_visiblePaper(tester), HaloColors.light.paper);

    setBrightness(Brightness.dark);
    await tester.pumpAndSettle();
    expect(_visiblePaper(tester), HaloColors.dark.paper);
    expect(tester.widget<EditableText>(name).controller.text, 'Brouillon');
    expect(tester.widget<EditableText>(name).focusNode.hasPrimaryFocus, isTrue);

    await app.relaunch();
    expect(_visiblePaper(tester), HaloColors.dark.paper);
    await openSettings();
    expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
    setBrightness(Brightness.light);
    await expectPaper(HaloColors.light.paper);
    expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
  }, seed: _seedDecemberPayments);

  _flowTest('keeps the theme optimistic, then rolls back a failed write', (
    app,
  ) async {
    final tester = app.tester;
    const errorText = 'Impossible d’enregistrer la préférence.';
    final clair = find.text('Clair');
    final sombre = find.text('Sombre');

    await app.tap('Réglages');
    await app.tap('Clair');
    await _waitForThemeCommit(app, ThemeMode.light);
    for (var tab = 0; tab < 8; tab++) {
      if (Focus.of(tester.element(clair)).hasPrimaryFocus) break;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(Focus.of(tester.element(clair)).hasPrimaryFocus, isTrue);

    await app.whileWritesBlocked(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
      expect(_visiblePaper(tester), HaloColors.dark.paper);
      expect(
        Focus.of(tester.element(sombre)).hasPrimaryFocus,
        isTrue,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
      expect(_checkedState(tester, 'Système'), CheckedState.isFalse);
      expect(
        Focus.of(tester.element(sombre)).hasPrimaryFocus,
        isTrue,
      );

      await app.tap('Retour');
      expect(find.text('Préférences'), findsOneWidget);
      expect(find.text('Décembre 2026'), findsNothing);
      expect(_visiblePaper(tester), HaloColors.dark.paper);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Préférences'), findsOneWidget);
      expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
    });

    await _waitForThemeCommit(app, ThemeMode.dark);
    expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
    expect(_visiblePaper(tester), HaloColors.dark.paper);
    expect(
      await tester.runAsync(() => app.store.readThemeMode()),
      ThemeMode.dark,
    );

    await app.execute('''
      CREATE TRIGGER reject_test_theme BEFORE INSERT ON appearance_preferences
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
    for (var tab = 0; tab < 8; tab++) {
      if (Focus.of(tester.element(sombre)).hasPrimaryFocus) break;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(Focus.of(tester.element(sombre)).hasPrimaryFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await app.waitFor(find.text(errorText));
    await tester.pumpAndSettle();
    expect(find.text(errorText).hitTestable(), findsOneWidget);
    expect(
      tester.getSemantics(find.text(errorText)).flagsCollection.isLiveRegion,
      isTrue,
    );
    expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
    expect(_visiblePaper(tester), HaloColors.dark.paper);
    expect(Focus.of(tester.element(sombre)).hasPrimaryFocus, isTrue);
    expect(
      await tester.runAsync(() => app.store.readThemeMode()),
      ThemeMode.dark,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      Focus.of(tester.element(find.text(_includePreordersLabel)))
          .hasPrimaryFocus,
      isTrue,
    );

    await app.execute('DROP TRIGGER reject_test_theme');
    await app.tap('Clair');
    await _waitForThemeCommit(app, ThemeMode.light);
    expect(find.text(errorText), findsNothing);
    expect(_checkedState(tester, 'Clair'), CheckedState.isTrue);
    expect(_visiblePaper(tester), HaloColors.light.paper);
    expect(
      await tester.runAsync(() => app.store.readThemeMode()),
      ThemeMode.light,
    );

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await app.relaunch();
    expect(_visiblePaper(tester), HaloColors.light.paper);
    await app.tap('Réglages');
    expect(_checkedState(tester, 'Clair'), CheckedState.isTrue);
  }, seed: _seedDecemberPayments);
}

const _themeGroupLabel = 'Thème';
const _themeHelp = 'Suivre le système ou forcer un mode.';

Finder _themeChoice(ThemeMode mode) => find.byWidgetPredicate(
  (widget) => widget is RawRadio<ThemeMode> && widget.value == mode,
);

CheckedState _checkedState(WidgetTester tester, String label) =>
    tester.getSemantics(find.bySemanticsLabel(label)).flagsCollection.isChecked;

Color _visiblePaper(WidgetTester tester) {
  final scaffolds = tester.widgetList<Scaffold>(find.byType(Scaffold));
  expect(scaffolds, isNotEmpty);
  return scaffolds.last.backgroundColor!;
}

Future<void> _waitForThemeCommit(_Flow app, ThemeMode mode) async {
  final radio = _themeChoice(mode);
  for (var frame = 0; frame < 180; frame++) {
    if (radio.hitTestable().evaluate().isNotEmpty) return;
    await app.tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await app.tester.pump(const Duration(milliseconds: 16));
  }
  fail('The ${mode.name} theme write did not complete.');
}

Future<void> _seedDecemberPreorders(PaymentStore store) async {
  await store.addPayment(
    name: 'Café',
    amountCents: 1250,
    date: DateTime(2026, 12, 12),
  );
  await store.addRecurringCharge(
    kind: RecurringKind.subscription,
    name: 'Musique',
    amountCents: 750,
    cadence: RecurrenceCadence.monthly,
    firstChargeOn: DateTime(2026, 12, 12),
  );
  for (final (name, cents, date) in [
    ('Figurine', 1700, DateTime(2026, 12, 31)),
    ('Album', 300, DateTime(2026, 12, 1)),
    ('Sac', 3000, DateTime(2027, 1, 1)),
  ]) {
    await store.addPayment(
      name: name,
      amountCents: cents,
      date: date,
      isPreorder: true,
    );
  }
}

Future<void> _seedDecemberPayments(PaymentStore store) async {
  await store.addPayment(
    name: 'Café',
    amountCents: 1250,
    date: DateTime(2026, 12, 12),
  );
  await store.addPayment(
    name: 'Train',
    amountCents: 800,
    date: DateTime(2026, 12, 13),
  );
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
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final app = (await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp(
        'tana_flow_test_',
      );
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
      await app.launch();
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
  PaymentStore store;
  DateTime now;

  Finder get _entry => find.byType(EditableText);
  EditableText get input => tester.widget<EditableText>(_entry);

  Finder get editName => _editField('Nom');
  Finder get editAmount => _editField('Montant (€)');

  Finder _editField(String label) => find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is HaloTextField && widget.label == label,
    ),
    matching: _entry,
  );

  Future<void> launch() async {
    await tester.pumpWidget(
      MainApp(openStore: () async => store, now: () => now),
    );
    await waitFor(find.text('Dépenses'));
    await tester.pumpAndSettle();
  }

  Future<void> relaunch() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    store = (await tester.runAsync(
      () => PaymentStore.open(factory: databaseFactoryFfiNoIsolate, path: path),
    ))!;
    await launch();
  }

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

  Future<void> addPreorder(
    String name,
    String amount, {
    required String day,
    String? monthTooltip,
  }) async {
    await tap('Ajouter une dépense');
    await tap('Paiement');
    await enter(name);
    await tap('Précommande');
    await tap('Suivant');
    await enter(amount);
    await tap('Suivant');
    await tap('Une seule fois');
    await tap('Choisir une date');
    await chooseDate(day: day, monthTooltip: monthTooltip);
    await tap('Suivant');
    await save();
  }

  Future<void> chooseDate({String? monthTooltip, required String day}) async {
    final dialog = find.byType(DatePickerDialog);
    if (monthTooltip != null) {
      await tester.tap(find.byTooltip(monthTooltip));
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(of: dialog, matching: find.text(day)).hitTestable(),
    );
    await tester.pumpAndSettle();
    await tap('OK');
  }

  Future<void> save() async {
    await press('Enregistrer');
    await waitFor(find.text('Fiche enregistrée.'));
    await tester.pumpAndSettle();
  }

  Future<void> saveEdit() async {
    await press('Enregistrer les modifications');
    await waitFor(find.text('Fiche enregistrée.'));
    await tester.pumpAndSettle();
  }

  Future<void> confirmDelete() => tester.tap(_deleteDialogAction(_deleteLabel));

  Future<void> expectSafeDeleteConfirmation(String name) async {
    final safeBottom = tester.view.physicalSize.height - 24;
    tester.view.padding = const FakeViewPadding(bottom: 24);
    await tester.pumpAndSettle();
    final delete = find.widgetWithText(TextButton, _deleteLabel);
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    expect(tester.getSize(delete).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(delete).height, greaterThanOrEqualTo(44));
    expect(tester.getRect(delete).bottom, lessThanOrEqualTo(safeBottom));
    await tap(_deleteLabel);
    expect(find.text(_deleteTitle), findsOneWidget);
    for (final label in ['Annuler', _deleteLabel]) {
      final action = _deleteDialogAction(label);
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getSize(action).width, greaterThanOrEqualTo(44));
      expect(tester.getSize(action).height, greaterThanOrEqualTo(44));
      expect(tester.getRect(action).bottom, lessThanOrEqualTo(safeBottom));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(_deleteTitle), findsNothing);
    expect(Focus.of(tester.element(find.text(name))).hasPrimaryFocus, isTrue);
    tester.view.resetPadding();
    await tester.pumpAndSettle();
  }

  void expectFold(String amount) {
    expect(find.text('Décembre 2026').hitTestable(), findsOneWidget);
    expect(find.text('Total du mois').hitTestable(), findsOneWidget);
    expect(find.text(amount).hitTestable(), findsWidgets);
    expect(find.text('Ajouter une dépense').hitTestable(), findsOneWidget);
  }

  void expectDetail(
    String name,
    String amount,
    String date, {
    bool preorder = false,
  }) {
    for (final label in [
      'Retour',
      preorder ? 'Précommande' : 'Paiement',
      name,
      amount,
      'Récurrence',
      'Ponctuelle',
      preorder ? 'Date de sortie' : 'Date du paiement',
      date,
      'Modifier',
      _deleteLabel,
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  }

  Future<void> whileWritesBlocked(Future<void> Function() body) async {
    late final Completer<void> release;
    late final Future<void> transaction;
    await tester.runAsync(() async {
      release = Completer<void>();
      final acquired = Completer<void>();
      final database = await databaseFactoryFfiNoIsolate.openDatabase(path);
      transaction = database.transaction((_) async {
        acquired.complete();
        await release.future;
      });
      await acquired.future;
    });
    try {
      await body();
    } finally {
      await tester.runAsync(() {
        release.complete();
        return transaction;
      });
    }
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
