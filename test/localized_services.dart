part of 'payment_flow_test.dart';

void _localizedServicesTests() {
  const english = [Locale('en', 'US')];

  _flowTest(
    'English subscription keeps a past correction separate from the new price and stop date',
    (app) async {
      final tester = app.tester;
      await tester.tap(find.bySemanticsLabel('Add an expense'));
      await tester.pumpAndSettle();
      await app.tap('Subscription');
      await app.waitFor(find.text('Netflix'));
      await app.tap('Netflix');
      await app.enter('10.25');
      await app.tap('Next');
      await app.tap('Every month');
      expect(find.text('First charge date'), findsOneWidget);
      await app.tap('Next');
      expect(find.text('Step 06 · Summary'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('12 December 2026'), findsOneWidget);
      await app.press('Save');
      await app.waitFor(find.text('Entry saved.'));
      await tester.pumpAndSettle();
      expect(find.text('€10.25'), findsNWidgets(2));

      await app.tap('Netflix');
      expect(find.text('Correct this amount'), findsNothing);
      await app.tap('Change amount');
      expect(find.text('Effective date'), findsOneWidget);
      expect(find.text('12 December 2026'), findsOneWidget);
      expect(app.input.controller.text, isEmpty);
      await app.enter('12,50');
      await app.press('Save amount');
      await app.waitFor(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(find.text('€12.50'), findsNWidgets(2));

      app.now = DateTime(2026, 12, 13);
      await app.relaunch(expectedSection: 'Expenses');
      await app.tap('Netflix');
      await app.tap('Correct this amount');
      expect(find.text('Due date'), findsOneWidget);
      expect(find.text('12 December 2026'), findsOneWidget);
      expect(app.input.controller.text, '12.50');
      await app.enter('9.75');
      await app.press('Save correction');
      await app.waitFor(find.text('Amount corrected.'));
      await tester.pumpAndSettle();
      expect(find.text('€9.75'), findsOneWidget);

      app.now = DateTime(2027, 1, 12);
      await app.relaunch(expectedSection: 'Expenses');
      expect(find.text('€12.50'), findsNWidgets(2));
      await app.tap('Netflix');
      await app.tap('Stop recurrence');
      expect(find.text('Effective date'), findsOneWidget);
      expect(find.text('12 January 2027'), findsOneWidget);
      await app.press('Confirm stop');
      await app.waitFor(find.text('None this month.'));
      await tester.pumpAndSettle();
      expect(find.text('Netflix'), findsNothing);
      await app.stepMonth('Previous month');
      await app.waitFor(find.text('Netflix'));
      expect(find.text('€9.75'), findsNWidgets(2));
    },
    locales: english,
    expectedSection: 'Expenses',
  );

  _flowTest(
    'English source creation and favourite toggle announce the action and saved state',
    (app) async {
      final tester = app.tester;
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await app.tap('Sources');
      await app.waitFor(find.text('No custom sources.'));
      await app.tap('Create a source');
      await app.enter('Cinéma');
      await app.press('Create');
      await app.waitFor(find.text('Source created.'));
      await app.waitFor(find.text('Cinéma'));
      await tester.pumpAndSettle();

      final add = find.bySemanticsLabel('Add Cinéma to favourites');
      expect(
        tester.getSemantics(add).flagsCollection.isToggled,
        Tristate.isFalse,
      );
      await tester.tap(add);
      await app.waitFor(find.text('Source added to favourites.'));
      await app.waitFor(find.text('Favourites'));
      await tester.pumpAndSettle();
      final remove = find.bySemanticsLabel('Remove Cinéma from favourites');
      expect(
        tester.getSemantics(remove).flagsCollection.isToggled,
        Tristate.isTrue,
      );
      expect((await _sourceNamed(app, 'Cinéma')).isFavorite, isTrue);
      await app.systemBack();
      await app.systemBack();
      await tester.tap(find.bySemanticsLabel('Add an expense'));
      await tester.pumpAndSettle();
      await app.tap('Subscription');
      await app.waitFor(find.bySemanticsLabel('Cinéma, favourite source'));
    },
    locales: english,
    expectedSection: 'Expenses',
  );

  final transport = _FakeDashboardIcons.many(2);
  _flowTest(
    'system language changes preserve logo results, previews and offline credits',
    (app) async {
      final tester = app.tester;
      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await app.tap('Créer une source');
      await app.enter('Mon serveur');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('serveur');
      await app.waitFor(find.text('2 logos trouvés.'));
      await _pumpOnlineLogo(tester);
      await _expectRowMemoryLogo(tester, 'Serveur 01', transport.imageBytes);
      await _expectRowMemoryLogo(tester, 'Serveur 02', transport.imageBytes);
      final requests = List<Uri>.of(transport.requests);
      tester.platformDispatcher.localesTestValue = english;
      await _pumpOnlineLogo(tester);
      expect(app.input.controller.text, 'serveur');
      expect(find.text('2 logos found.'), findsOneWidget);
      expect(transport.requests, requests);

      await app.enter('serveur 01');
      await app.waitFor(find.text('1 logo found.'));
      final status = tester.getSemantics(find.text('1 logo found.'));
      expect(status.label, '1 logo found. Serveur 01.');
      expect(status.flagsCollection.isLiveRegion, isTrue);
      await app.enter('introuvable');
      await app.waitFor(find.text('No logos found.'));
      await app.tap('Logo credits');
      await app.waitFor(find.byType(SelectableText));
      final credits = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(credits, contains('Your search text stays on this device.'));
      expect(credits, contains('Debian Open Use Logo'));
      expect(credits, contains('Apache License'));
      await app.systemBack();
      expect(app.input.controller.text, 'introuvable');
      expect(transport.requests, requests);
    },
    wrap: (child) => _withLogoAssets(child),
    dashboardIconsClient: transport.client,
  );
}
