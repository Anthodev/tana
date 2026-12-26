import 'dart:async';
import 'dart:ui' show CheckedState, SemanticsRole;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tana/halo/halo.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/l10n/l10n.dart';
import 'package:tana/settings/settings_page.dart';

const _position = 'Position du bouton d’ajout';
const _include = 'Inclure les précommandes dans le total';

Future<void> _openSettings(
  WidgetTester tester, {
  required Future<bool> Function() read,
  required Future<void> Function(bool) save,
  ThemeMode mode = ThemeMode.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('fr', 'FR'),
      supportedLocales: supportedAppLocales,
      localizationsDelegates: appLocalizationsDelegates,
      theme: HaloTheme.light,
      darkTheme: HaloTheme.dark,
      themeMode: mode,
      home: SettingsPage(
        includePreorders: true,
        onCommit: (_) async {},
        themeMode: AlwaysStoppedAnimation(mode),
        onThemeCommit: (_) async {},
        language: const AlwaysStoppedAnimation(AppLanguage.fr),
        onLanguageCommit: (_) async {},
        onOpenSources: () async {},
        readAddOnLeft: read,
        onAddOnLeftCommit: save,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectPosition(WidgetTester tester, {required bool left}) {
  CheckedState checked(String label) => tester
      .getSemantics(find.bySemanticsLabel(label))
      .flagsCollection
      .isChecked;
  expect(checked('Gauche'), left ? CheckedState.isTrue : CheckedState.isFalse);
  expect(checked('Droite'), left ? CheckedState.isFalse : CheckedState.isTrue);
}

void main() {
  testWidgets('loads before selecting a side and retries a failed read', (
    tester,
  ) async {
    final initial = Completer<bool>();
    var reads = 0;
    final writes = <bool>[];
    await _openSettings(
      tester,
      read: () async => ++reads == 1 ? initial.future : true,
      save: (left) async => writes.add(left),
    );
    expect(find.text(_position), findsOneWidget);
    expect(find.text('Droite'), findsNothing);
    initial.completeError(StateError('read'));
    await tester.pumpAndSettle();
    expect(find.text('Gauche'), findsNothing);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    _expectPosition(tester, left: true);
    expect(writes, isEmpty);
    await tester.tap(find.text('Droite'));
    await tester.pumpAndSettle();
    _expectPosition(tester, left: false);
    expect(writes, [false]);
  });

  testWidgets(
    'position follows theme in the tab order and rolls back on failure',
    (tester) async {
      final pending = Completer<void>();
      final writes = <bool>[];
      await _openSettings(
        tester,
        read: () async => false,
        save: (left) async {
          writes.add(left);
          if (writes.length == 1) await pending.future;
        },
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(_position))
            .getSemanticsData()
            .role,
        SemanticsRole.radioGroup,
      );
      _expectPosition(tester, left: false);
      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      bool focused(String text) =>
          Focus.of(tester.element(find.text(text))).hasPrimaryFocus;
      await key(LogicalKeyboardKey.tab);
      expect(focused('Clair'), isTrue);
      await key(LogicalKeyboardKey.tab);
      expect(focused('Droite'), isTrue);
      await key(LogicalKeyboardKey.arrowLeft);
      expect(find.text('Gauche').hitTestable(), findsNothing);
      await tester.tapAt(tester.getCenter(find.text('Gauche')));
      await key(LogicalKeyboardKey.arrowRight);
      expect(writes, [true]);
      pending.completeError(StateError('write'));
      await tester.pumpAndSettle();
      _expectPosition(tester, left: false);
      expect(focused('Droite'), isTrue);
      final error = find.text('Impossible d’enregistrer la préférence.');
      expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
      await key(LogicalKeyboardKey.arrowLeft);
      expect(writes, [true, true]);
      _expectPosition(tester, left: true);
      expect(error, findsNothing);
      expect(focused('Gauche'), isTrue);
      await key(LogicalKeyboardKey.tab);
      expect(focused(_include), isTrue);
    },
  );

  testWidgets('scrolling under the sticky header does not reorder Tab stops', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openSettings(tester, read: () async => false, save: (_) async {});
    await tester.ensureVisible(find.text('Sombre'));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('Clair'))).hasPrimaryFocus,
      isTrue,
    );
  });

  testWidgets('compact dark settings keep equal targets and Retour in view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openSettings(
      tester,
      mode: ThemeMode.dark,
      read: () async => false,
      save: (_) async {},
    );
    final back = tester.getRect(find.text('Retour'));
    final choices = find.byType(RawRadio<bool>);
    await tester.ensureVisible(choices.first);
    await tester.pumpAndSettle();
    final size = tester.getSize(choices.first);
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
    expect(tester.getSize(choices.last), size);
    await tester.ensureVisible(find.text('Sources'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Retour')), back);
    expect(find.text('Retour').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
