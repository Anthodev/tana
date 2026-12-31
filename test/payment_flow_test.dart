import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/services.dart'
    show AssetBundle, ByteData, LogicalKeyboardKey, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tana/main.dart';
import 'package:tana/halo/halo.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/payments/dashboard_icons.dart';
import 'package:tana/payments/expense_icon.dart';
import 'package:tana/payments/expense_source.dart';
import 'package:tana/payments/installment.dart';
import 'package:tana/payments/payment_format.dart';
import 'package:tana/payments/payment_page_parts.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/recurrence.dart';
import 'package:tana/payments/source_logo_catalog.dart';

part 'localized_entries.dart';
part 'localized_services.dart';
part 'localized_layout.dart';

const _deleteLabel = 'Supprimer';
const _deleteTitle = 'Supprimer ce paiement ?';
const _releaseDateLabel = 'Date de sortie';
const _withPreordersLabel = 'Avec précommandes';
const _withoutPreordersLabel = 'Sans précommandes';
const _splitByDateLabel = 'À ce jour et à venir';

Finder get _addButton => find.bySemanticsLabel('Ajouter une dépense');

Finder get _settingsButton => find.bySemanticsLabel('Réglages');

bool _settingsFocused(WidgetTester tester, [String label = 'Réglages']) =>
    tester
        .widget<TextButton>(
          find.descendant(
            of: find.bySemanticsLabel(label),
            matching: find.byType(TextButton),
          ),
        )
        .focusNode!
        .hasPrimaryFocus;

Finder get _netflixIcon => find.descendant(
  of: find.widgetWithText(PaymentChoice, 'Netflix'),
  matching: find.byWidgetPredicate(
    (widget) => widget is ExpenseGlyph && widget.kind == ExpenseGlyphKind.video,
  ),
);

Finder _deleteDialogAction(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(TextButton, label),
);

Finder _dialogText(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

Finder _dialogAction(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(TextButton, label),
);

/// The Home month arrows are material_ui [Tooltip]s with their semantics
/// excluded, so `find.byTooltip` (which reads the framework tooltip) misses
/// them.
Finder _monthStepButton(String label) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == label,
);

const _debianAsset = 'assets/source_logos/debian-open-logo.png';
const _jellyfinAsset = 'assets/source_logos/jellyfin-mark.png';

Finder _logoPreview(String asset) => find.byWidgetPredicate((widget) {
  if (widget is! Image) return false;
  final image = widget.image;
  return image is AssetImage && image.assetName == asset;
});

Future<void> _expectRenderedLogo(
  WidgetTester tester,
  String asset, {
  int count = 1,
}) async {
  final previews = _logoPreview(asset);
  expect(previews, findsNWidgets(count));
  if (count == 0) return;
  for (var attempt = 0; attempt < 100; attempt++) {
    final rawImages = tester
        .widgetList<RawImage>(
          find.descendant(of: previews, matching: find.byType(RawImage)),
        )
        .toList();
    if (rawImages.length == count &&
        rawImages.every((image) => image.image != null)) {
      for (final image in rawImages) {
        expect(image.width, 30);
        expect(image.height, 30);
        expect(image.fit, BoxFit.contain);
        final tile = find.ancestor(
          of: find.byWidget(image),
          matching: find.byType(SourceLogoImage),
        );
        expect(tester.getSize(tile), const Size.square(40));
        final decoration =
            tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: tile,
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .decoration
                as BoxDecoration;
        final dark =
            Theme.of(tester.element(tile)).brightness == Brightness.dark;
        expect(
          decoration.color,
          dark || asset == _debianAsset ? Colors.white : null,
        );
      }
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  fail('Logo preview $asset never decoded.');
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await initializePaymentDateFormatting();
  });

  _localizedEntriesTests();
  _localizedServicesTests();
  _localizedLayoutTests();

  _flowTest('spending limit settings, override and removal across launches', (
    app,
  ) async {
    const defaultLimit = 'Plafond mensuel par défaut';
    const monthLimit = 'Plafond du mois';
    await app.tap(monthLimit);
    await app.enter('0');
    await app.tap('Enregistrer');
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    await app.systemBack();
    await app.tap('Réglages');
    await app.tap(defaultLimit);
    expect(app.input.focusNode.hasPrimaryFocus, isTrue);
    await app.enter('10,50');
    await app.tap('Enregistrer');
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'settings-limit');
    await app.tap('Retour');
    await app.waitFor(find.text('/ 10,50\u00a0€'));

    await app.stepMonth('Mois suivant');
    await app.tap(monthLimit);
    expect(find.text('Janvier 2027'), findsOneWidget);
    await app.enter('20');
    await app.tap('Enregistrer');
    await app.waitFor(find.text('/ 20\u00a0€'));
    await app.tap('Réglages');
    await app.tap(defaultLimit);
    expect(app.input.controller.text, '10,50');
    await app.enter('15');
    await app.tap('Enregistrer');
    await app.tap('Retour');
    expect(find.text('/ 20\u00a0€'), findsOneWidget);
    await app.relaunch();
    expect(find.text('/ 15\u00a0€'), findsOneWidget);
    await app.stepMonth('Mois suivant');
    await app.waitFor(find.text('/ 20\u00a0€'));
    await app.tap(monthLimit);
    expect(app.input.controller.text, '20,00');
    await app.tap('Rétablir le plafond par défaut');
    await app.waitFor(find.text('/ 15\u00a0€'));
    await app.tap('Réglages');
    await app.tap(defaultLimit);
    await app.tap('Retirer le plafond');
    await app.tap('Retour');
    await app.relaunch();
    expect(find.text(monthLimit), findsOneWidget);
    expect(find.textContaining('€ / '), findsNothing);
  });

  _flowTest(
    'spending limit never blocks adding or editing at or over the limit',
    (app) async {
      await app.tap('Plafond du mois');
      await app.enter('2');
      await app.tap('Enregistrer');
      await app.recap('Café', '2');
      await app.save();
      await app.waitFor(find.text('Plafond atteint'));
      await app.recap('Thé', '1');
      await app.save();
      await app.waitFor(find.text('Plafond dépassé'));
      expect(find.text('/ 2\u00a0€'), findsOneWidget);
      await app.tap('Café');
      await app.tap('Modifier');
      await app.tester.enterText(app.editAmount, '4,01');
      await app.saveEdit();
      await app.tap('Retour');
      await app.waitFor(find.text('5,01\u00a0€'));
      expect(find.text('/ 2\u00a0€'), findsOneWidget);
      await app.tap('Plafond du mois');
      await app.tap('Retirer le plafond');
      await app.waitForGone(find.text('Plafond dépassé'));
    },
  );

  _flowTest(
    'spending limit counts dated dues once, not preorders or future entries',
    (app) async {
      app.tester.view.physicalSize = const Size(320, 640);
      await app.tester.pumpAndSettle();
      // Displayed to-date includes the preorder, so the trailing names the
      // eligible spend explicitly instead of the bare '/ limit'.
      expect(find.text('To date · €6 / €6'), findsOneWidget);
      expect(find.text('Limit reached'), findsOneWidget);
      // In split mode the trailing sits immediately beneath the to-date
      // amount, right-aligned with it, and above the upcoming row.
      final toDateRect = app.tester.getRect(find.text('€10.00'));
      final trailingRect = app.tester.getRect(find.text('To date · €6 / €6'));
      final statusRect = app.tester.getRect(find.text('Limit reached'));
      final upcomingRect = app.tester.getRect(find.text('Upcoming'));
      expect(trailingRect.top, greaterThanOrEqualTo(toDateRect.bottom - 1));
      expect(statusRect.bottom, lessThanOrEqualTo(upcomingRect.top + 1));
      expect(statusRect.right, closeTo(toDateRect.right, 2));
      final limitButton = find.bySemanticsLabel(RegExp('Limit for this month'));
      expect(app.tester.getSize(limitButton).height, greaterThanOrEqualTo(44));
      final label = app.tester
          .getSemantics(limitButton)
          .getSemanticsData()
          .label;
      expect(label, contains('€6.00 / €6.00'));
      expect(label, contains('To date, excluding preorders'));
      expect(label, contains('Limit reached'));
      expect(label, contains('€10.00')); // displayed split to-date
      expect(find.text('€10.00'), findsOneWidget); // split includes preorder
      await app.stepMonth('Next month');
      await app.waitFor(find.text('/ €6'));
      // The bare trailing keeps the same place under the to-date amount.
      final bareRect = app.tester.getRect(find.text('/ €6'));
      final januaryToDateRect = app.tester.getRect(find.text('€0.00'));
      expect(bareRect.top, greaterThanOrEqualTo(januaryToDateRect.bottom - 1));
      expect(
        bareRect.bottom,
        lessThanOrEqualTo(app.tester.getRect(find.text('Upcoming')).top + 1),
      );
      expect(bareRect.right, closeTo(januaryToDateRect.right, 2));
      expect(find.text('Limit reached'), findsNothing);
      expect(find.text('To date · €6 / €6'), findsNothing);
      await app.stepMonth('Previous month');
      await app.waitFor(find.text('To date · €6 / €6'));
      app.now = DateTime(2026, 12, 13);
      app.tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      app.tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await app.waitFor(find.text('To date · €11 / €6'));
      expect(find.text('Limit exceeded'), findsOneWidget);
    },
    locales: const [Locale('en')],
    expectedSection: 'Expenses',
    seed: (store) async {
      await store.setSpendingLimit(600);
      await store.setLedgerPreferences((
        includePreorders: true,
        splitTotal: true,
      ));
      await store.addRecurringCharge(
        kind: RecurringKind.subscription,
        name: 'Monthly',
        amountCents: 100,
        cadence: RecurrenceCadence.monthly,
        firstChargeOn: DateTime.utc(2026, 11, 11),
      );
      await store.addInstallmentPurchase(
        name: 'Purchase',
        schedule: InstallmentSchedule(
          totalCents: 600,
          count: 3,
          firstPaymentOn: DateTime.utc(2026, 12, 12),
        ),
      );
      await store.addPayment(
        name: 'Today',
        amountCents: 300,
        date: DateTime.utc(2026, 12, 12),
      );
      await store.addPayment(
        name: 'Preorder',
        amountCents: 400,
        date: DateTime.utc(2026, 12, 10),
        isPreorder: true,
      );
      await store.addPayment(
        name: 'Later',
        amountCents: 500,
        date: DateTime.utc(2026, 12, 13),
      );
    },
  );

  _flowTest('spending limit editor keeps its original month across midnight', (
    app,
  ) async {
    app.now = DateTime(2026, 12, 31, 23, 59);
    app.tester.binding.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    await app.tap('Plafond du mois');
    await app.enter('12.34');
    app.now = DateTime(2027, 1, 1);
    await app.tester.pump(const Duration(minutes: 1));
    expect(find.text('Décembre 2026'), findsOneWidget);
    expect(app.input.controller.text, '12.34');
    await app.tap('Enregistrer');
    await app.waitFor(find.text('Janvier 2027'));
    expect(find.textContaining('€ / '), findsNothing);
    await app.stepMonth('Mois précédent');
    await app.waitFor(find.text('/ 12,34\u00a0€'));
  });

  _flowTest('spending limit write failure keeps draft for retry', (app) async {
    await app.execute('''
      CREATE TRIGGER reject_limit BEFORE INSERT ON spending_limits
      BEGIN SELECT RAISE(ABORT, 'blocked'); END
    ''');
    await app.tap('Plafond du mois');
    await app.enter('123,45');
    await app.tap('Enregistrer');
    await app.waitFor(find.text('Impossible d’enregistrer la préférence.'));
    expect(app.input.controller.text, '123,45');
    await app.execute('DROP TRIGGER reject_limit');
    await app.tap('Enregistrer');
    await app.waitFor(find.text('/ 123,45\u00a0€'));
  });

  _flowTest(
    'spending limit trailing names eligible spend when the total differs',
    (app) async {
      // Non-split total includes a future due the eligible spend excludes.
      expect(find.text('À ce jour · 3\u00a0€ / 10\u00a0€'), findsOneWidget);
      final label = app.tester
          .getSemantics(find.bySemanticsLabel(RegExp('Plafond du mois')))
          .getSemanticsData()
          .label;
      expect(
        label,
        contains('À ce jour, hors précommandes : 3,00\u00a0€ / 10,00\u00a0€'),
      );
      expect(label, contains('Total du mois en cours 7,00\u00a0€'));
      expect(
        app.tester
            .getSize(find.bySemanticsLabel(RegExp('Plafond du mois')))
            .height,
        greaterThanOrEqualTo(44),
      );
      await app.tap('Plafond du mois');
      expect(app.input.controller.text, '10,00');
    },
    seed: (store) async {
      await store.setSpendingLimit(1000);
      await store.addPayment(
        name: 'Today',
        amountCents: 300,
        date: DateTime.utc(2026, 12, 12),
      );
      await store.addPayment(
        name: 'Later',
        amountCents: 400,
        date: DateTime.utc(2026, 12, 20),
      );
    },
  );

  for (final (locales, expected, section) in const [
    (
      [Locale('de', 'DE'), Locale('en', 'US'), Locale('fr', 'FR')],
      Locale('en', 'GB'),
      'Expenses',
    ),
    ([Locale('fr', 'CA'), Locale('en', 'GB')], Locale('fr', 'FR'), 'Dépenses'),
    ([Locale('de', 'DE')], Locale('fr', 'FR'), 'Dépenses'),
  ]) {
    _flowTest(
      'resolves Android preferences $locales to $expected',
      (app) async {
        expect(
          Localizations.localeOf(app.tester.element(find.text(section))),
          expected,
        );
        expect(
          await app.tester.runAsync(app.store.readLanguage),
          AppLanguage.system,
        );
      },
      locales: locales,
      expectedSection: section,
    );
  }

  _flowTest(
    'keeps forced languages across launches and resumes live system changes',
    (app) async {
      final tester = app.tester;
      await app.tap('Réglages');
      expect(find.bySemanticsLabel('Thème'), findsOneWidget);
      expect(find.bySemanticsLabel('Langue'), findsOneWidget);
      expect(_checkedState(tester, 'Système'), CheckedState.isTrue);
      _expectLanguage(tester, AppLanguage.system);

      await _selectLanguage(app, AppLanguage.en);
      expect(find.text('Preferences'), findsOneWidget);
      expect(find.bySemanticsLabel('Language'), findsOneWidget);
      await app.tap('Back');
      expect(find.text('December 2026'), findsOneWidget);
      expect(_settingsFocused(tester, 'Settings'), isTrue);
      await app.relaunch(expectedSection: 'Expenses');
      await app.tap('Settings');
      _expectLanguage(tester, AppLanguage.en);

      await _selectLanguage(app, AppLanguage.fr);
      expect(find.text('Préférences'), findsOneWidget);
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
      await tester.pumpAndSettle();
      expect(find.text('Préférences'), findsOneWidget);
      await app.relaunch();
      await app.tap('Réglages');
      _expectLanguage(tester, AppLanguage.fr);

      await _selectLanguage(app, AppLanguage.system);
      expect(find.text('Preferences'), findsOneWidget);
      tester.platformDispatcher.localesTestValue = const [Locale('fr', 'CA')];
      await tester.pumpAndSettle();
      expect(find.text('Préférences'), findsOneWidget);
      _expectLanguage(tester, AppLanguage.system);
      await app.tap('Retour');
      expect(_settingsFocused(tester), isTrue);
      expect(find.text('Décembre 2026'), findsOneWidget);
    },
  );

  _flowTest(
    'persists an explicit choice matching the current device language',
    (app) async {
      await app.tap('Réglages');
      await _selectLanguage(app, AppLanguage.fr);
      app.tester.platformDispatcher.localesTestValue = const [Locale('en')];
      await app.relaunch();
      await app.tap('Réglages');
      _expectLanguage(app.tester, AppLanguage.fr);
    },
  );

  _flowTest(
    'language stays committed during a blocked write, failure and retry',
    (app) async {
      final tester = app.tester;
      const message = 'Could not save this preference.';
      await app.tap('Réglages');
      await _selectLanguage(app, AppLanguage.en);
      final english = find.text('English');
      bool focused() => Focus.of(tester.element(english)).hasPrimaryFocus;
      for (var tab = 0; tab < 10 && !focused(); tab++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(focused(), isTrue);
      await app.execute('''
      CREATE TRIGGER reject_test_language BEFORE INSERT ON language_preferences
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
      await app.whileWritesBlocked(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(_languageChoice(AppLanguage.system).hitTestable(), findsNothing);
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        expect(find.text('Preferences'), findsOneWidget);
        _expectLanguage(tester, AppLanguage.en);
        expect(find.text(message), findsNothing);
      });
      final error = find.text(message);
      await app.waitFor(error);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
      expect(
        tester.getTopLeft(error).dy,
        greaterThan(tester.getBottomLeft(english).dy),
      );
      expect(focused(), isTrue);
      _expectLanguage(tester, AppLanguage.en);
      expect(await tester.runAsync(app.store.readLanguage), AppLanguage.en);

      await app.whileWritesBlocked(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(error, findsNothing);
        expect(focused(), isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(_languageGroupFocused(tester), isFalse);
      });
      await app.waitFor(error);
      await tester.pumpAndSettle();
      expect(_languageGroupFocused(tester), isFalse);
      await app.execute('DROP TRIGGER reject_test_language');
      await _selectLanguage(app, AppLanguage.fr);
      expect(error, findsNothing);
      expect(find.text('Préférences'), findsOneWidget);
      await app.relaunch();
      await app.tap('Réglages');
      _expectLanguage(tester, AppLanguage.fr);
    },
  );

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
    final subscription = find.widgetWithText(PaymentChoice, 'Abonnement');
    final payment = find.widgetWithText(PaymentChoice, 'Paiement');
    expect(tester.getSize(subscription).height, greaterThanOrEqualTo(78));
    expect(
      tester.getRect(subscription).bottom,
      lessThan(tester.getRect(payment).top),
    );
    for (final (row, kind) in [
      (subscription, ExpenseGlyphKind.subscription),
      (payment, ExpenseGlyphKind.payment),
    ]) {
      final glyph = find.descendant(
        of: row,
        matching: find.byType(ExpenseGlyph),
      );
      expect(tester.widget<ExpenseGlyph>(glyph).kind, kind);
      expect(tester.getSize(glyph), const Size.square(24));
    }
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

  _flowTest(
    'the installment preview matches the reopened purchase and monthly dues',
    (app) async {
      final tester = app.tester;
      Future<void> checkSchedule() async {
        expect(find.text('Total de l’achat'), findsOneWidget);
        expect(find.text('100,00\u00a0€'), findsOneWidget);
        expect(find.text('Nombre de mensualités'), findsOneWidget);
        expect(find.text('Date de la première mensualité'), findsOneWidget);
        expect(find.text('Échéancier'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.descendant(
            of: find.byType(SliverList),
            matching: find.text('31 mars 2027'),
          ),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        for (final (label, date, amount) in [
          ('Mensualité 1/3', '31 janvier 2027', '33,33\u00a0€'),
          ('Mensualité 2/3', '28 février 2027', '33,33\u00a0€'),
          ('Mensualité 3/3', '31 mars 2027', '33,34\u00a0€'),
        ]) {
          expect(
            find.bySemanticsLabel('$label, $date, $amount'),
            findsOneWidget,
          );
        }
      }

      await app.startInstallments();
      expect(app.input.controller.text, '3');
      expect(find.text('100,00\u00a0€'), findsOneWidget);
      await app.submitField();
      expect(find.text('31 janvier 2027'), findsOneWidget);
      await app.tap('Suivant');
      await checkSchedule();
      final before = await tester.runAsync(() => app.store.readMonth(app.now));
      expect(before?.expenses, isEmpty);
      await app.save();
      await app.waitFor(find.text('Casque'));
      expect(find.text('33,33\u00a0€'), findsNWidgets(2));
      await app.relaunch();
      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Mensualité 2/3'));
      expect(find.text('33,33\u00a0€'), findsNWidgets(2));
      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Mensualité 3/3'));
      expect(find.text('33,34\u00a0€'), findsNWidgets(2));
      await app.tap('Casque');
      expect(find.text('Modifier'), findsNothing);
      expect(find.text('Corriger ce montant'), findsNothing);
      expect(find.text('Supprimer l’achat'), findsOneWidget);
      await checkSchedule();
      await app.tap('Retour');
      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Avril 2027'));
      expect(find.text('Casque'), findsNothing);
    },
    initialNow: () => DateTime(2027, 1, 31),
  );

  _flowTest(
    'shows the same English schedule in preview and detail before deletion',
    (app) async {
      final tester = app.tester;
      Future<void> checkSchedule() async {
        expect(find.text('Casque'), findsWidgets);
        expect(find.text('Purchase total'), findsOneWidget);
        expect(find.text('€100.00'), findsOneWidget);
        expect(find.text('Number of installments'), findsOneWidget);
        expect(find.text('First installment date'), findsOneWidget);
        expect(find.text('Schedule'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.descendant(
            of: find.byType(SliverList),
            matching: find.text('31 March 2027'),
          ),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('Installment 3/3, 31 March 2027, €33.34'),
          findsOneWidget,
        );
      }

      await app.tap('Add an expense');
      await app.tap('Payment');
      await app.enter('Casque');
      await app.tap('Next');
      await app.enter('100.00');
      await app.tap('Next');
      await app.tap('Installments');
      await app.submitField();
      expect(find.text('31 January 2027'), findsOneWidget);
      await app.tap('Next');
      await checkSchedule();
      await app.press('Save');
      await app.waitFor(find.text('Entry saved.'));
      await tester.pumpAndSettle();
      await app.relaunch(expectedSection: 'Expenses');
      await app.stepMonth('Next month');
      await app.waitFor(find.text('Installment 2/3'));
      await app.stepMonth('Next month');
      await app.waitFor(find.text('Installment 3/3'));
      expect(find.text('€33.34'), findsNWidgets(2));
      await app.tap('Casque');
      await checkSchedule();
      await app.tap('Delete purchase');
      expect(find.text('Delete this purchase?'), findsOneWidget);
      expect(
        find.text(
          'All installments for this purchase will be permanently deleted, '
          'including past installments.',
        ),
        findsOneWidget,
      );
      await app.tap('Cancel');
      expect(find.text('Delete purchase'), findsOneWidget);
    },
    locales: const [Locale('en', 'GB')],
    expectedSection: 'Expenses',
    initialNow: () => DateTime(2027, 1, 31),
  );

  _flowTest('validates installment count against the edited purchase total', (
    app,
  ) async {
    const error =
        'Choisissez de 2 à 120 mensualités, avec un montant positif pour chacune.';
    await app.startInstallments();
    for (final invalid in ['', '1', '3,5', '2.5', '121', '+3']) {
      await app.enter(invalid);
      await app.submitField();
      expect(find.text(error), findsOneWidget);
      expect(app.input.controller.text, invalid);
      expect(app.input.focusNode.hasFocus, isTrue);
    }
    await app.enter('4');
    await app.tap('Suivant');
    await app.tap('Date');
    await app.chooseDate(day: '20');
    await app.tap('Suivant');
    await app.tap('Retour');
    expect(find.text('20 décembre 2026'), findsOneWidget);
    await app.systemBack();
    expect(app.input.controller.text, '4');
    await app.tap('Retour');
    await app.tap('Retour');
    await app.enter('0,03');
    await app.tap('Suivant');
    await app.tap('Mensualités');
    expect(find.text('0,03\u00a0€'), findsOneWidget);
    expect(app.input.controller.text, '4');
    await app.tap('Suivant');
    expect(find.text(error), findsOneWidget);
    expect(app.input.focusNode.hasFocus, isTrue);
    await app.enter(' 2 ');
    await app.submitField();
    expect(find.text('20 décembre 2026'), findsOneWidget);
    await app.tap('Suivant');
    expect(find.text('0,03\u00a0€'), findsOneWidget);
    for (var step = 0; step < 3; step++) {
      await app.tap('Retour');
    }
    await app.tap('Une seule fois');
    expect(find.text('12 décembre 2026'), findsOneWidget);
    expect(find.text('Échéancier'), findsNothing);
    await app.save();
    await app.waitFor(find.text('Casque'));
    await app.tap('Casque');
    app.expectDetail('Casque', '0,03\u00a0€', '12 décembre 2026');
  });

  _flowTest(
    'a longer schedule requires explicit correction of an out-of-range date',
    (app) async {
      await app.startInstallments();
      await app.tap('Suivant');
      expect(find.text('31 octobre 9999'), findsOneWidget);
      await app.tap('Retour');
      await app.enter('4');
      await app.tap('Suivant');
      await app.tap('Suivant');
      expect(
        find.text('La dernière mensualité doit précéder l’an 10000.'),
        findsOneWidget,
      );
      expect(find.text('31 octobre 9999'), findsOneWidget);
      final dateButton = find.widgetWithText(TextButton, '31 octobre 9999');
      final button = app.tester.widget<TextButton>(dateButton);
      expect(button.focusNode!.hasPrimaryFocus, isTrue);
      expect(
        button.style!.side!.resolve({WidgetState.focused})!.color,
        HaloColors.of(app.tester.element(dateButton)).error,
      );
      await app.tap('Date');
      final picker = app.tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.lastDate, DateTime(9999, 9, 30));
      expect(picker.initialDate, picker.lastDate);
      await app.tap('OK');
      await app.tap('Suivant');
      expect(find.text('30 septembre 9999'), findsWidgets);
      expect(find.text('Enregistrer'), findsOneWidget);
    },
    initialNow: () => DateTime(9999, 10, 31),
  );

  _flowTest(
    '120 installments scroll independently of Save and cancel without writing',
    (app) async {
      final tester = app.tester;
      tester.view.physicalSize = const Size(320, 640);
      await tester.pump();
      await app.startInstallments();
      await app.enter('120');
      await app.tap('Suivant');
      await app.tap('Suivant');
      final save = find.text('Enregistrer').hitTestable();
      expect(save, findsOneWidget);
      final scroll = find.byType(Scrollable).first;
      for (final label in ['Mensualité 1/120', 'Mensualité 120/120']) {
        await tester.scrollUntilVisible(
          find.text(label),
          360,
          scrollable: scroll,
          maxScrolls: 100,
        );
        await tester.pumpAndSettle();
        expect(find.text(label).hitTestable(), findsOneWidget);
        expect(save, findsOneWidget);
      }
      expect(find.text('1,23\u00a0€'), findsOneWidget);
      for (var step = 0; step < 7; step++) {
        await app.tap('Retour');
      }
      await app.relaunch();
      expect(find.text('Casque'), findsNothing);
      final month = await tester.runAsync(() => app.store.readMonth(app.now));
      expect(month?.expenses, isEmpty);
    },
    brightness: Brightness.dark,
  );

  _flowTest(
    'retries a failed installment save once despite double tap and Back',
    (app) async {
      final tester = app.tester;
      await app.execute('''
      CREATE TRIGGER reject_purchase BEFORE INSERT ON installment_purchases
      BEGIN SELECT RAISE(ABORT, 'test rejection'); END
    ''');
      await app.startInstallments();
      await app.tap('Suivant');
      await app.tap('Suivant');
      await app.press('Enregistrer');
      final error = find.text('Impossible d’enregistrer le paiement.');
      await app.waitFor(error);
      expect(find.text('Fiche enregistrée.'), findsNothing);
      expect(find.text('Casque'), findsWidgets);
      expect(find.text('100,00\u00a0€'), findsOneWidget);
      await app.execute('DROP TRIGGER reject_purchase');
      await app.whileWritesBlocked(() async {
        await tester.tap(find.text('Enregistrer'));
        await tester.tap(find.text('Enregistrer'));
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pump();
        expect(error, findsNothing);
        expect(find.text('Échéancier'), findsOneWidget);
      });
      await app.waitFor(find.text('Fiche enregistrée.'));
      await tester.pumpAndSettle();
      await app.waitFor(find.text('Casque'));
      expect(find.text('33,33\u00a0€'), findsNWidgets(2));
      final saved = await tester.runAsync(() => app.store.readMonth(app.now));
      expect(saved?.expenses.single.name, 'Casque');
    },
  );

  _flowTest(
    'deleting a purchase through Day retries safely and removes every due',
    (app) async {
      final tester = app.tester;
      await app.startInstallments();
      await app.tap('Suivant');
      await app.tap('Suivant');
      await app.save();
      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Mensualité 2/3'));
      final day = find.bySemanticsLabel(RegExp('28 février 2027 ·'));
      await tester.ensureVisible(day);
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(find.text('Train'), findsOneWidget);
      await app.tap('Casque');
      const action = 'Supprimer l’achat';
      const title = 'Supprimer cet achat ?';
      final detail = ModalRoute.of(tester.element(find.text(action)))!;
      await app.tap(action);
      expect(find.text(title), findsOneWidget);
      expect(
        find.text(
          'Toutes les mensualités de cet achat seront définitivement '
          'supprimées, y compris les mensualités passées.',
        ),
        findsOneWidget,
      );
      await app.tap('Annuler');
      expect(detail.isCurrent, isTrue);
      await app.execute('''
        CREATE TRIGGER reject_purchase_delete BEFORE DELETE ON installment_purchases
        BEGIN SELECT RAISE(ABORT, 'test rejection'); END
      ''');
      await app.tap(action);
      await app.confirmDelete();
      final error = find.text('Impossible de supprimer l’achat.');
      await app.waitFor(error);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
      expect(detail.popDisposition, RoutePopDisposition.pop);
      await app.execute('DROP TRIGGER reject_purchase_delete');
      await app.tap(action);
      expect(find.text(title), findsOneWidget);
      await app.whileWritesBlocked(() async {
        final confirm = _deleteDialogAction(_deleteLabel);
        final repeat = tester.widget<TextButton>(confirm).onPressed!;
        await tester.tap(confirm);
        repeat();
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        expect(find.text(title), findsNothing);
        expect(error, findsNothing);
        expect(detail.isCurrent, isTrue);
        expect(detail.popDisposition, RoutePopDisposition.doNotPop);
        await tester.tap(find.text(action));
        await tester.pump();
        expect(find.text(title), findsNothing);
      });
      await app.waitFor(find.text('Février 2027'));
      await tester.pumpAndSettle();
      expect(_addButton.hitTestable(), findsOneWidget);
      expect(find.text('Train'), findsOneWidget);
      expect(find.text('8,00\u00a0€'), findsNWidgets(2));
      expect(find.text('Casque'), findsNothing);
      await app.relaunch();
      expect(find.text('Casque'), findsNothing);
      for (final month in [1, 2, 3]) {
        final ledger = await tester.runAsync(
          () => app.store.readMonth(DateTime(2027, month)),
        );
        expect(
          ledger!.expenses.map((entry) => entry.name),
          isNot(contains('Casque')),
        );
      }
    },
    initialNow: () => DateTime(2027, 1, 31),
    seed: (store) async {
      await store.addPayment(
        name: 'Train',
        amountCents: 800,
        date: DateTime(2027, 2, 28),
      );
    },
  );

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
    expect(find.text('Indiquez un nom.'), findsOneWidget);
    await app.enter('Figurine');
    await app.tap('Suivant');
    expect(app.input.controller.text, '17');
    await app.enter('0');
    await app.submitField();
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    await app.enter('17');
    await app.tap('Suivant');
    expect(find.text('Tous les mois'), findsNothing);
    expect(find.text('Tous les ans'), findsNothing);
    expect(find.text('Mensualités'), findsNothing);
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
    BoxDecoration nextFace() =>
        tester
                .widget<AnimatedContainer>(
                  find.descendant(
                    of: next,
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(tester.widget<HaloPrimaryButton>(next).onPressed, isNull);
    final disabledFace = nextFace();
    expect(disabledFace.gradient, isNull);
    final accent = HaloColors.of(tester.element(next)).accent;
    double opacity() => tester
        .widget<Opacity>(
          find.descendant(of: next, matching: find.byType(Opacity)),
        )
        .opacity;
    expect(disabledFace.color, accent);
    expect(opacity(), 0.46);
    expect(disabledFace.boxShadow, isEmpty);
    await app.tap('Choisir une date');
    await app.chooseDate(day: '30');
    expect(tester.widget<HaloPrimaryButton>(next).onPressed, isNotNull);
    expect(nextFace().color, accent);
    expect(opacity(), 1);
    expect(nextFace().gradient, isNull);
    expect(nextFace().boxShadow, isEmpty);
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

  _flowTest(
    'defines the monthly total display, splits it by date, and persists the rule',
    (app) async {
      final tester = app.tester;
      const includedNote = 'Précommandes du mois incluses.';
      const excludedNote = 'Précommandes du mois exclues.';
      const splitRuleHelp =
          'Pour changer cette règle, '
          'choisissez d’abord le total avec ou sans précommandes.';
      const totalLabels = [
        _withPreordersLabel,
        _withoutPreordersLabel,
        _splitByDateLabel,
      ];

      CheckedState checkedOf(String label) =>
          tester.getSemantics(find.text(label)).flagsCollection.isChecked;

      Future<void> expectCheckedOnly(String checked) async {
        for (final label in totalLabels) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          expect(
            checkedOf(label),
            label == checked ? CheckedState.isTrue : CheckedState.isFalse,
            reason: label,
          );
        }
      }

      Future<void> waitChecked(String label) async {
        for (var frame = 0; frame < 60; frame++) {
          if (find.text(label).evaluate().isNotEmpty &&
              checkedOf(label) == CheckedState.isTrue) {
            return;
          }
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(checkedOf(label), CheckedState.isTrue, reason: label);
      }

      Future<void> selectTotal(String label) async {
        await app.tap(label);
        await waitChecked(label);
      }

      void expectEntries() {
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

      void expectDecember({required bool included}) {
        expect(find.text(included ? '40,00 €' : '20,00 €'), findsOneWidget);
        expect(
          find.text(included ? includedNote : excludedNote),
          findsOneWidget,
        );
        expectEntries();
      }

      void expectSummaryRow(String label, String amount) {
        final rowLabel = find.text(label);
        expect(rowLabel, findsOneWidget);
        final labelCenter = tester.getCenter(rowLabel);
        final amounts = find.text(amount);
        expect(amounts, findsWidgets);
        final inRow = amounts.evaluate().any((element) {
          final center = tester.getCenter(find.byWidget(element.widget));
          return (center.dy - labelCenter.dy).abs() < 24 &&
              center.dx > labelCenter.dx;
        });
        expect(inRow, isTrue, reason: '$label · $amount in the summary');
      }

      void expectSplit({
        required String toDate,
        required String upcoming,
        required bool included,
      }) {
        expectSummaryRow('À ce jour', toDate);
        expectSummaryRow('À venir', upcoming);
        expect(
          tester.getTopLeft(find.text('À ce jour')).dy,
          lessThan(tester.getTopLeft(find.text('À venir')).dy),
        );
        expect(find.text('Total du mois'), findsNothing);
        expect(find.bySemanticsLabel(RegExp('Total du mois')), findsNothing);
        expect(
          find.text(included ? includedNote : excludedNote),
          findsOneWidget,
        );
        expectEntries();
      }

      Future<void> checkAlbumDay({required bool included}) async {
        await app.tap('Voir tout le mois');
        expect(
          find.bySemanticsLabel(
            '1 décembre 2026 · Précommande · Album · ${included ? '3,00 €' : 'Hors total'}',
          ),
          findsOneWidget,
        );
      }

      Future<void> expectSettings({
        required String checked,
        required bool included,
        required bool split,
      }) async {
        final settings = find.byType(HaloScaffold).last;
        Finder inSettings(String text) =>
            find.descendant(of: settings, matching: find.text(text));
        expect(inSettings('Affichage du total'), findsOneWidget);
        expect(
          inSettings('Les précommandes restent visibles dans « À recevoir ».'),
          findsOneWidget,
        );
        await expectCheckedOnly(checked);
        if (split) {
          expect(
            inSettings(included ? includedNote : excludedNote),
            findsOneWidget,
          );
          expect(inSettings(splitRuleHelp), findsOneWidget);
        } else {
          expect(inSettings(includedNote), findsNothing);
          expect(inSettings(excludedNote), findsNothing);
          expect(inSettings(splitRuleHelp), findsNothing);
        }
      }

      expectDecember(included: true);

      await app.tap('Réglages');
      await expectSettings(
        checked: _withPreordersLabel,
        included: true,
        split: false,
      );
      await selectTotal(_withoutPreordersLabel);
      await expectSettings(
        checked: _withoutPreordersLabel,
        included: false,
        split: false,
      );
      await app.tap('Retour');
      expectDecember(included: false);
      expect(_settingsFocused(tester), isTrue);

      await app.tap('Réglages');
      await selectTotal(_splitByDateLabel);
      await expectSettings(
        checked: _splitByDateLabel,
        included: false,
        split: true,
      );
      await app.tap('Retour');
      expectSplit(toDate: '20,00 €', upcoming: '0,00 €', included: false);
      expect(_settingsFocused(tester), isTrue);
      await checkAlbumDay(included: false);

      await app.relaunch();
      expectSplit(toDate: '20,00 €', upcoming: '0,00 €', included: false);
      await app.tap('Réglages');
      await expectSettings(
        checked: _splitByDateLabel,
        included: false,
        split: true,
      );
      await app.systemBack();
      expectSplit(toDate: '20,00 €', upcoming: '0,00 €', included: false);
      expect(_settingsFocused(tester), isTrue);

      await app.tap('Réglages');
      await selectTotal(_withPreordersLabel);
      await app.tap('Retour');
      expectDecember(included: true);
      expect(_settingsFocused(tester), isTrue);

      await app.tap('Réglages');
      await selectTotal(_splitByDateLabel);
      await expectSettings(
        checked: _splitByDateLabel,
        included: true,
        split: true,
      );
      await app.tap('Retour');
      expectSplit(toDate: '23,00 €', upcoming: '17,00 €', included: true);
      expect(_settingsFocused(tester), isTrue);
      await checkAlbumDay(included: true);

      await app.relaunch();
      expectSplit(toDate: '23,00 €', upcoming: '17,00 €', included: true);
      await app.tap('Réglages');
      await expectSettings(
        checked: _splitByDateLabel,
        included: true,
        split: true,
      );
      await app.systemBack();
      expectSplit(toDate: '23,00 €', upcoming: '17,00 €', included: true);
      expect(_settingsFocused(tester), isTrue);
    },
    seed: _seedDecemberPreorders,
  );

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
    expect(find.text('Indiquez un nom.'), findsOneWidget);
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    await tester.enterText(app.editName, 'Brouillon');
    await tester.pumpAndSettle();
    expect(find.text('Indiquez un nom.'), findsNothing);
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsOneWidget);
    await tester.enterText(app.editAmount, '80');
    await tester.pumpAndSettle();
    expect(find.text('Indiquez un montant supérieur à zéro.'), findsNothing);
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
    await tester.pump(const Duration(seconds: 3));
    expect(status, findsNothing);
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
      await app.waitFor(find.text('Netflix'));
      expect(
        Focus.of(tester.element(find.text(chooseSource))).hasPrimaryFocus,
        isTrue,
      );
      expect(find.text('Autre'), findsOneWidget);
      for (final label in ['Netflix', 'Spotify', 'YouTube Premium']) {
        expect(find.text(label), findsOneWidget);
      }
      await app.tap('Retour');
      expect(app.input.controller.text, isEmpty);
      expect(launcherFocused(chooseSource), isTrue);

      await app.tap('Suivant');
      expect(find.text('Indiquez un nom.'), findsOneWidget);
      await app.tap(chooseSource);
      await app.waitFor(find.text('Fnac'));
      await app.tap('Fnac');
      expect(app.input.controller.text, 'Fnac');
      expect(find.text('Indiquez un nom.'), findsNothing);
      expect(launcherFocused('Source : Fnac'), isTrue);

      await app.tap('Source : Fnac');
      await app.waitFor(find.text('Spotify'));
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
      await app.waitFor(find.text('Netflix'));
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

  _flowTest(
    'keeps a payment source on cancel but clears it with Autre',
    (app) async {
      final tester = app.tester;
      const chooseSource = 'Choisir une source';

      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      await app.enter('Casque');
      await app.tap(chooseSource);
      await app.waitFor(find.text('Fnac'));
      expect(find.text('Autre'), findsOneWidget);
      await app.tap('Fnac');
      expect(app.input.controller.text, 'Casque');
      expect(find.text('Source : Fnac'), findsOneWidget);

      await app.tap('Source : Fnac');
      await app.waitFor(find.text('Fnac'));
      await app.tap('Retour');
      expect(find.text('Source : Fnac'), findsOneWidget);
      expect(app.input.controller.text, 'Casque');

      await app.tap('Source : Fnac');
      await app.waitFor(find.text('Fnac'));
      await app.systemBack();
      expect(find.text('Source : Fnac'), findsOneWidget);
      expect(app.input.controller.text, 'Casque');

      await app.tap('Source : Fnac');
      await app.waitFor(find.text('Autre'));
      await app.tap('Autre');
      expect(find.text(chooseSource), findsOneWidget);
      expect(find.text('Source : Fnac'), findsNothing);
      expect(app.input.controller.text, 'Casque');
      expect(
        Focus.of(tester.element(find.text(chooseSource))).hasPrimaryFocus,
        isTrue,
      );

      await app.tap('Suivant');
      expect(find.text('Étape 03 · Montant'), findsOneWidget);
      await app.enter('24,99');
      await app.tap('Suivant');
      await app.tap('Une seule fois');
      expect(find.text('Source'), findsNothing);
      await app.save();
      await app.waitFor(find.text('Casque'));
      expect(find.text('Source'), findsNothing);
      expect(find.text('24,99\u00a0€'), findsNWidgets(2));
    },
    seed: (store) async {
      await store.createSource('Fnac');
    },
  );

  _flowTest(
    'creates an optional reusable source from a manual subscription name',
    (app) async {
      final tester = app.tester;
      const createSource = 'Créer une source';

      Finder dialogEntry() => find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(EditableText),
      );

      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.waitFor(find.text('Autre'));
      await app.tap('Autre');
      expect(find.text('Étape 03 · Nom'), findsOneWidget);
      await app.enter('Mon serveur');

      await app.tap('Suivant');
      expect(find.text('Étape 04 · Montant'), findsOneWidget);
      expect(
        (await tester.runAsync(() => _customSources(app.store)))!,
        isEmpty,
      );
      await app.tap('Retour');
      expect(find.text('Étape 03 · Nom'), findsOneWidget);
      expect(app.input.controller.text, 'Mon serveur');

      await app.tap(createSource);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        tester.widget<EditableText>(dialogEntry()).controller.text,
        'Mon serveur',
      );
      expect(_dialogText('Choisir un logo'), findsOneWidget);
      await app.tap('Annuler');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Étape 03 · Nom'), findsOneWidget);
      expect(app.input.controller.text, 'Mon serveur');
      expect(
        (await tester.runAsync(() => _customSources(app.store)))!,
        isEmpty,
      );

      await app.tap(createSource);
      expect(find.byType(AlertDialog), findsOneWidget);
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('debian');
      await app.waitFor(find.text('Debian'));
      await app.tap('Debian');
      await tester.pumpAndSettle();
      expect(_dialogText('Changer le logo'), findsOneWidget);
      await app.tap('Créer');
      await app.waitFor(find.text('Étape 03 · Montant'));
      expect(app.input.focusNode.hasPrimaryFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.byType(AlertDialog), findsNothing);

      final saved = (await tester.runAsync(() => _customSources(app.store)))!;
      expect(saved.map((source) => source.name), ['Mon serveur']);
      expect(saved.single.logoId, 'debian-open-logo');
      final beforeSave = (await tester.runAsync(
        () => app.store.readMonth(DateTime(2026, 12)),
      ))!;
      expect(beforeSave.expenses, isEmpty);
      expect(beforeSave.preorders, isEmpty);

      await app.tap('Retour');
      expect(find.text('Étape 02 · Service'), findsOneWidget);
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);

      await app.relaunch();
      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);
      await app.tap('Mon serveur');
      expect(find.text('Étape 03 · Montant'), findsOneWidget);
    },
    wrap: (child) => _withLogoAssets(child),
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
    tester.view.padding = const FakeViewPadding(bottom: 24);
    await tester.pump();
    final status = find.text('Source créée.');
    expect(status.hitTestable(), findsNothing);
    expect(
      tester.getRect(status).bottom,
      tester.view.physicalSize.height - 24 - 18 - 12,
    );
    final row = tester.getTopLeft(find.text('Fnac'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Source créée.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Source créée.'), findsNothing);
    expect(tester.getTopLeft(find.text('Fnac')), row);
    tester.view.resetPadding();
    await tester.pump();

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
      () => _customSources(app.store),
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
    for (final label in ['Autre', 'Netflix', 'Spotify', 'YouTube Premium']) {
      expect(find.text(label), findsOneWidget);
    }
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
    final kept = (await tester.runAsync(() => _customSources(app.store)))!;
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
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(sourcesFocused(), isTrue);
    await app.tap('Retour');
    await app.waitFor(find.text('Décembre 2026'));

    await app.tap('Ajouter une dépense');
    await app.tap('Paiement');
    await app.tap('Choisir une source');
    await app.waitFor(find.text('Netflix'));
    expect(find.text('Fnac'), findsNothing);
    for (final label in ['Autre', 'Netflix', 'Spotify', 'YouTube Premium']) {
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

  for (final (width, height) in [(320.0, 640.0), (390.0, 844.0)]) {
    const longName = 'Collection de disques et de bandes originales';
    _flowTest(
      'keeps manual entry first and source cards uniform at ${width.toInt()} px',
      (app) async {
        final tester = app.tester;
        tester.view.physicalSize = Size(width, height);
        await tester.pumpAndSettle();

        Finder button(String label) => find.ancestor(
          of: find.text(label),
          matching: find.byType(OutlinedButton),
        );

        void expectOrder(List<String> labels) {
          for (var index = 1; index < labels.length; index++) {
            final previous = tester.getTopLeft(button(labels[index - 1]));
            final current = tester.getTopLeft(button(labels[index]));
            final sameRow = (previous.dy - current.dy).abs() < 1;
            expect(
              sameRow ? current.dx > previous.dx : current.dy > previous.dy,
              isTrue,
              reason: '${labels[index]} should follow ${labels[index - 1]}',
            );
          }
        }

        void expectUniformGrid(List<String> labels) {
          final first = tester.getSize(button(labels.first));
          for (final label in labels) {
            final size = tester.getSize(button(label));
            expect(size.width, first.width);
            expect(size.height, first.height);
            final rect = tester.getRect(button(label));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(width));
          }
          expectOrder(labels);
          final label = tester.widget<Text>(find.text(longName));
          expect(label.maxLines, 2);
          expect(label.overflow, TextOverflow.ellipsis);
          expect(tester.getSemantics(find.text(longName)).label, longName);
          expect(tester.takeException(), isNull);
        }

        await app.tap('Ajouter une dépense');
        await app.tap('Abonnement');
        await app.waitFor(find.text('Serveur maison'));
        await _expectRenderedLogo(tester, _debianAsset);
        expectUniformGrid([
          'Autre',
          'Album photo',
          longName,
          'Serveur maison',
          'Netflix',
          'Spotify',
          'YouTube Premium',
        ]);

        await app.tap('Retour');
        await app.tap('Retour');
        await app.waitFor(find.text('Décembre 2026'));

        await app.tap('Ajouter une dépense');
        await app.tap('Paiement');
        await app.tap('Choisir une source');
        await app.waitFor(find.text('Serveur maison'));
        await _expectRenderedLogo(tester, _debianAsset);
        expectUniformGrid([
          'Autre',
          'Album photo',
          longName,
          'Serveur maison',
          'Netflix',
          'Spotify',
          'YouTube Premium',
        ]);
      },
      seed: (store) async {
        await store.createSource('Serveur maison', logoId: 'debian-open-logo');
        await store.createSource('Album photo');
        await store.createSource(longName);
      },
      wrap: (child) => _withLogoAssets(child),
    );
  }

  for (final (width, height) in [(320.0, 640.0), (390.0, 844.0)]) {
    _flowTest(
      'orders pinned sources in Settings and both pickers at ${width.toInt()} px',
      (app) async {
        final tester = app.tester;
        tester.view.physicalSize = Size(width, height);
        await tester.pumpAndSettle();

        const favoriteOrder = ['Alfa', 'Zulu', 'Netflix', 'Spotify'];
        const pinnedPickerOrder = [
          'Autre',
          'Alfa',
          'Zulu',
          'Netflix',
          'Spotify',
          'Marché',
          'YouTube Premium',
        ];
        const unpinnedPickerOrder = [
          'Autre',
          'Zulu',
          'Spotify',
          'Alfa',
          'Marché',
          'Netflix',
          'YouTube Premium',
        ];

        Finder card(String label) => find.ancestor(
          of: find.text(label),
          matching: find.byType(OutlinedButton),
        );

        void expectOrder(List<String> labels) {
          for (var index = 1; index < labels.length; index++) {
            final previous = tester.getTopLeft(card(labels[index - 1]));
            final current = tester.getTopLeft(card(labels[index]));
            final sameRow = (previous.dy - current.dy).abs() < 1;
            expect(
              sameRow ? current.dx > previous.dx : current.dy > previous.dy,
              isTrue,
              reason: '${labels[index]} should follow ${labels[index - 1]}',
            );
          }
        }

        void expectPickerGrid(List<String> labels, List<String> favorites) {
          final stars = find.byIcon(Icons.star);
          expect(stars, findsNWidgets(favorites.length));
          final starCenters = [
            for (var index = 0; index < favorites.length; index++)
              tester.getCenter(stars.at(index)),
          ];
          final first = tester.getSize(card(labels.first));
          for (final label in labels) {
            final size = tester.getSize(card(label));
            expect(size.width, first.width);
            expect(size.height, first.height);
            final rect = tester.getRect(card(label));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(width));
            final isFavorite = favorites.contains(label);
            expect(
              starCenters.where(rect.contains),
              hasLength(isFavorite ? 1 : 0),
            );
          }
          expectOrder(labels);
          expect(tester.takeException(), isNull);
          final semantics = tester.ensureSemantics();
          final announcedFavorites = [
            for (final label in labels)
              if (find
                  .bySemanticsLabel('$label, source favorite')
                  .evaluate()
                  .isNotEmpty)
                label,
          ];
          semantics.dispose();
          expect(announcedFavorites, favorites);
        }

        Future<void> backHome() async {
          for (var step = 0; step < 5; step++) {
            if (find.text('Décembre 2026').evaluate().isNotEmpty) return;
            await app.tap('Retour');
          }
          await app.waitFor(find.text('Décembre 2026'));
        }

        void expectStar(ExpenseSource source, {required bool filled}) {
          expect(
            find.descendant(
              of: _sourceRow(source),
              matching: find.byIcon(filled ? Icons.star : Icons.star_border),
            ),
            findsOneWidget,
          );
        }

        await app.tap('Réglages');
        await app.tap('Sources');
        await app.waitFor(find.text('Zulu'));

        expect(find.text('Favoris'), findsNothing);
        for (final name in ['Alfa', 'Marché', 'Zulu', 'YouTube Premium']) {
          expect(find.text(name), findsOneWidget);
        }

        for (final name in ['Spotify', 'Netflix', 'Zulu', 'Alfa']) {
          await _toggleFavorite(app, name);
        }

        expect(find.text('Favoris'), findsOneWidget);
        for (final name in favoriteOrder) {
          expect(find.text(name), findsOneWidget);
        }
        final favoriteTops = [
          for (final name in favoriteOrder) tester.getTopLeft(find.text(name)),
        ];
        for (var index = 1; index < favoriteTops.length; index++) {
          expect(
            favoriteTops[index].dy,
            greaterThan(favoriteTops[index - 1].dy),
          );
        }
        final favorisTop = tester.getTopLeft(find.text('Favoris')).dy;
        final mesSourcesTop = tester.getTopLeft(find.text('Mes sources')).dy;
        final builtInsTop = tester
            .getTopLeft(find.text('Sources intégrées'))
            .dy;
        expect(favorisTop, lessThan(favoriteTops.first.dy));
        expect(favoriteTops.last.dy, lessThan(mesSourcesTop));
        final marcheTop = tester.getTopLeft(find.text('Marché')).dy;
        expect(marcheTop, greaterThan(mesSourcesTop));
        expect(marcheTop, lessThan(builtInsTop));
        expect(
          tester.getTopLeft(find.text('YouTube Premium')).dy,
          greaterThan(builtInsTop),
        );

        final alfa = await _sourceNamed(app, 'Alfa');
        expectStar(alfa, filled: true);
        expect(
          find.descendant(
            of: _sourceRow(alfa),
            matching: find.text('Modifier le logo'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: _sourceRow(alfa),
            matching: find.text(_deleteLabel),
          ),
          findsOneWidget,
        );
        for (final name in ['Netflix', 'Spotify']) {
          final source = await _sourceNamed(app, name);
          expectStar(source, filled: true);
          expect(
            find.descendant(
              of: _sourceRow(source),
              matching: find.text('Modifier le logo'),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: _sourceRow(source),
              matching: find.text(_deleteLabel),
            ),
            findsNothing,
          );
        }

        await backHome();

        await app.tap('Ajouter une dépense');
        await app.tap('Paiement');
        await app.tap('Choisir une source');
        await app.waitFor(find.text('Zulu'));
        expectPickerGrid(pinnedPickerOrder, favoriteOrder);

        await app.tap('Spotify');
        await tester.pumpAndSettle();
        expect(app.input.controller.text, 'Spotify');
        await app.enter('Casque');
        await app.tap('Source : Spotify');
        await app.waitFor(find.text('Autre'));
        await app.tap('Autre');
        expect(app.input.controller.text, 'Casque');
        expect(find.text('Source : Spotify'), findsNothing);
        await backHome();

        await app.tap('Ajouter une dépense');
        await app.tap('Abonnement');
        await app.waitFor(find.text('Zulu'));
        expectPickerGrid(pinnedPickerOrder, favoriteOrder);
        await app.tap('Alfa');
        expect(find.text('Étape 03 · Montant'), findsOneWidget);
        await backHome();

        await app.relaunch();
        await app.waitFor(find.text('Décembre 2026'));
        await app.tap('Réglages');
        await app.tap('Sources');
        await app.waitFor(find.text('Zulu'));
        for (final name in favoriteOrder) {
          final source = await _sourceNamed(app, name);
          expect(source.isFavorite, isTrue);
          expectStar(source, filled: true);
        }

        await _toggleFavorite(app, 'Netflix');
        await _toggleFavorite(app, 'Alfa');
        expect(find.text('Favoris'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Favoris')).dy,
          lessThan(tester.getTopLeft(find.text('Zulu')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Zulu')).dy,
          lessThan(tester.getTopLeft(find.text('Spotify')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Spotify')).dy,
          lessThan(tester.getTopLeft(find.text('Mes sources')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Alfa')).dy,
          greaterThan(tester.getTopLeft(find.text('Mes sources')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Netflix')).dy,
          greaterThan(tester.getTopLeft(find.text('Sources intégrées')).dy),
        );

        await backHome();
        await app.tap('Ajouter une dépense');
        await app.tap('Paiement');
        await app.tap('Choisir une source');
        await app.waitFor(find.text('Zulu'));
        expectPickerGrid(unpinnedPickerOrder, ['Zulu', 'Spotify']);
        await backHome();

        await app.tap('Ajouter une dépense');
        await app.tap('Abonnement');
        await app.waitFor(find.text('Zulu'));
        expectPickerGrid(unpinnedPickerOrder, ['Zulu', 'Spotify']);
        await app.tap('Alfa');
        expect(find.text('Étape 03 · Montant'), findsOneWidget);
        await backHome();
      },
      seed: (store) async {
        await store.createSource('Zulu');
        await store.createSource('Alfa');
        await store.createSource('Marché');
      },
    );
  }

  _flowTest(
    'searches and assigns a source logo, then reuses it across relaunch',
    (app) async {
      final tester = app.tester;
      const createSource = 'Créer une source';
      const chooseLogo = 'Choisir un logo';
      const changeLogo = 'Changer le logo';

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await tester.pumpAndSettle();

      await app.tap(createSource);
      await app.enter('Mon serveur');
      await app.tap(chooseLogo);
      await app.waitFor(find.text('Saisissez un nom de service.'));
      expect(find.text('Debian'), findsNothing);
      expect(find.text('Jellyfin'), findsNothing);
      expect(app.input.controller.text, isEmpty);

      await app.enter('jellyfin');
      await app.waitFor(find.text('Jellyfin'));
      expect(find.text('1 logo trouvé.'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('1 logo trouvé.')).label,
        '1 logo trouvé. Jellyfin.',
      );
      expect(
        tester
            .getSemantics(find.text('1 logo trouvé.'))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      await _expectRenderedLogo(tester, _jellyfinAsset);

      await app.tap('Crédits des logos');
      await app.waitFor(find.byType(SelectableText));
      final credits = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      for (final notice in [
        'Dashboard Icons',
        'Debian Open Use Logo',
        'CC BY-SA 3.0',
        'Jellyfin',
        'CC BY-SA 4.0',
        'Apache License',
      ]) {
        expect(credits, contains(notice));
      }
      await app.tap('Retour');
      await app.waitFor(find.text('Jellyfin'));
      expect(app.input.controller.text, 'jellyfin');
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'source-logo-query',
      );

      await app.enter('  dEBIAN  gnu/linux ');
      await app.waitFor(find.text('Debian'));
      expect(find.text('Jellyfin'), findsNothing);
      expect(find.text('1 logo trouvé.'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('1 logo trouvé.')).label,
        '1 logo trouvé. Debian.',
      );
      await _expectRenderedLogo(tester, _debianAsset);

      await app.tap('Debian');
      await tester.pumpAndSettle();
      expect(find.text(changeLogo), findsOneWidget);
      expect(find.text('Retirer le logo'), findsOneWidget);
      expect(app.input.controller.text, 'Mon serveur');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');
      await _expectRenderedLogo(tester, _debianAsset);
      expect(
        (await tester.runAsync(() => _customSources(app.store)))!,
        isEmpty,
      );

      await app.tap('Créer');
      await app.waitFor(find.text('Source créée.'));
      await tester.pumpAndSettle();
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);

      await app.relaunch();
      await app.waitFor(find.text('Décembre 2026'));
      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);
      expect(find.text('Modifier le logo'), findsOneWidget);

      await app.tap('Retour');
      await app.tap('Retour');
      await app.waitFor(find.text('Décembre 2026'));

      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);
      expect(find.text('Netflix'), findsOneWidget);
      expect(_netflixIcon, findsOneWidget);
      await app.tap('Retour');
      await app.tap('Retour');
      await app.waitFor(find.text('Décembre 2026'));

      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      await app.tap('Choisir une source');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);
      await app.tap('Mon serveur');
      await tester.pumpAndSettle();
      await _expectRenderedLogo(tester, _debianAsset);
      expect(app.input.controller.text, 'Mon serveur');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'payment-source');

      await app.enter('Serveur perso');
      await app.tap('Suivant');
      await app.enter('9');
      await app.tap('Suivant');
      await app.tap('Une seule fois');
      expect(find.text('Source'), findsOneWidget);
      await app.save();
      await app.waitFor(find.text('Serveur perso'));
      app.expectFold('9,00\u00a0€');
      await app.tap('Serveur perso');
      expect(find.text('Source'), findsOneWidget);
      expect(find.text('Mon serveur'), findsOneWidget);
      await app.waitFor(find.byType(SourceLogoImage));
      await _expectRenderedLogo(tester, _debianAsset);
      await app.systemBack();
    },
    wrap: (child) => _withLogoAssets(child),
  );

  _flowTest(
    'edits, cancels, removes and reports a stale source logo',
    (app) async {
      final tester = app.tester;
      const editLogo = 'Modifier le logo';
      const chooseLogo = 'Choisir un logo';
      const changeLogo = 'Changer le logo';
      const removeLogo = 'Retirer le logo';
      const savedLogo = 'Logo mis à jour.';

      Future<String?> storedLogoId() async =>
          (await tester.runAsync(() => _customSources(app.store)))!
              .single
              .logoId;

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _debianAsset);

      await app.tap(editLogo);
      await tester.pumpAndSettle();
      expect(_dialogText(editLogo), findsOneWidget);
      expect(_dialogText('Mon serveur'), findsOneWidget);
      expect(_dialogText(changeLogo), findsOneWidget);
      expect(_dialogText(removeLogo), findsOneWidget);
      expect(
        tester.widget<TextButton>(_dialogAction('Enregistrer')).onPressed,
        isNull,
      );
      await _expectRenderedLogo(tester, _debianAsset, count: 2);

      await app.tap(changeLogo);
      await app.waitFor(find.text('Rechercher un logo'));
      await app.tap('Retour');
      await tester.pumpAndSettle();
      expect(_dialogText(editLogo), findsOneWidget);
      await _expectRenderedLogo(tester, _debianAsset, count: 2);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');

      await app.tap(changeLogo);
      await app.waitFor(find.text('Rechercher un logo'));
      await app.enter('jellyfin');
      await app.waitFor(find.text('Jellyfin'));
      await app.systemBack();
      await tester.pumpAndSettle();
      expect(_dialogText(editLogo), findsOneWidget);
      await _expectRenderedLogo(tester, _debianAsset, count: 2);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');

      await app.tap(changeLogo);
      await app.waitFor(find.text('Rechercher un logo'));
      await app.enter('jellyfin');
      await app.waitFor(find.text('Jellyfin'));
      await app.tap('Jellyfin');
      await tester.pumpAndSettle();
      await _expectRenderedLogo(tester, _jellyfinAsset);
      await app.tap('Annuler');
      await tester.pumpAndSettle();
      await _expectRenderedLogo(tester, _debianAsset);
      expect(await storedLogoId(), 'debian-open-logo');
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'sources-edit-logo',
      );

      await app.tap(editLogo);
      await app.tap(changeLogo);
      await app.waitFor(find.text('Rechercher un logo'));
      await app.enter('jellyfin');
      await app.waitFor(find.text('Jellyfin'));
      await app.tap('Jellyfin');
      await tester.pumpAndSettle();
      await _expectRenderedLogo(tester, _jellyfinAsset);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');
      await app.tap('Enregistrer');
      await app.waitForGone(find.byType(AlertDialog));
      await tester.pumpAndSettle();
      expect(find.text(savedLogo), findsOneWidget);
      await app.waitFor(find.text(editLogo));
      await _expectRenderedLogo(tester, _jellyfinAsset);
      expect(await storedLogoId(), 'jellyfin-mark');

      await app.relaunch();
      await app.waitFor(find.text('Décembre 2026'));
      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedLogo(tester, _jellyfinAsset);
      expect(find.byType(SourceLogoImage), findsOneWidget);

      await app.tap(editLogo);
      await app.tap(removeLogo);
      await tester.pumpAndSettle();
      expect(_dialogText(chooseLogo), findsOneWidget);
      expect(_dialogText(changeLogo), findsNothing);
      expect(_dialogText(removeLogo), findsNothing);
      await app.tap('Enregistrer');
      await app.waitForGone(find.byType(AlertDialog));
      await tester.pumpAndSettle();
      expect(find.text(savedLogo), findsOneWidget);
      await app.waitFor(find.text(editLogo));
      await _expectRenderedLogo(tester, _jellyfinAsset, count: 0);
      expect(find.byType(SourceLogoImage), findsNothing);
      expect(await storedLogoId(), isNull);

      await app.tap(editLogo);
      await app.tap(chooseLogo);
      await app.waitFor(find.text('Rechercher un logo'));
      await app.enter('debian');
      await app.waitFor(find.text('Debian'));
      await app.tap('Debian');
      await tester.pumpAndSettle();
      await app.execute(
        "DELETE FROM expense_sources WHERE name = 'Mon serveur'",
      );
      await app.tap('Enregistrer');
      await app.waitFor(find.text('Cette source n’est plus disponible.'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Cette source n’est plus disponible.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await app.waitFor(find.text('Aucune source personnalisée.'));
      expect(find.text(editLogo), findsNothing);
    },
    seed: (store) async {
      await store.createSource('Mon serveur', logoId: 'debian-open-logo');
    },
    wrap: (child) => _withLogoAssets(child),
  );

  for (final mode in [_CatalogMode.missing, _CatalogMode.malformed]) {
    _flowTest(
      'keeps sources usable when the logo catalog is ${mode.name}',
      (app) async {
        final tester = app.tester;
        const failure =
            'Impossible de charger les logos. Vous pouvez enregistrer la source sans logo.';

        await app.tap('Réglages');
        await app.tap('Sources');
        await app.waitFor(find.text('Mon serveur'));
        await _expectRenderedLogo(tester, _debianAsset);

        await app.tap('Modifier le logo');
        await app.tap('Changer le logo');
        await app.waitFor(find.text(failure));
        expect(find.text('Debian'), findsNothing);
        expect(find.text('Jellyfin'), findsNothing);
        await app.tap('Retour');
        await tester.pumpAndSettle();
        expect(_dialogText('Modifier le logo'), findsOneWidget);
        await _expectRenderedLogo(tester, _debianAsset, count: 2);
        await app.tap('Annuler');
        await tester.pumpAndSettle();

        await app.tap('Créer une source');
        await app.enter('Sans logo');
        await app.tap('Choisir un logo');
        await app.waitFor(find.text(failure));
        await app.tap('Crédits des logos');
        await app.waitFor(find.byType(SelectableText));
        expect(
          tester.widget<SelectableText>(find.byType(SelectableText)).data,
          contains('Dashboard Icons'),
        );
        await app.tap('Retour');
        await app.waitFor(find.text('Rechercher un logo'));
        await app.tap('Retour');
        await tester.pumpAndSettle();
        expect(app.input.controller.text, 'Sans logo');
        await app.tap('Créer');
        await app.waitFor(find.text('Source créée.'));
        final sources = (await tester.runAsync(
          () => _customSources(app.store),
        ))!;
        expect(
          sources.where((source) => source.name == 'Sans logo').single.logoId,
          isNull,
        );
        expect(
          sources.where((source) => source.name == 'Mon serveur').single.logoId,
          'debian-open-logo',
        );
      },
      wrap: (child) => _withLogoAssets(child, mode: mode),
      seed: (store) async {
        await store.createSource('Mon serveur', logoId: 'debian-open-logo');
      },
    );
  }

  _flowTest('shows the logo prompt and a no-result message without a logo', (
    app,
  ) async {
    final tester = app.tester;
    await app.tap('Réglages');
    await app.tap('Sources');
    await app.waitFor(find.text('Aucune source personnalisée.'));
    await tester.pumpAndSettle();

    await app.tap('Créer une source');
    await app.enter('Serveur local');
    await app.tap('Choisir un logo');
    await app.waitFor(find.text('Saisissez un nom de service.'));
    expect(find.text('Debian'), findsNothing);
    expect(find.text('Jellyfin'), findsNothing);

    await app.enter('aucun-logo-zqv');
    await app.waitFor(find.text('Aucun logo trouvé.'));
    expect(find.text('Debian'), findsNothing);

    await app.tap('Retour');
    await tester.pumpAndSettle();
    expect(_dialogText('Choisir un logo'), findsOneWidget);
    await app.tap('Créer');
    await app.waitFor(find.text('Source créée.'));
    await tester.pumpAndSettle();
    await app.waitFor(find.text('Serveur local'));
    expect(find.byType(SourceLogoImage), findsNothing);
    final sources = (await tester.runAsync(() => _customSources(app.store)))!;
    expect(sources.single.name, 'Serveur local');
    expect(sources.single.logoId, isNull);
  }, wrap: (child) => _withLogoAssets(child));

  _flowTest(
    'preserves a source with an unknown logo and offers removal in the editor',
    (app) async {
      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Ancien logo'));
      expect(find.byType(SourceLogoImage), findsNothing);
      expect(find.text('Modifier le logo'), findsOneWidget);
      await app.tap('Modifier le logo');
      expect(
        find.text('Logo indisponible. Choisissez un autre logo ou retirez-le.'),
        findsOneWidget,
      );
      await app.tap('Retirer le logo');
      expect(
        find.text('Logo indisponible. Choisissez un autre logo ou retirez-le.'),
        findsNothing,
      );
      await app.tap('Annuler');

      await app.tap('Retour');
      await app.tap('Retour');
      await app.waitFor(find.text('Décembre 2026'));
      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      await app.tap('Choisir une source');
      await app.waitFor(find.text('Ancien logo'));
      expect(find.byType(SourceLogoImage), findsNothing);
      await app.tap('Ancien logo');
      expect(app.input.controller.text, 'Ancien logo');
    },
    seed: (store) async {
      await store.createSource('Ancien logo', logoId: 'legacy-mark');
    },
  );

  for (final missing in [true, false]) {
    const logoId = 'dashboard-icons:sonarr';
    final corrupt = Uint8List.fromList([1, 2, 3]);
    final transport = _FakeDashboardIcons();
    _flowTest(
      'warns in the source editor when stored logo bytes are ${missing ? 'missing' : 'corrupt'}',
      (app) async {
        final tester = app.tester;
        if (missing) {
          await app.execute(
            "DELETE FROM selected_source_logos WHERE id = '$logoId'",
          );
        }
        await app.tap('Réglages');
        await app.tap('Sources');
        await app.waitFor(find.text('Mon serveur'));
        final warning = find.text(
          'Logo indisponible. Choisissez un autre logo ou retirez-le.',
        );
        expect(warning, findsNothing);
        await app.tap('Modifier le logo');
        await app.waitFor(warning);
        expect(
          tester.getSemantics(warning).flagsCollection.isLiveRegion,
          isTrue,
        );
        expect(_dialogText('Mon serveur'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ExpenseGlyph),
          ),
          findsOneWidget,
        );
        expect(transport.requests, isEmpty);
        if (missing) {
          await app.tap('Retirer le logo');
        } else {
          await app.tap('Changer le logo');
          await app.waitFor(find.text('Rechercher un logo'));
          await app.enter('immich');
          await app.waitFor(find.text('Immich'));
          await _pumpOnlineLogo(tester);
          await app.tap('Immich');
          await _expectRenderedMemoryLogo(tester, transport.imageBytes);
        }
        expect(warning, findsNothing);
        await app.tap('Annuler');
        final sources = (await tester.runAsync(
          () => _customSources(app.store),
        ))!;
        expect(sources.single.logoId, logoId);
        expect(
          await tester.runAsync(() => app.store.loadSourceLogo(logoId)),
          missing ? isNull : orderedEquals(corrupt),
        );
      },
      seed: (store) async {
        await store.createSource(
          'Mon serveur',
          logoId: logoId,
          logoBytes: corrupt,
        );
      },
      dashboardIconsClient: transport.client,
    );
  }

  final onlineTransport = _FakeDashboardIcons();
  _flowTest(
    'previews online logos before selection and keeps the image offline',
    (app) async {
      final tester = app.tester;
      final transport = onlineTransport;
      final imageBytes = transport.imageBytes;

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await tester.pumpAndSettle();

      await app.tap('Créer une source');
      await app.enter('Mon serveur');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      expect(transport.requests, [_indexUri]);
      expect(find.text('Sonarr'), findsNothing);

      await app.enter('sonarr');
      await app.waitFor(find.text('Sonarr'));
      expect(transport.requests, [_indexUri]);
      await app.enter('  tv-manager ');
      await app.waitFor(find.text('Sonarr'));
      expect(transport.requests, [_indexUri]);
      final sonarrRow = find.ancestor(
        of: find.text('Sonarr'),
        matching: find.byType(OutlinedButton),
      );
      final restingHeight = tester.getSize(sonarrRow).height;
      // Shelf logo results are line rows, not the former vertical cards.
      expect(restingHeight, 64);

      await _pumpOnlineLogo(tester);
      expect(transport.requests, [_indexUri, _logoUri('sonarr')]);
      await _expectRowMemoryLogo(tester, 'Sonarr', imageBytes);
      expect(tester.getSize(sonarrRow).height, restingHeight);
      expect(find.text('Changer le logo'), findsNothing);

      await app.press('Sonarr');
      await app.waitFor(find.text('Changer le logo'));
      await tester.pumpAndSettle();
      await _expectRenderedMemoryLogo(tester, imageBytes);
      expect(transport.requests, [_indexUri, _logoUri('sonarr')]);
      expect(app.input.controller.text, 'Mon serveur');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'sources-logo');
      expect(
        (await tester.runAsync(() => _customSources(app.store)))!,
        isEmpty,
      );

      await app.tap('Créer');
      await app.waitFor(find.text('Source créée.'));
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedMemoryLogo(tester, imageBytes);
      expect(
        await tester.runAsync(
          () => app.store.loadSourceLogo('dashboard-icons:sonarr'),
        ),
        orderedEquals(imageBytes),
      );

      await app.tap('Créer une source');
      await app.enter('Autre serveur');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('sonarr');
      await app.waitFor(find.text('Sonarr'));
      await _pumpOnlineLogo(tester);
      await _expectRowMemoryLogo(tester, 'Sonarr', imageBytes);
      expect(transport.requests, [_indexUri, _logoUri('sonarr'), _indexUri]);
      await app.press('Sonarr');
      await app.waitFor(find.text('Changer le logo'));
      await tester.pumpAndSettle();
      await _expectRenderedMemoryLogo(tester, imageBytes, count: 2);
      expect(transport.requests, [_indexUri, _logoUri('sonarr'), _indexUri]);
      await app.tap('Annuler');

      var offlineRequests = 0;
      app.dashboardIconsClient = DashboardIconsClient(
        fetch: (uri, limit) async {
          offlineRequests++;
          throw const SocketException('offline');
        },
      );
      await app.relaunch();
      await app.waitFor(find.text('Décembre 2026'));
      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedMemoryLogo(tester, imageBytes);
      expect(offlineRequests, 0);

      await app.tap('Retour');
      await app.tap('Retour');
      await app.waitFor(find.text('Décembre 2026'));
      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedMemoryLogo(tester, imageBytes);
      expect(_netflixIcon, findsOneWidget);
      await app.tap('Retour');
      await app.tap('Retour');
      await app.waitFor(find.text('Décembre 2026'));

      await app.tap('Ajouter une dépense');
      await app.tap('Paiement');
      await app.tap('Choisir une source');
      await app.waitFor(find.text('Mon serveur'));
      await _expectRenderedMemoryLogo(tester, imageBytes);
      await app.tap('Mon serveur');
      await tester.pumpAndSettle();
      await _expectRenderedMemoryLogo(tester, imageBytes);
      expect(app.input.controller.text, 'Mon serveur');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'payment-source');
    },
    wrap: (child) => _withLogoAssets(child),
    dashboardIconsClient: onlineTransport.client,
  );

  final retryTransport = _FakeDashboardIcons()..imageFailures = 1;
  _flowTest(
    'retries a failed online logo download and can save without one',
    (app) async {
      final tester = app.tester;
      final transport = retryTransport;
      const failure =
          'Impossible de télécharger le logo. Vous pouvez enregistrer la source sans logo.';

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await tester.pumpAndSettle();

      await app.tap('Créer une source');
      await app.enter('Serveur retry');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('sonarr');
      await app.waitFor(find.text('Sonarr'));
      final sonarrRow = find.ancestor(
        of: find.text('Sonarr'),
        matching: find.byType(OutlinedButton),
      );
      final restingHeight = tester.getSize(sonarrRow).height;
      await _pumpOnlineLogo(tester);
      expect(transport.requests, [_indexUri, _logoUri('sonarr')]);
      expect(find.text('Sonarr'), findsOneWidget);
      expect(find.text(failure), findsNothing);
      expect(_memoryLogo(transport.imageBytes), findsNothing);
      expect(tester.getSize(sonarrRow).height, restingHeight);
      expect(tester.widget<OutlinedButton>(sonarrRow).onPressed, isNotNull);

      await app.press('Sonarr');
      await app.waitFor(find.text('Changer le logo'));
      await tester.pumpAndSettle();
      await _expectRenderedMemoryLogo(tester, transport.imageBytes);
      expect(transport.requests, [
        _indexUri,
        _logoUri('sonarr'),
        _logoUri('sonarr'),
      ]);
      await app.tap('Créer');
      await app.waitFor(find.text('Source créée.'));
      await app.waitFor(find.text('Serveur retry'));
      await _expectRenderedMemoryLogo(tester, transport.imageBytes);

      transport.failImages = true;
      await app.tap('Créer une source');
      await app.enter('Sans logo');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('immich');
      await app.waitFor(find.text('Immich'));
      await _pumpOnlineLogo(tester);
      expect(transport.requests.last, _logoUri('immich'));
      expect(find.text('Immich'), findsOneWidget);
      expect(find.text(failure), findsNothing);
      await app.press('Immich');
      await app.waitFor(find.text(failure));
      expect(transport.requests.last, _logoUri('immich'));
      await app.tap('Retour');
      await tester.pumpAndSettle();
      expect(app.input.controller.text, 'Sans logo');
      expect(_dialogText('Choisir un logo'), findsOneWidget);
      await app.tap('Créer');
      await app.waitFor(find.text('Source créée.'));
      await app.waitFor(find.text('Sans logo'));
      final sources = (await tester.runAsync(() => _customSources(app.store)))!;
      expect(
        sources.where((source) => source.name == 'Sans logo').single.logoId,
        isNull,
      );
      expect(
        sources.where((source) => source.name == 'Serveur retry').single.logoId,
        'dashboard-icons:sonarr',
      );
    },
    wrap: (child) => _withLogoAssets(child),
    dashboardIconsClient: retryTransport.client,
  );

  final creditsTransport = _FakeDashboardIcons()..imageGate = Completer<void>();
  _flowTest(
    'keeps credits current while a logo downloads, then hands off once',
    (app) async {
      final tester = app.tester;
      final transport = creditsTransport;

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await tester.pumpAndSettle();

      await app.tap('Créer une source');
      await app.enter('Mon serveur');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('sonarr');
      await app.waitFor(find.text('Sonarr'));
      expect(transport.requests, [_indexUri]);

      await app.press('Sonarr');
      await tester.pump();
      expect(find.text('Téléchargement du logo…'), findsOneWidget);
      for (var step = 0; step < 3; step++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      expect(transport.requests, [_indexUri, _logoUri('sonarr')]);

      await app.press('Crédits des logos');
      await app.waitFor(find.byType(SelectableText));
      final credits = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      expect(credits, contains('Dashboard Icons'));

      transport.imageGate!.complete();
      for (var frame = 0; frame < 60; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(SelectableText), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byType(SelectableText)).data,
        credits,
      );
      expect(find.text('Changer le logo'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        (await tester.runAsync(() => _customSources(app.store)))!,
        isEmpty,
      );

      await app.tap('Retour');
      await tester.pump();
      await app.waitFor(find.text('Changer le logo'));
      await tester.pumpAndSettle();
      await _expectRenderedMemoryLogo(tester, transport.imageBytes);
      expect(find.text('Changer le logo'), findsOneWidget);
      expect(find.text('Choisir un logo'), findsNothing);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(app.input.controller.text, 'Mon serveur');
      expect(
        (await tester.runAsync(() => _customSources(app.store)))!,
        isEmpty,
      );
    },
    wrap: (child) => _withLogoAssets(child),
    dashboardIconsClient: creditsTransport.client,
  );

  final idleTransport = _FakeDashboardIcons();
  _flowTest(
    'does not fetch logo images for blank or nonmatching queries',
    (app) async {
      final tester = app.tester;
      final transport = idleTransport;

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await tester.pumpAndSettle();
      await app.tap('Créer une source');
      await app.enter('Service sans logo');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await _pumpOnlineLogo(tester);
      expect(transport.requests, [_indexUri]);

      await app.enter('aucun-logo-zqv');
      await app.waitFor(find.text('Aucun logo trouvé.'));
      await _pumpOnlineLogo(tester);
      expect(transport.requests, [_indexUri]);

      await app.enter('');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await _pumpOnlineLogo(tester);
      expect(transport.requests, [_indexUri]);

      await app.tap('Retour');
      await tester.pumpAndSettle();
      await app.tap('Annuler');
    },
    wrap: (child) => _withLogoAssets(child),
    dashboardIconsClient: idleTransport.client,
  );

  final manyTransport = _FakeDashboardIcons.many(20);
  _flowTest(
    'starts offscreen logo previews only when they scroll into view',
    (app) async {
      final tester = app.tester;
      final transport = manyTransport;

      await app.tap('Réglages');
      await app.tap('Sources');
      await app.waitFor(find.text('Aucune source personnalisée.'));
      await tester.pumpAndSettle();
      await app.tap('Créer une source');
      await app.enter('Serveur distant');
      await app.tap('Choisir un logo');
      await app.waitFor(find.text('Saisissez un nom de service.'));
      await app.enter('serveur');
      await app.waitFor(find.text('Serveur 01'));

      expect(find.text('Serveur 20'), findsNothing);
      await _pumpOnlineLogo(tester);
      expect(find.text('Serveur 20'), findsNothing);
      expect(transport.requests, isNot(contains(_logoUri('serveur-20'))));
      final initialImages = transport.requests.where(
        (uri) => uri.path.endsWith('.png'),
      );
      expect(initialImages, isNotEmpty);
      expect(initialImages.length, lessThan(20));
      await _expectRowMemoryLogo(tester, 'Serveur 01', transport.imageBytes);

      final list = find.byType(CustomScrollView);
      expect(list, findsOneWidget);
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.text('Serveur 20'),
        240,
        scrollable: scrollable,
      );
      for (
        var frame = 0;
        frame < 180 && !transport.requests.contains(_logoUri('serveur-20'));
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)),
        );
      }
      expect(transport.requests, contains(_logoUri('serveur-20')));
      await _expectRowMemoryLogo(tester, 'Serveur 20', transport.imageBytes);

      await app.tap('Retour');
      await tester.pumpAndSettle();
      await app.tap('Annuler');
    },
    wrap: (child) => _withLogoAssets(child),
    dashboardIconsClient: manyTransport.client,
  );

  _flowTest(
    'saves a known monthly subscription due this month and reopens it',
    (app) async {
      final tester = app.tester;
      expect(find.text('Février 2027'), findsOneWidget);
      expect(find.text('0,00\u00a0€'), findsWidgets);

      await app.tap('Ajouter une dépense');
      await app.tap('Abonnement');
      await app.waitFor(find.text('Netflix'));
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
        'Mensuelle',
        'Date du premier prélèvement',
        '31 janvier 2027',
        'Échéance',
        '28 février 2027',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      // The cadence row and the separate series-action group both read
      // "Récurrence".
      expect(find.text('Récurrence'), findsNWidgets(2));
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
    expect(find.text('Mensualités'), findsNothing);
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
      'Annuelle',
      'Date du premier prélèvement',
      'Échéance',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Récurrence'), findsNWidgets(2));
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
        'Annuelle',
        'Date du paiement',
        '20 février 2027',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Récurrence'), findsNWidgets(2));
      expect(find.text('Échéance'), findsNothing);
      expect(find.text('Modifier'), findsNothing);
      expect(find.text(_deleteLabel), findsNothing);
    },
    initialNow: () => DateTime(2027, 2, 12),
  );

  _flowTest(
    'changes a recurring price, corrects a past due, and stops the series',
    (app) async {
      final tester = app.tester;
      expect(find.text('Février 2026'), findsOneWidget);
      await app.waitFor(find.text('Salle de sport'));
      await tester.pumpAndSettle();
      expect(find.text('12,00\u00a0€'), findsWidgets);

      await app.tap('Salle de sport');
      for (final label in [
        'Retour',
        'Abonnement',
        'Salle de sport',
        '10,00\u00a0€',
        'Source',
        'Studio',
        'Mensuelle',
        'Date du premier prélèvement',
        '10 janvier 2026',
        'Échéance',
        '10 février 2026',
        'Changer le montant',
        'Arrêter la récurrence',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Récurrence'), findsNWidgets(2));
      // The current due is today: its amount is not a historical correction.
      expect(find.text('Corriger ce montant'), findsNothing);

      await app.tap('Changer le montant');
      expect(find.text('Changer le montant'), findsOneWidget);
      expect(app.input.controller.text, isEmpty);
      expect(find.text('Date d’effet'), findsOneWidget);
      expect(find.text('10 février 2026'), findsOneWidget);
      expect(
        find.text(
          'Le montant s’applique à partir de cette date, '
          'jusqu’au prochain changement prévu.',
        ),
        findsOneWidget,
      );

      await app.tap('Date d’effet');
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.firstDate, DateTime(2026, 2, 10));
      expect(picker.initialDate, DateTime(2026, 2, 10));
      expect(picker.currentDate, DateTime(2026, 2, 10));
      expect(picker.lastDate, DateTime(9999, 12, 31));
      await app.tap('Annuler');

      await app.enter('12,00');
      await app.press('Enregistrer le montant');
      await app.waitFor(find.text('14,00\u00a0€'));
      await tester.pumpAndSettle();
      expect(find.text('Février 2026'), findsOneWidget);
      expect(find.text('12,00\u00a0€'), findsOneWidget);

      await app.stepMonth('Mois précédent');
      await app.waitFor(find.text('Janvier 2026'));
      await app.waitFor(find.text('Salle de sport'));
      await tester.pumpAndSettle();
      expect(find.text('10,00\u00a0€'), findsNWidgets(2));

      await app.tap('Salle de sport');
      expect(find.text('Corriger ce montant'), findsOneWidget);
      expect(find.text('Changer le montant'), findsOneWidget);
      expect(find.text('Arrêter la récurrence'), findsOneWidget);
      expect(
        find.widgetWithText(TextButton, 'Corriger ce montant'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextButton, 'Changer le montant'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Corriger ce montant')).dy,
        lessThan(tester.getTopLeft(find.text('Changer le montant')).dy),
      );

      await app.tap('Corriger ce montant');
      expect(find.text('Échéance'), findsOneWidget);
      expect(find.text('10 janvier 2026'), findsOneWidget);
      expect(app.input.controller.text, '10,00');
      expect(
        find.text('Seul le montant de cette échéance sera corrigé.'),
        findsOneWidget,
      );
      await app.systemBack();
      await tester.pumpAndSettle();
      expect(find.text('10,00\u00a0€'), findsOneWidget);
      expect(
        Focus.of(tester.element(find.text('Salle de sport'))).hasPrimaryFocus,
        isTrue,
      );

      await app.tap('Corriger ce montant');
      await app.enter('9,00');
      await app.press('Enregistrer la correction');
      final corrected = find.text('Montant corrigé.');
      await app.waitFor(corrected);
      await tester.pumpAndSettle();
      expect(find.text('9,00\u00a0€'), findsOneWidget);
      expect(
        tester.getSemantics(corrected).flagsCollection.isLiveRegion,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 3));
      expect(corrected, findsNothing);
      expect(
        Focus.of(tester.element(find.text('Salle de sport'))).hasPrimaryFocus,
        isTrue,
      );

      await app.systemBack();
      await app.waitFor(find.text('Janvier 2026'));
      await tester.pumpAndSettle();
      expect(find.text('9,00\u00a0€'), findsNWidgets(2));
      expect(find.text('Salle de sport'), findsOneWidget);
      expect(
        Focus.of(tester.element(find.text('Salle de sport'))).hasPrimaryFocus,
        isTrue,
      );

      final binding = tester.binding;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      app.now = DateTime(2026, 3, 10);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await app.waitFor(find.text('Janvier 2026'));
      await tester.pumpAndSettle();
      expect(find.text('9,00\u00a0€'), findsNWidgets(2));

      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Février 2026'));
      await app.waitFor(find.text('14,00\u00a0€'));
      await tester.pumpAndSettle();

      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Mars 2026'));
      await app.waitFor(find.text('42,00\u00a0€'));
      await tester.pumpAndSettle();

      await app.tap('Salle de sport');
      expect(find.text('Échéance'), findsOneWidget);
      expect(find.text('10 mars 2026'), findsOneWidget);
      expect(find.text('12,00\u00a0€'), findsOneWidget);
      expect(find.text('Corriger ce montant'), findsNothing);
      expect(find.text('Changer le montant'), findsOneWidget);
      expect(find.text('Arrêter la récurrence'), findsOneWidget);

      await app.tap('Arrêter la récurrence');
      expect(find.text('Date d’effet'), findsOneWidget);
      expect(find.text('10 mars 2026'), findsOneWidget);
      expect(
        find.text(
          'Les échéances à partir de cette date seront retirées. '
          'Les précédentes restent dans l’historique.',
        ),
        findsOneWidget,
      );
      await app.tap('Retour');
      await tester.pumpAndSettle();
      expect(find.text('Arrêter la récurrence'), findsOneWidget);
      expect(find.text('Fin de la récurrence'), findsNothing);

      await app.tap('Arrêter la récurrence');
      await app.execute('''
        CREATE TRIGGER reject_test_recurring_update
        BEFORE UPDATE ON recurring_charges
        BEGIN SELECT RAISE(ABORT, 'test rejection'); END
      ''');
      const saveError = 'Impossible d’enregistrer la modification.';
      await app.press('Confirmer l’arrêt');
      await app.waitFor(find.text(saveError));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text(saveError)).flagsCollection.isLiveRegion,
        isTrue,
      );
      expect(find.text('10 mars 2026'), findsOneWidget);
      expect(find.text('Confirmer l’arrêt'), findsOneWidget);
      expect(find.text('Arrêter la récurrence'), findsOneWidget);

      await app.execute('DROP TRIGGER reject_test_recurring_update');
      await app.press('Confirmer l’arrêt');
      await app.waitFor(find.text('Mars 2026'));
      await app.waitFor(find.text('Aucune ce mois-ci.'));
      await tester.pumpAndSettle();
      expect(find.text('Salle de sport'), findsNothing);
      expect(find.text('30,00\u00a0€'), findsWidgets);
      expect(find.text('Aucune ce mois-ci.'), findsOneWidget);

      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Avril 2026'));
      await app.waitFor(find.text('0,00\u00a0€'));
      await tester.pumpAndSettle();
      expect(find.text('Salle de sport'), findsNothing);
      expect(find.text('Aucune ce mois-ci.'), findsOneWidget);
      expect(find.text('Aucune précommande ce mois-ci.'), findsOneWidget);

      app.now = DateTime(2026, 2, 10);
      await app.relaunch();
      await app.waitFor(find.text('14,00\u00a0€'));
      await tester.pumpAndSettle();
      expect(find.text('Février 2026'), findsOneWidget);
      expect(find.text('Salle de sport'), findsOneWidget);

      await app.stepMonth('Mois précédent');
      await app.waitFor(find.text('Janvier 2026'));
      await app.waitFor(find.text('Salle de sport'));
      await tester.pumpAndSettle();
      expect(find.text('9,00\u00a0€'), findsNWidgets(2));

      await app.tap('Salle de sport');
      expect(find.text('Source'), findsOneWidget);
      expect(find.text('Studio'), findsOneWidget);
      expect(find.text('Échéance'), findsOneWidget);
      expect(find.text('Fin de la récurrence'), findsOneWidget);
      expect(find.text('10 mars 2026'), findsOneWidget);
      expect(find.text('9,00\u00a0€'), findsOneWidget);
      expect(find.text('10 janvier 2026'), findsNWidgets(2));
      expect(find.text('Corriger ce montant'), findsOneWidget);
      // The scheduled end still leaves the unposted February due eligible for
      // a price change, but the series can no longer be stopped again.
      expect(find.text('Changer le montant'), findsOneWidget);
      expect(find.text('Arrêter la récurrence'), findsNothing);
      await app.systemBack();
      await tester.pumpAndSettle();

      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Février 2026'));
      await app.waitFor(find.text('14,00\u00a0€'));
      await app.stepMonth('Mois suivant');
      await app.waitFor(find.text('Mars 2026'));
      await app.waitFor(find.text('Aucune ce mois-ci.'));
      await tester.pumpAndSettle();
      expect(find.text('Salle de sport'), findsNothing);
      expect(find.text('30,00\u00a0€'), findsWidgets);
    },
    initialNow: () => DateTime(2026, 2, 10),
    seed: _seedRecurringHistory,
  );

  _flowTest(
    'clamps a stale effective date and keeps the action draft on errors',
    (app) async {
      final tester = app.tester;
      await app.tap('Salle de sport');
      await app.tap('Changer le montant');
      expect(find.text('10 février 2026'), findsOneWidget);

      app.now = DateTime(2026, 3, 20);
      await app.tap('Date d’effet');
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.firstDate, DateTime(2026, 3, 20));
      expect(picker.initialDate, DateTime(2026, 3, 20));
      expect(picker.currentDate, DateTime(2026, 3, 20));
      await app.tap('Annuler');
      expect(find.text('10 février 2026'), findsOneWidget);

      await app.press('Enregistrer le montant');
      await tester.pumpAndSettle();
      expect(find.text('Choisissez une date d’effet valide.'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.text('Choisissez une date d’effet valide.'))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      await app.tap('Retour');
      await tester.pumpAndSettle();
      expect(find.text('Échéance'), findsOneWidget);
      expect(find.text('10 février 2026'), findsOneWidget);
    },
    initialNow: () => DateTime(2026, 2, 10),
    seed: _seedRecurringHistory,
  );

  _flowTest(
    'enables correction when the day rolls over while detail stays open',
    (app) async {
      final tester = app.tester;
      await app.tap('Salle de sport');
      expect(find.text('Échéance'), findsOneWidget);
      expect(find.text('10 février 2026'), findsOneWidget);
      expect(find.text('Corriger ce montant'), findsNothing);
      expect(find.text('Changer le montant'), findsOneWidget);

      app.now = DateTime(2026, 2, 11);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();

      expect(find.text('Corriger ce montant'), findsOneWidget);
      expect(find.text('10 février 2026'), findsOneWidget);
      expect(find.text('Changer le montant'), findsOneWidget);
      expect(find.text('Arrêter la récurrence'), findsOneWidget);
      expect(
        Focus.of(tester.element(find.text('Salle de sport'))).hasPrimaryFocus,
        isTrue,
      );
    },
    initialNow: () => DateTime(2026, 2, 10, 23, 59, 50),
    seed: _seedRecurringHistory,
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

    await app.waitFor(find.text('Spotify'));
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
      await app.waitFor(find.text('Netflix'));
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
        await app.waitFor(find.text('Netflix'));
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

  _flowTest('applies, follows, and remembers the Shelf theme across routes', (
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
      expect(_settingsFocused(tester), isTrue);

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

    await tester.tap(_themeChoice(ThemeMode.system));
    await tester.pumpAndSettle();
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
      expect(Focus.of(tester.element(sombre)).hasPrimaryFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(_checkedState(tester, 'Sombre'), CheckedState.isTrue);
      expect(_checkedState(tester, 'Système'), CheckedState.isFalse);
      expect(Focus.of(tester.element(sombre)).hasPrimaryFocus, isTrue);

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
      Focus.of(tester.element(find.text('Droite'))).hasPrimaryFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(
      Focus.of(tester.element(find.text(_withPreordersLabel))).hasPrimaryFocus,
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

CheckedState _checkedState(WidgetTester tester, String label) => tester
    .getSemantics(
      find.descendant(
        of: find.byType(RawRadio<ThemeMode>),
        matching: find.text(label),
      ),
    )
    .flagsCollection
    .isChecked;

Finder _languageChoice(AppLanguage language) => find.byWidgetPredicate(
  (widget) => widget is RawRadio<AppLanguage> && widget.value == language,
);

bool _languageGroupFocused(WidgetTester tester) => tester
    .widgetList<RawRadio<AppLanguage>>(find.byType(RawRadio<AppLanguage>))
    .any((radio) => radio.focusNode.hasPrimaryFocus);

void _expectLanguage(WidgetTester tester, AppLanguage language) {
  final label = find.descendant(
    of: _languageChoice(language),
    matching: find.byType(Text),
  );
  expect(
    tester.getSemantics(label).flagsCollection.isChecked,
    CheckedState.isTrue,
  );
}

Future<void> _selectLanguage(_Flow app, AppLanguage language) async {
  final radio = _languageChoice(language);
  await app.tester.ensureVisible(radio);
  await app.tester.tap(radio);
  await app.tester.pump();
  await app.waitFor(radio.hitTestable());
  await app.tester.pumpAndSettle();
  _expectLanguage(app.tester, language);
  expect(await app.tester.runAsync(app.store.readLanguage), language);
}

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

Future<void> _seedRecurringHistory(PaymentStore store) async {
  final studio = await store.createSource('Studio');
  await store.addRecurringCharge(
    kind: RecurringKind.subscription,
    name: 'Salle de sport',
    amountCents: 1000,
    cadence: RecurrenceCadence.monthly,
    firstChargeOn: DateTime(2026, 1, 10),
    source: studio,
  );
  await store.addPayment(
    name: 'Café',
    amountCents: 200,
    date: DateTime(2026, 2, 12),
  );
  await store.addPayment(
    name: 'Vinyle',
    amountCents: 3000,
    date: DateTime(2026, 3, 15),
    isPreorder: true,
  );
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

enum _CatalogMode { real, missing, malformed }

class _LogoAssets extends AssetBundle {
  _LogoAssets({this.mode = _CatalogMode.real});

  static const String _catalog = 'assets/source_logos/catalog.json';
  static const String _root = 'assets/source_logos/';

  final _CatalogMode mode;

  String _catalogText() => switch (mode) {
    _CatalogMode.real => utf8.decode(_read(_catalog)),
    _CatalogMode.malformed => '{"entries": []}',
    _CatalogMode.missing => throw FlutterError('Missing logo catalog.'),
  };

  @override
  Future<ByteData> load(String key) async {
    if (key == _catalog) {
      return ByteData.sublistView(
        Uint8List.fromList(utf8.encode(_catalogText())),
      );
    }
    if (!key.startsWith(_root)) return rootBundle.load(key);
    return ByteData.sublistView(_read(key));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key == _catalog) return _catalogText();
    if (!key.startsWith(_root)) return rootBundle.loadString(key, cache: cache);
    return utf8.decode(_read(key));
  }

  Uint8List _read(String key) =>
      File('${Directory.current.path}/$key').readAsBytesSync();
}

Widget _withLogoAssets(Widget child, {_CatalogMode mode = _CatalogMode.real}) =>
    DefaultAssetBundle(
      bundle: _LogoAssets(mode: mode),
      child: child,
    );

const _dashboardRoot =
    'https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons';
final _indexUri = Uri.parse('$_dashboardRoot/metadata.json');

Uri _logoUri(String slug) => Uri.parse('$_dashboardRoot/png/$slug.png');

class _FakeDashboardIcons {
  _FakeDashboardIcons({Map<String, Map<String, Object?>>? rows})
    : _rows = rows ?? _defaultRows,
      metadata = Uint8List.fromList(
        utf8.encode(jsonEncode(rows ?? _defaultRows)),
      );

  factory _FakeDashboardIcons.many(int count) => _FakeDashboardIcons(
    rows: {
      for (var index = 1; index <= count; index++)
        'serveur-${index.toString().padLeft(2, '0')}': {
          'name': 'Serveur ${index.toString().padLeft(2, '0')}',
        },
    },
  );

  static const _defaultRows = <String, Map<String, Object?>>{
    'sonarr': {
      'aliases': ['TV Manager'],
    },
    'immich': {
      'aliases': ['Photos'],
    },
  };

  final Map<String, Map<String, Object?>> _rows;
  final Uint8List metadata;
  final List<Uri> requests = [];
  bool failImages = false;
  int imageFailures = 0;
  Completer<void>? imageGate;

  Uint8List get imageBytes =>
      File('${Directory.current.path}/assets/source_logos/jellyfin-mark.png')
          .readAsBytesSync();

  DashboardIconsClient get client => DashboardIconsClient(fetch: _fetch);

  Future<Uint8List> _fetch(Uri uri, int limit) async {
    requests.add(uri);
    if (uri == _indexUri) return metadata;
    for (final slug in _rows.keys) {
      if (uri != _logoUri(slug)) continue;
      if (failImages || imageFailures > 0) {
        if (imageFailures > 0) imageFailures--;
        throw Exception('Dashboard Icons offline.');
      }
      await imageGate?.future;
      return imageBytes;
    }
    throw StateError('Unexpected Dashboard Icons request: $uri');
  }
}

Finder _memoryLogo(Uint8List bytes) => find.byWidgetPredicate((widget) {
  if (widget is! Image) return false;
  final provider = widget.image;
  final inner = provider is ResizeImage ? provider.imageProvider : provider;
  return inner is MemoryImage && _sameBytes(inner.bytes, bytes);
});

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index++) {
    if (a[index] != b[index]) return false;
  }
  return true;
}

Future<void> _expectRenderedMemoryLogo(
  WidgetTester tester,
  Uint8List bytes, {
  int count = 1,
}) async {
  final previews = _memoryLogo(bytes);
  expect(previews, findsNWidgets(count));
  if (count == 0) return;
  for (var attempt = 0; attempt < 100; attempt++) {
    final rawImages = tester
        .widgetList<RawImage>(
          find.descendant(of: previews, matching: find.byType(RawImage)),
        )
        .toList();
    if (rawImages.length == count &&
        rawImages.every((image) => image.image != null)) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  fail('Online logo preview never decoded.');
}

Future<void> _expectRowMemoryLogo(
  WidgetTester tester,
  String label,
  Uint8List bytes,
) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    final choice = find.ancestor(
      of: find.text(label),
      matching: find.byType(PaymentChoice),
    );
    final image = find.descendant(of: choice, matching: _memoryLogo(bytes));
    if (image.evaluate().length == 1) {
      final rawImages = tester
          .widgetList<RawImage>(
            find.descendant(of: image, matching: find.byType(RawImage)),
          )
          .toList();
      if (rawImages.length == 1 && rawImages.single.image != null) return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  fail('Row preview $label never decoded.');
}

Future<void> _pumpOnlineLogo(WidgetTester tester) async {
  for (var frame = 0; frame < 24; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
  }
}

/// Custom rows for assertions scoped to the user-created sources.
Future<List<ExpenseSource>> _customSources(PaymentStore store) async => [
  for (final source in await store.listSources())
    if (!source.isBuiltIn) source,
];

Future<ExpenseSource> _sourceNamed(_Flow app, String name) async {
  final sources = (await app.tester.runAsync(() => app.store.listSources()))!;
  return sources.singleWhere((source) => source.name == name);
}

Finder _sourceRow(ExpenseSource source) => find.byKey(ValueKey<int>(source.id));

/// Pins or unpins [name] through its management star and waits for the reload.
Future<void> _toggleFavorite(_Flow app, String name) async {
  final source = await _sourceNamed(app, name);
  final star = find.descendant(
    of: _sourceRow(source),
    matching: find.byIcon(source.isFavorite ? Icons.star : Icons.star_border),
  );
  await app.tester.ensureVisible(star);
  await app.tester.tap(star);
  await app.waitFor(
    find.text(
      source.isFavorite
          ? 'Source retirée des favoris.'
          : 'Source ajoutée aux favoris.',
    ),
  );
  await app.waitFor(find.text(name));
  await app.tester.pumpAndSettle();
}

void _flowTest(
  String description,
  Future<void> Function(_Flow app) body, {
  Brightness brightness = Brightness.light,
  List<Locale> locales = const [Locale('fr', 'FR')],
  String expectedSection = 'Dépenses',
  DateTime Function()? initialNow,
  Future<void> Function(PaymentStore)? seed,
  Widget Function(Widget child)? wrap,
  DashboardIconsClient? dashboardIconsClient,
}) {
  testWidgets(description, (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    tester.platformDispatcher.localesTestValue = locales;
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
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
      final flow = _Flow(
        tester,
        directory,
        path,
        initialNow?.call() ?? DateTime(2026, 12, 12),
        wrap: wrap,
        dashboardIconsClient: dashboardIconsClient,
      );
      flow.store = await PaymentStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: path,
        now: () => flow.now,
      );
      await seed?.call(flow.store);
      return flow;
    }))!;
    try {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.launch(expectedSection: expectedSection);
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
  _Flow(
    this.tester,
    this.directory,
    this.path,
    this.now, {
    this.wrap,
    this.dashboardIconsClient,
  });

  final WidgetTester tester;
  final Directory directory;
  final String path;
  late PaymentStore store;
  DateTime now;
  final Widget Function(Widget child)? wrap;
  DashboardIconsClient? dashboardIconsClient;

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

  Future<void> launch({String expectedSection = 'Dépenses'}) async {
    final root = MainApp(
      openStore: () async => store,
      now: () => now,
      dashboardIconsClient: dashboardIconsClient,
    );
    await tester.pumpWidget(wrap?.call(root) ?? root);
    await waitFor(find.text(expectedSection));
    await tester.pumpAndSettle();
  }

  Future<void> relaunch({String expectedSection = 'Dépenses'}) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    store = (await tester.runAsync(
      () => PaymentStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: path,
        now: () => now,
      ),
    ))!;
    await launch(expectedSection: expectedSection);
  }

  Future<void> waitFor(Finder finder) async {
    for (var frame = 0; frame < 60 && finder.evaluate().isEmpty; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      // Allow real SQLite/file work to advance without settling a loading spinner.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(finder, findsOneWidget);
  }

  Future<void> waitForGone(Finder finder) async {
    for (var frame = 0; frame < 60 && finder.evaluate().isNotEmpty; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
    expect(finder, findsNothing);
  }

  Future<void> tap(String label) async {
    await press(label);
    await tester.pumpAndSettle();
  }

  Future<void> stepMonth(String label) async {
    final finder = _monthStepButton(label);
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> press(String label) async {
    final finder = switch (label) {
      'Ajouter une dépense' => _addButton,
      'Réglages' => _settingsButton,
      'Settings' || 'Add an expense' => find.bySemanticsLabel(label),
      'Plafond du mois' || 'Limit for this month' => find.bySemanticsLabel(
        RegExp(RegExp.escape(label)),
      ),
      _ => find.text(label),
    };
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

  Future<void> startInstallments() async {
    await _paymentPattern('Casque', '100,00');
    await tap('Mensualités');
  }

  Future<void> recap(String name, String amount) async {
    await _paymentPattern(name, amount);
    await tap('Une seule fois');
  }

  Future<void> _paymentPattern(String name, String amount) async {
    await tap('Ajouter une dépense');
    await tap('Paiement');
    await enter(name);
    await tap('Suivant');
    await enter(amount);
    await tap('Suivant');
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
      expect(tester.getSize(action).height, greaterThanOrEqualTo(52));
      expect(tester.getRect(action).bottom, lessThanOrEqualTo(safeBottom));
    }
    expect(
      tester.getRect(_deleteDialogAction('Annuler')).bottom,
      lessThan(tester.getRect(_deleteDialogAction(_deleteLabel)).top),
    );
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
    expect(
      find.bySemanticsLabel(RegExp('Total du mois en cours')),
      findsOneWidget,
    );
    expect(find.text(amount).hitTestable(), findsWidgets);
    expect(_addButton.hitTestable(), findsOneWidget);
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
