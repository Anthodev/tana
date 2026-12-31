part of 'payment_flow_test.dart';

void _localizedLayoutTests() {
  final name = 'Collection' * 12;
  for (final english in [false, true]) {
    final locale = english
        ? const Locale('en', 'US')
        : const Locale('fr', 'CA');
    // Labels in the locale the app starts in.
    final start = (
      totalDisplay: english ? 'Total display' : 'Affichage du total',
      withPreorders: english ? 'With preorders' : 'Avec précommandes',
      withoutPreorders: english ? 'Without preorders' : 'Sans précommandes',
      splitByDate: english ? 'To date and upcoming' : 'À ce jour et à venir',
      splitRuleHelp: english
          ? 'To change this setting, first choose a total with or '
                'without preorders.'
          : 'Pour changer cette règle, choisissez d’abord le total '
                'avec ou sans précommandes.',
      includeHelp: english
          ? 'Preorders still appear under “To receive”.'
          : 'Les précommandes restent visibles dans « À recevoir ».',
      toDate: english ? 'To date' : 'À ce jour',
      upcoming: english ? 'Upcoming' : 'À venir',
      included: english
          ? 'This month’s preorders are included.'
          : 'Précommandes du mois incluses.',
      excluded: english
          ? 'This month’s preorders are excluded.'
          : 'Précommandes du mois exclues.',
      currentMonth: english ? 'Current month' : 'Mois en cours',
      currentTotal: english
          ? 'Monthly total · Current month'
          : 'Total du mois en cours',
      monthlyTotal: english ? 'Monthly total' : 'Total du mois',
      dailyAmount: english
          ? '€92,233,720,368,547,758.07'
          : '92\u202f233\u202f720\u202f368\u202f547\u202f758,07\u00a0€',
      zeroAmount: english ? '€0.00' : '0,00\u00a0€',
      previousMonth: english ? 'Previous month' : 'Mois précédent',
      nextMonth: english ? 'Next month' : 'Mois suivant',
    );
    // The same strings once the language is switched in Settings.
    final other = (
      totalDisplay: english ? 'Affichage du total' : 'Total display',
      withPreorders: english ? 'Avec précommandes' : 'With preorders',
      withoutPreorders: english ? 'Sans précommandes' : 'Without preorders',
      splitByDate: english ? 'À ce jour et à venir' : 'To date and upcoming',
      splitRuleHelp: english
          ? 'Pour changer cette règle, choisissez d’abord le total '
                'avec ou sans précommandes.'
          : 'To change this setting, first choose a total with or '
                'without preorders.',
      toDate: english ? 'À ce jour' : 'To date',
      upcoming: english ? 'À venir' : 'Upcoming',
      included: english
          ? 'Précommandes du mois incluses.'
          : 'This month’s preorders are included.',
      currentMonth: english ? 'Mois en cours' : 'Current month',
      currentTotal: english
          ? 'Total du mois en cours'
          : 'Monthly total · Current month',
      monthlyTotal: english ? 'Total du mois' : 'Monthly total',
      dailyAmount: english
          ? '92\u202f233\u202f720\u202f368\u202f547\u202f758,07\u00a0€'
          : '€92,233,720,368,547,758.07',
      previousMonth: english ? 'Mois précédent' : 'Previous month',
      nextMonth: english ? 'Mois suivant' : 'Next month',
    );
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

            void expectWithinWidth(Finder finder) {
              final rect = tester.getRect(finder);
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(size.width));
              expect(rect.width, greaterThan(0));
            }

            Finder totalRadio(String label) => find.ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate((widget) => widget is RawRadio),
            );

            CheckedState totalChecked(String label) => tester
                .getSemantics(
                  find.descendant(
                    of: totalRadio(label),
                    matching: find.text(label),
                  ),
                )
                .flagsCollection
                .isChecked;

            Future<void> waitForTotalChecked(String label) async {
              for (var frame = 0; frame < 180; frame++) {
                if (find.text(label).evaluate().isNotEmpty) {
                  try {
                    if (totalChecked(label) == CheckedState.isTrue) return;
                  } catch (_) {
                    // The radio may not be built or laid out yet.
                  }
                }
                await tester.runAsync(
                  () => Future<void>.delayed(Duration.zero),
                );
                await tester.pump(const Duration(milliseconds: 16));
              }
              fail('The "$label" total choice did not become checked.');
            }

            Future<void> expectTotalGroup(
              String groupLabel,
              List<String> labels,
              String checkedLabel,
            ) async {
              await tester.ensureVisible(find.text(groupLabel));
              await tester.pumpAndSettle();
              expect(find.bySemanticsLabel(groupLabel), findsOneWidget);
              for (final label in labels) {
                final radio = totalRadio(label);
                await tester.ensureVisible(radio);
                await tester.pumpAndSettle();
                expect(find.text(label), findsOneWidget);
                expect(
                  tester.widget<Text>(find.text(label)).overflow,
                  isNot(TextOverflow.ellipsis),
                );
                expectTarget(radio);
                expect(radio.hitTestable(), findsOneWidget);
                expect(
                  totalChecked(label),
                  label == checkedLabel
                      ? CheckedState.isTrue
                      : CheckedState.isFalse,
                );
              }
              // Compare all positions at the same scroll offset.
              final rects = [
                for (final label in labels) tester.getRect(totalRadio(label)),
              ];
              for (var i = 1; i < rects.length; i++) {
                expect(
                  rects[i].top,
                  greaterThanOrEqualTo(rects[i - 1].bottom - .01),
                );
              }
              expect(tester.takeException(), isNull);
            }

            void expectSplitSummary({
              required String toDate,
              required String upcoming,
              required String amount,
              required bool current,
              required String currentMonth,
              required String monthlyTotal,
              required String currentTotal,
              required String included,
              required String grandTotal,
            }) {
              expect(find.text(toDate), findsOneWidget);
              expect(find.text(upcoming), findsOneWidget);
              // No grand total is shown or announced in split mode.
              expect(find.text(grandTotal), findsNothing);
              expect(find.text(monthlyTotal), findsNothing);
              expect(find.bySemanticsLabel(currentTotal), findsNothing);
              expect(find.text(included), findsOneWidget);
              expectWithinWidth(find.text(included));

              for (final label in [toDate, upcoming]) {
                // Nearest MergeSemantics is the row itself; the summary
                // button adds another one above both rows.
                final row = find
                    .ancestor(
                      of: find.text(label),
                      matching: find.byType(MergeSemantics),
                    )
                    .first;
                expect(row, findsOneWidget);
                // The full amount is present in this row alone.
                final amountFinder = find.descendant(
                  of: row,
                  matching: find.text(amount),
                );
                expect(amountFinder, findsOneWidget);
                expectWithinWidth(amountFinder);
                expectWithinWidth(find.text(label));
              }
              // One summary button reads both pairs together, in order.
              final label = tester
                  .getSemantics(
                    find.bySemanticsLabel(RegExp(RegExp.escape(toDate))),
                  )
                  .getSemanticsData()
                  .label;
              final todayIndex = label.indexOf(toDate);
              final upcomingIndex = label.indexOf(upcoming);
              expect(todayIndex, greaterThanOrEqualTo(0));
              expect(upcomingIndex, greaterThan(todayIndex));
              expect(label.indexOf(amount), greaterThan(todayIndex));
              expect(label.indexOf(amount), lessThan(upcomingIndex));
              if (current) {
                expect(
                  label.indexOf(currentMonth),
                  allOf(greaterThan(todayIndex), lessThan(upcomingIndex)),
                );
              } else {
                expect(label, isNot(contains(currentMonth)));
              }
              // Visual order matches: today first, upcoming second.
              final first = tester.getRect(find.text(toDate));
              final second = tester.getRect(find.text(upcoming));
              expect(second.top, greaterThanOrEqualTo(first.bottom - .01));
              expect(tester.takeException(), isNull);
            }

            expect(
              Theme.of(tester.element(find.text(total))).brightness,
              brightness,
            );
            expect(
              find.bySemanticsLabel(
                RegExp(
                  RegExp.escape(
                    english
                        ? 'Monthly total · Current month'
                        : 'Total du mois en cours',
                  ),
                ),
              ),
              findsOneWidget,
            );
            expect(
              find.bySemanticsLabel(RegExp(RegExp.escape(total))),
              findsOneWidget,
            );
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

            // Total display at double text size: three stacked radios,
            // the default (with preorders) checked, no split note yet.
            final totalLabels = [
              start.withPreorders,
              start.withoutPreorders,
              start.splitByDate,
            ];
            await tester.ensureVisible(find.text(start.includeHelp));
            await tester.pumpAndSettle();
            expect(find.text(start.includeHelp), findsOneWidget);
            expectWithinWidth(find.text(start.includeHelp));
            await expectTotalGroup(
              start.totalDisplay,
              totalLabels,
              start.withPreorders,
            );
            expect(find.text(start.included), findsNothing);
            expect(find.text(start.splitRuleHelp), findsNothing);

            final splitRadio = totalRadio(start.splitByDate);
            await tester.ensureVisible(splitRadio);
            await tester.tap(splitRadio);
            await waitForTotalChecked(start.splitByDate);
            await tester.pumpAndSettle();
            expect(totalChecked(start.withPreorders), CheckedState.isFalse);
            expect(totalChecked(start.withoutPreorders), CheckedState.isFalse);

            // In split mode the kept rule and its help appear below.
            await tester.ensureVisible(find.text(start.included));
            await tester.pumpAndSettle();
            expect(find.text(start.included), findsOneWidget);
            expectWithinWidth(find.text(start.included));
            expect(
              tester
                  .getSemantics(find.text(start.included))
                  .flagsCollection
                  .isLiveRegion,
              isTrue,
            );
            await tester.ensureVisible(find.text(start.splitRuleHelp));
            await tester.pumpAndSettle();
            expect(find.text(start.splitRuleHelp), findsOneWidget);
            expectWithinWidth(find.text(start.splitRuleHelp));
            expect(tester.takeException(), isNull);

            await app.systemBack();
            await tester.pumpAndSettle();

            // Split home at double text size: 12 and 13 December are huge.
            expectSplitSummary(
              toDate: start.toDate,
              upcoming: start.upcoming,
              amount: start.dailyAmount,
              current: true,
              currentMonth: start.currentMonth,
              monthlyTotal: start.monthlyTotal,
              currentTotal: start.currentTotal,
              included: start.included,
              grandTotal: total,
            );

            // An empty month still shows both rows, with zero amounts
            // and no current-month marker.
            final previous = find.bySemanticsLabel(start.previousMonth);
            await tester.ensureVisible(previous);
            await tester.tap(previous);
            await tester.pumpAndSettle();
            expectSplitSummary(
              toDate: start.toDate,
              upcoming: start.upcoming,
              amount: start.zeroAmount,
              current: false,
              currentMonth: start.currentMonth,
              monthlyTotal: start.monthlyTotal,
              currentTotal: start.currentTotal,
              included: start.included,
              grandTotal: total,
            );
            final next = find.bySemanticsLabel(start.nextMonth);
            await tester.ensureVisible(next);
            await tester.tap(next);
            await tester.pumpAndSettle();
            expectSplitSummary(
              toDate: start.toDate,
              upcoming: start.upcoming,
              amount: start.dailyAmount,
              current: true,
              currentMonth: start.currentMonth,
              monthlyTotal: start.monthlyTotal,
              currentTotal: start.currentTotal,
              included: start.included,
              grandTotal: total,
            );

            // Split home at single text size keeps the same order.
            tester.platformDispatcher.textScaleFactorTestValue = 1;
            await tester.pumpAndSettle();
            expectSplitSummary(
              toDate: start.toDate,
              upcoming: start.upcoming,
              amount: start.dailyAmount,
              current: true,
              currentMonth: start.currentMonth,
              monthlyTotal: start.monthlyTotal,
              currentTotal: start.currentTotal,
              included: start.included,
              grandTotal: total,
            );

            // Back in Settings at single size, theme and language are
            // one row again, while the total choices stay stacked.
            await tester.ensureVisible(settings);
            await tester.tap(settings);
            await tester.pumpAndSettle();
            for (final (_, choices) in groups) {
              await tester.ensureVisible(choices.first);
              await tester.pumpAndSettle();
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
            final otherLabels = [
              other.withPreorders,
              other.withoutPreorders,
              other.splitByDate,
            ];
            await expectTotalGroup(
              start.totalDisplay,
              totalLabels,
              start.splitByDate,
            );
            expect(tester.takeException(), isNull);

            // Switching language translates the mode and its note.
            await _selectLanguage(
              app,
              english ? AppLanguage.fr : AppLanguage.en,
            );
            await tester.pumpAndSettle();
            await expectTotalGroup(
              other.totalDisplay,
              otherLabels,
              other.splitByDate,
            );
            await tester.ensureVisible(find.text(other.included));
            await tester.pumpAndSettle();
            expect(find.text(other.included), findsOneWidget);
            expectWithinWidth(find.text(other.included));
            await tester.ensureVisible(find.text(other.splitRuleHelp));
            await tester.pumpAndSettle();
            expect(find.text(other.splitRuleHelp), findsOneWidget);
            expectWithinWidth(find.text(other.splitRuleHelp));
            expect(tester.takeException(), isNull);

            // The translated choices stay stacked at double text size.
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            await tester.pumpAndSettle();
            await expectTotalGroup(
              other.totalDisplay,
              otherLabels,
              other.splitByDate,
            );

            await app.systemBack();
            await tester.pumpAndSettle();
            expectSplitSummary(
              toDate: other.toDate,
              upcoming: other.upcoming,
              amount: other.dailyAmount,
              current: true,
              currentMonth: other.currentMonth,
              monthlyTotal: other.monthlyTotal,
              currentTotal: other.currentTotal,
              included: other.included,
              grandTotal: english
                  ? '184\u202f467\u202f440\u202f737\u202f095\u202f516,14\u00a0€'
                  : '€184,467,440,737,095,516.14',
            );

            tester.platformDispatcher.textScaleFactorTestValue = 1;
            await tester.pumpAndSettle();
            expectSplitSummary(
              toDate: other.toDate,
              upcoming: other.upcoming,
              amount: other.dailyAmount,
              current: true,
              currentMonth: other.currentMonth,
              monthlyTotal: other.monthlyTotal,
              currentTotal: other.currentTotal,
              included: other.included,
              grandTotal: english
                  ? '184\u202f467\u202f440\u202f737\u202f095\u202f516,14\u00a0€'
                  : '€184,467,440,737,095,516.14',
            );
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
