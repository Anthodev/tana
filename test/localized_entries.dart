part of 'payment_flow_test.dart';

void _localizedEntriesTests() {
  const english = [Locale('en', 'US')];
  const french = [Locale('fr', 'FR')];

  Future<void> startPayment(_Flow app) async {
    await app.tester.tap(find.bySemanticsLabel('Add an expense'));
    await app.tester.pumpAndSettle();
    await app.tap('Payment');
  }

  Future<void> save(_Flow app, {bool editing = false}) async {
    await app.press(editing ? 'Save changes' : 'Save');
    await app.waitFor(find.text('Entry saved.'));
    await app.tester.pumpAndSettle();
  }

  _flowTest(
    'language changes the shelf, detail and day without translating stored entries',
    (app) async {
      final tester = app.tester;
      const title = 'Café – Dépenses';
      const source = 'Français';
      const amount = '€1,234.56';
      const row = '12 December 2026, $title, Payment, $amount';

      expect(find.text('Aucune précommande ce mois-ci.'), findsOneWidget);
      expect(find.text('Aucune ce mois-ci.'), findsOneWidget);
      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      await app.tap('Choisir une source');
      await app.waitFor(find.text(source));
      await app.tap(source);
      await app.enter(title);
      await app.tap('Suivant');
      await app.enter('1 234,56');
      await app.tap('Suivant');
      await app.tap('Une seule fois');
      expect(find.text(source), findsOneWidget);
      expect(find.text('12 décembre 2026'), findsOneWidget);
      await app.save();
      await app.waitFor(find.text(title));
      app.expectFold('1\u202f234,56\u00a0€');
      await app.tap('Réglages');
      final choice = _languageChoice(AppLanguage.en);
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await app.waitFor(find.text('Language'));
      await app.systemBack();

      Future<void> expectEnglishShelf() async {
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('12 Dec'), findsOneWidget);
        expect(find.bySemanticsLabel(row), findsOneWidget);
        expect(find.text(amount), findsNWidgets(2));
        expect(
          find.bySemanticsLabel(
            RegExp(RegExp.escape('Monthly total · Current month')),
          ),
          findsOneWidget,
        );
        expect(
          tester
              .getSemantics(
                find.bySemanticsLabel(
                  RegExp(
                    'Monthly total · Current month ${RegExp.escape(amount)}',
                  ),
                ),
              )
              .label,
          contains(amount),
        );
        // Separators and currency are painted alongside the drawn digits.
        expect(
          tester.getCenter(find.text('€')).dx,
          lessThan(tester.getCenter(find.text(',')).dx),
        );
        expect(
          tester.getCenter(find.text(',')).dx,
          lessThan(tester.getCenter(find.text('.')).dx),
        );
        await app.waitFor(find.byType(SourceLogoImage));
        await _expectRenderedLogo(tester, _debianAsset);
      }

      await expectEnglishShelf();
      await app.relaunch(expectedSection: 'Expenses');
      await expectEnglishShelf();
      await app.tap(title);
      for (final text in [
        title,
        'Payment',
        'Payment date',
        '12 December 2026',
        'One-off',
        source,
        amount,
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await app.waitFor(find.byType(SourceLogoImage));
      await _expectRenderedLogo(tester, _debianAsset);
      await app.tap('Back');
      final month = (await tester.runAsync(
        () => app.store.readMonth(DateTime(2026, 12)),
      ))!;
      final entry = month.expenses.single;
      expect(entry.name, title);
      expect(entry.date, DateTime.utc(2026, 12, 12));
      expect(entry.amountCents, 123456);
      expect(month.totalCents(includePreorders: true), BigInt.from(123456));

      await startPayment(app);
      await app.enter('Livre');
      await app.tap('Preorder');
      await app.tap('Next');
      await app.enter('5.44');
      await app.tap('Next');
      await app.tap('Once');
      expect(find.text('Release date'), findsOneWidget);
      await app.tap('Choose a date');
      expect(find.byTooltip('Next month'), findsOneWidget);
      await app.chooseDate(day: '12');
      await app.tap('Next');
      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('12 December 2026'), findsOneWidget);
      expect(find.text('€5.44'), findsOneWidget);
      await save(app);
      await app.waitFor(find.text('Saturday 12 December'));
      final day = find.bySemanticsLabel(
        '12 December 2026 · Payment · $title, Preorder · Livre · €1,240.00',
      );
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(find.text('12 December 2026'), findsOneWidget);
      expect(find.bySemanticsLabel(row), findsOneWidget);
      expect(
        find.bySemanticsLabel('Release date 12 December 2026, Livre, €5.44'),
        findsOneWidget,
      );
      await app.tap('Back');
      expect(
        tester.getSemantics(day).flagsCollection.isFocused,
        Tristate.isTrue,
      );
    },
    seed: (store) async {
      await store.createSource('Français', logoId: 'debian-open-logo');
    },
    wrap: (child) => _withLogoAssets(child),
  );

  _flowTest(
    'system changes retranslate validation, edit fields and an open delete dialog',
    (app) async {
      final tester = app.tester;
      Future<void> changeLanguage(List<Locale> locales) async {
        tester.platformDispatcher.localesTestValue = locales;
        await tester.pumpAndSettle();
      }

      expect(find.text('No preorders this month.'), findsOneWidget);
      expect(find.text('None this month.'), findsOneWidget);
      await startPayment(app);
      await app.enter('   ');
      await app.submitField();
      expect(find.text('Enter a name.'), findsOneWidget);
      await changeLanguage(french);
      expect(find.text('Indiquez un nom.'), findsOneWidget);
      expect(find.text('Étape 02 · Nom'), findsOneWidget);
      expect(app.input.controller.text, '   ');
      await app.enter('Thé');
      await app.tap('Suivant');
      await app.enter('1,234');
      await app.submitField();
      expect(
        find.text('Indiquez un montant supérieur à zéro.'),
        findsOneWidget,
      );
      expect(
        tester.widget<HaloTextField>(find.byType(HaloTextField)).hintText,
        '0,00',
      );
      await changeLanguage(english);
      expect(find.text('Step 03 · Amount'), findsOneWidget);
      expect(find.text('Thé'), findsOneWidget);
      expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
      expect(
        tester.widget<HaloTextField>(find.byType(HaloTextField)).hintText,
        '0.00',
      );
      expect(app.input.controller.text, '1,234');
      await app.enter('12,50');
      await app.tap('Next');
      await app.tap('Once');
      expect(find.text('Step 05 · Summary'), findsOneWidget);
      expect(find.text('€12.50'), findsOneWidget);
      await save(app);
      await app.waitFor(find.text('Thé'));
      await app.tap('Thé');
      await app.tap('Edit');
      final amount = app._editField('Amount (€)');
      expect(tester.widget<EditableText>(amount).controller.text, '12.50');
      await changeLanguage(french);
      expect(
        tester.widget<EditableText>(app.editAmount).controller.text,
        '12,50',
      );
      await tester.enterText(app.editAmount, '13,40');
      await changeLanguage(english);
      expect(tester.widget<EditableText>(amount).controller.text, '13,40');
      await app.tap('Payment date');
      final picker = find.byType(DatePickerDialog);
      final pickerContext = tester.element(picker);
      expect(
        ModalRoute.of(pickerContext)!.barrierLabel,
        MaterialLocalizations.of(pickerContext).modalBarrierDismissLabel,
      );
      await tester.tap(
        find.descendant(of: picker, matching: find.text('15')).hitTestable(),
      );
      await tester.pumpAndSettle();
      await changeLanguage(french);
      expect(find.byTooltip('Mois suivant'), findsOneWidget);
      await app.tap('OK');
      expect(find.text('15 décembre 2026'), findsOneWidget);
      await changeLanguage(english);
      await save(app, editing: true);
      expect(find.text('€13.40'), findsOneWidget);
      await app.tap('Delete');
      expect(_dialogText('Delete this payment?'), findsOneWidget);
      expect(_dialogAction('Cancel'), findsOneWidget);
      await changeLanguage(french);
      expect(_dialogText(_deleteTitle), findsOneWidget);
      expect(_dialogAction('Supprimer'), findsOneWidget);
      await tester.tap(_dialogAction('Annuler'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      app.expectDetail('Thé', '13,40\u00a0€', '15 décembre 2026');
      await app.relaunch();
      expect(find.text('Thé'), findsOneWidget);
      app.expectFold('13,40\u00a0€');
    },
    locales: english,
    expectedSection: 'Expenses',
  );
}
