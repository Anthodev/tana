import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tana/payments/expense_icon.dart';
import 'package:tana/payments/expense_source.dart';
import 'package:tana/payments/installment.dart';
import 'package:tana/payments/payment.dart';
import 'package:tana/payments/payment_store.dart';
import 'package:tana/payments/recurrence.dart';
import 'package:tana/payments/source_logo_catalog.dart';

class _Store extends Fake implements PaymentStore {
  int reads = 0;
  int logoReads = 0;
  final catalog = Completer<List<ExpenseSource>>();

  @override
  Future<List<ExpenseSource>> listSources() {
    reads++;
    return catalog.future;
  }

  @override
  Future<Uint8List?> loadSourceLogo(String logoId) async {
    logoReads++;
    throw StateError('unavailable');
  }
}

void main() {
  final date = DateTime.utc(2026, 12, 12);
  Payment payment(int? sourceId, {bool preorder = false}) => Payment(
    id: 1,
    name: 'Netflix',
    sourceName: 'Ancien nom',
    sourceId: sourceId,
    isPreorder: preorder,
    date: date,
    amountCents: 500,
  );
  final subscription = RecurringOccurrence(
    charge: RecurringCharge(
      id: 2,
      kind: RecurringKind.subscription,
      name: 'Série',
      amountCents: 500,
      cadence: RecurrenceCadence.monthly,
      firstChargeOn: date,
      sourceId: 7,
    ),
    amountCents: 500,
    date: date,
    sourceName: 'Ancien nom',
  );
  final schedule = InstallmentSchedule(
    totalCents: 10000,
    count: 3,
    firstPaymentOn: date,
  );
  InstallmentOccurrence installment(int? sourceId) => InstallmentOccurrence(
    purchase: InstallmentPurchase(
      id: 3,
      name: 'Casque',
      schedule: schedule,
      sourceId: sourceId,
      sourceName: 'Ancien nom',
    ),
    due: schedule.dueAt(1),
  );
  Widget icons(_Store store) => MaterialApp(
    home: ExpenseIconScope(
      store: store,
      child: Row(
        children: [
          for (final expense in [
            payment(7),
            payment(7, preorder: true),
            subscription,
            installment(7),
            installment(null),
            payment(null),
            payment(9),
          ])
            ExpenseIcon(store: store, expense: expense),
        ],
      ),
    ),
  );
  const source = ExpenseSource(
    id: 7,
    name: 'Netflix',
    isBuiltIn: false,
    logoId: 'jellyfin-mark',
  );

  testWidgets(
    'one catalog per store, live IDs only, including recurring, preorders and installments',
    (tester) async {
      final store = _Store();
      await tester.pumpWidget(icons(store));
      expect(
        tester.getSize(find.byType(ExpenseIcon).first),
        const Size.square(40),
      );
      store.catalog.complete([source]);
      await tester.pumpAndSettle();
      await tester.pumpWidget(icons(store));
      expect(store.reads, 1);
      expect(find.byType(SourceLogoImage), findsNWidgets(4));
      expect(subscription.sourceName, 'Ancien nom');

      final next = _Store();
      await tester.pumpWidget(icons(next));
      expect(find.byType(SourceLogoImage), findsNothing);
      next.catalog.completeError(StateError('unavailable'));
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseGlyph), findsNWidgets(7));
      expect(next.reads, 1);
    },
  );

  testWidgets('a logo reports failed reads, not loading or late results', (
    tester,
  ) async {
    final store = _Store();
    var failures = 0;
    Widget tile(Completer<Uint8List?> pending) => MaterialApp(
      home: SourceTile(
        store: store,
        logoId: 'dashboard-icons:sonarr',
        storedBytes: pending.future,
        onUnavailable: () => failures++,
      ),
    );

    final first = Completer<Uint8List?>();
    await tester.pumpWidget(tile(first));
    expect(failures, 0);
    first.completeError(StateError('unavailable'));
    await tester.pumpAndSettle();
    expect(failures, 1);
    expect(find.byType(ExpenseGlyph), findsOneWidget);

    final next = Completer<Uint8List?>();
    await tester.pumpWidget(tile(next));
    await tester.pumpWidget(const SizedBox.shrink());
    next.complete(null);
    await tester.pumpAndSettle();
    expect(failures, 1);
  });

  testWidgets(
    'stale catalog cannot overwrite a new store or retry a missing logo per row',
    (tester) async {
      final old = _Store();
      final next = _Store();
      await tester.pumpWidget(icons(old));
      await tester.pumpWidget(icons(next));
      next.catalog.complete([
        const ExpenseSource(
          id: 7,
          name: 'Netflix',
          isBuiltIn: false,
          logoId: 'dashboard-icons:sonarr',
        ),
      ]);
      await tester.pumpAndSettle();
      old.catalog.complete([source]);
      await tester.pumpAndSettle();
      await tester.pumpWidget(icons(next));
      expect(next.logoReads, 1);
      expect(find.byType(SourceLogoImage), findsNothing);
      expect(
        tester
            .widgetList<ExpenseGlyph>(find.byType(ExpenseGlyph))
            .map((icon) => icon.kind),
        [
          ExpenseGlyphKind.payment,
          ExpenseGlyphKind.preorder,
          ExpenseGlyphKind.subscription,
          ExpenseGlyphKind.payment,
          ExpenseGlyphKind.payment,
          ExpenseGlyphKind.payment,
          ExpenseGlyphKind.payment,
        ],
      );
    },
  );
}
