part of 'payment_flow_test.dart';

void _localizedLayoutTests() {
  final name = 'Collection' * 12;
  for (final english in [false, true]) {
    final locale = english
        ? const Locale('en', 'US')
        : const Locale('fr', 'CA');
    final total = english
        ? '€184,467,440,737,095,516.14'
        : '184\u202f467\u202f440\u202f737\u202f095\u202f516,14\u00a0€';
    final day = english
        ? '12 December 2026 · Payment · $name · €92,233,720,368,547,758.07'
        : '12 décembre 2026 · Paiement · $name · 92\u202f233\u202f720\u202f368\u202f547\u202f758,07\u00a0€';
    for (final brightness in Brightness.values) {
      for (final size in const [Size(320, 640), Size(390, 844)]) {
        _flowTest(
          'keeps totals, days and preferences accessible in $locale at $size in ${brightness.name}',
          (app) async {
            final tester = app.tester;
            tester.view.physicalSize = size;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            await tester.pumpAndSettle();

            void expectTarget(Finder finder) {
              final rect = tester.getRect(finder);
              expect(rect.height, greaterThanOrEqualTo(44));
              expect(rect.width, greaterThanOrEqualTo(44));
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(size.width));
            }

            expect(
              Theme.of(tester.element(find.text(total))).brightness,
              brightness,
            );
            expect(
              find.bySemanticsLabel(
                english
                    ? 'Monthly total · Current month'
                    : 'Total du mois en cours',
              ),
              findsOneWidget,
            );
            expect(find.bySemanticsLabel(total), findsOneWidget);
            expect(
              tester.getSize(find.text(total)).width,
              lessThanOrEqualTo(size.width - (size.width == 320 ? 32 : 40)),
            );
            expect(tester.getSize(find.text(name)).height, greaterThan(80));
            // Calendar columns can narrow, but retain the full touch height.
            expect(
              tester.getSize(find.bySemanticsLabel(day)).height,
              greaterThanOrEqualTo(44),
            );
            final settings = find.bySemanticsLabel(
              english ? 'Settings' : 'Réglages',
            );
            expectTarget(settings);
            expectTarget(
              find.bySemanticsLabel(
                english ? 'Previous month' : 'Mois précédent',
              ),
            );
            expectTarget(
              find.bySemanticsLabel(english ? 'Next month' : 'Mois suivant'),
            );
            expectTarget(
              find.bySemanticsLabel(
                english ? 'Add an expense' : 'Ajouter une dépense',
              ),
            );
            await tester.ensureVisible(settings);
            await tester.tap(settings);
            await tester.pumpAndSettle();

            final groups = [
              (
                english ? 'Theme' : 'Thème',
                ThemeMode.values.map(_themeChoice).toList(),
              ),
              (
                english ? 'Language' : 'Langue',
                AppLanguage.values.map(_languageChoice).toList(),
              ),
            ];
            for (final (label, choices) in groups) {
              await tester.ensureVisible(choices.first);
              await tester.pumpAndSettle();
              expect(find.bySemanticsLabel(label), findsOneWidget);
              for (final choice in choices) {
                await tester.ensureVisible(choice);
                await tester.pumpAndSettle();
                expectTarget(choice);
                expect(choice.hitTestable(), findsOneWidget);
              }
              final rects = choices.map(tester.getRect).toList();
              for (var i = 1; i < rects.length; i++) {
                expect(rects[i].top, greaterThanOrEqualTo(rects[i - 1].bottom));
              }
            }
            tester.platformDispatcher.textScaleFactorTestValue = 1;
            await tester.pumpAndSettle();
            for (final (_, choices) in groups) {
              final first = tester.getRect(choices.first);
              for (final (index, choice) in choices.indexed) {
                expectTarget(choice);
                final rect = tester.getRect(choice);
                // Labels may wrap to different heights within the same row.
                expect(rect.center.dy, closeTo(first.center.dy, .01));
                expect(
                  rect.left,
                  closeTo(first.left + index * first.width, .01),
                );
                expect(rect.width, closeTo(first.width, .01));
              }
            }
            expect(tester.takeException(), isNull);
          },
          locales: [locale],
          expectedSection: english ? 'Expenses' : 'Dépenses',
          brightness: brightness,
          seed: (store) async {
            for (final (day, title) in [(12, name), (13, 'Ticket')]) {
              await store.addPayment(
                name: title,
                amountCents: 9223372036854775807,
                date: DateTime(2026, 12, day),
              );
            }
          },
        );
      }
    }
  }
}
