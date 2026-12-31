import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:sqflite/sqflite.dart';

import '../l10n/app_language.dart';
import 'currency.dart';
import 'dashboard_icons.dart';
import 'expense_source.dart';
import 'installment.dart';
import 'payment.dart';
import 'recurrence.dart';

part 'payment_store_currency.dart';

typedef _DatedPrice = ({String effectiveOn, int amountCents});

class PaymentStore {
  PaymentStore._(this._database, this._now);

  static const String _table = 'payments';
  static const String _recurringTable = 'recurring_charges';
  static const String _recurringPricesTable = 'recurring_charge_prices';
  static const String _occurrencesTable = 'recurring_occurrences';
  static const String _preferencesTable = 'ledger_preferences';
  static const String _appearanceTable = 'appearance_preferences';
  static const String _addButtonTable = 'add_button_preferences';
  static const String _languageTable = 'language_preferences';
  static const String _sourcesTable = 'expense_sources';
  static const String _sourceLogosTable = 'selected_source_logos';
  static const String _installmentTable = 'installment_purchases';
  static const String _limitsTable = 'spending_limits';
  static const String _defaultScope = 'default';
  static const int _schemaVersion = 15;
  static const String _civilDatePattern =
      '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]';
  static const int _postingSeriesBatchSize = 128;
  static const int _postingWriteBatchSize = 256;

  final Database _database;
  final DateTime Function() _now;

  static Future<PaymentStore> open({
    required DatabaseFactory factory,
    required String path,
    DateTime Function() now = DateTime.now,
  }) async {
    final database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (database, version) async {
          await database.execute('''
CREATE TABLE payments(
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
  paid_on TEXT NOT NULL,
  is_preorder INTEGER NOT NULL DEFAULT 0 CHECK(is_preorder IN (0, 1))
)
''');
          await database.execute(
            'CREATE INDEX payments_paid_on ON payments(paid_on)',
          );
          await _createRecurringCharges(database);
          await _createLedgerPreferences(database);
          await _createAppearancePreferences(database);
          await _createAddButtonPreferences(database);
          await _createExpenseSources(database);
          await _addSourceLogo(database);
          await _createSelectedSourceLogos(database);
          await _addSourceFavorite(database);
          await _createRecurringHistory(database);
          await _createLanguagePreferences(database);
          await _createInstallmentPurchases(database);
          await _addSplitTotal(database);
          await _createSpendingLimits(database);
          await _createCurrencyStorage(database);
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createRecurringCharges(database);
          if (oldVersion < 3) {
            await database.execute(
              'ALTER TABLE payments ADD COLUMN is_preorder '
              'INTEGER NOT NULL DEFAULT 0 CHECK(is_preorder IN (0, 1))',
            );
            await _createLedgerPreferences(database);
          }
          if (oldVersion < 4) await _createAppearancePreferences(database);
          if (oldVersion < 5) await _createExpenseSources(database);
          if (oldVersion < 6) await _addSourceLogo(database);
          if (oldVersion < 7) await _createSelectedSourceLogos(database);
          if (oldVersion < 8) await _addSourceFavorite(database);
          if (oldVersion < 9) await _createRecurringHistory(database);
          if (oldVersion < 10) await _createAddButtonPreferences(database);
          if (oldVersion < 11) await _createLanguagePreferences(database);
          if (oldVersion < 12) await _createInstallmentPurchases(database);
          if (oldVersion < 13) await _addSplitTotal(database);
          if (oldVersion < 14) await _createSpendingLimits(database);
          if (oldVersion < 15) await _createCurrencyStorage(database);
        },
      ),
    );
    return PaymentStore._(database, now);
  }

  static Future<void> _createRecurringCharges(Database database) async {
    await database.execute('''
CREATE TABLE recurring_charges(
  id INTEGER PRIMARY KEY,
  kind TEXT NOT NULL CHECK(kind IN ('payment','subscription')),
  name TEXT NOT NULL,
  amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
  cadence TEXT NOT NULL CHECK(cadence IN ('monthly','yearly')),
  first_charge_on TEXT NOT NULL
)
''');
  }

  static Future<void> _createRecurringHistory(Database database) async {
    await database.execute(
      "ALTER TABLE $_recurringTable ADD COLUMN ends_on TEXT "
      "CHECK(ends_on GLOB '$_civilDatePattern')",
    );
    await database.execute(
      "ALTER TABLE $_recurringTable ADD COLUMN next_due_on TEXT "
      "CHECK(next_due_on GLOB '$_civilDatePattern')",
    );
    await database.execute(
      'UPDATE $_recurringTable SET next_due_on = first_charge_on',
    );
    await database.execute(
      'DROP INDEX IF EXISTS recurring_charges_first_charge_on',
    );
    await database.execute(
      'CREATE INDEX recurring_charges_next_due_on '
      'ON $_recurringTable(next_due_on)',
    );
    await database.execute('''
CREATE TABLE $_recurringPricesTable(
  series_id INTEGER NOT NULL REFERENCES $_recurringTable(id),
  effective_on TEXT NOT NULL CHECK(effective_on GLOB '$_civilDatePattern'),
  amount_cents INTEGER NOT NULL CHECK(typeof(amount_cents) = 'integer' AND amount_cents > 0),
  PRIMARY KEY(series_id, effective_on)
)
''');
    await database.execute('''
CREATE TABLE $_occurrencesTable(
  series_id INTEGER NOT NULL REFERENCES $_recurringTable(id),
  due_on TEXT NOT NULL CHECK(due_on GLOB '$_civilDatePattern'),
  amount_cents INTEGER NOT NULL CHECK(typeof(amount_cents) = 'integer' AND amount_cents > 0),
  source_name TEXT,
  PRIMARY KEY(series_id, due_on)
)
''');
    await database.execute(
      'CREATE INDEX recurring_occurrences_due_on ON $_occurrencesTable(due_on)',
    );
  }

  static Future<void> _createLedgerPreferences(Database database) async {
    await database.execute('''
CREATE TABLE ledger_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  include_preorders INTEGER NOT NULL CHECK(include_preorders IN (0, 1))
)
''');
  }

  static Future<void> _addSplitTotal(Database database) async {
    await database.execute(
      'ALTER TABLE $_preferencesTable ADD COLUMN split_total '
      'INTEGER NOT NULL DEFAULT 0 CHECK(split_total IN (0, 1))',
    );
  }

  static Future<void> _createSpendingLimits(Database database) async {
    await database.execute('''
CREATE TABLE $_limitsTable(
  scope TEXT NOT NULL PRIMARY KEY CHECK(scope = '$_defaultScope' OR scope GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-01'),
  amount_cents INTEGER NOT NULL CHECK(typeof(amount_cents) = 'integer' AND amount_cents > 0)
)
''');
  }

  static Future<void> _createAppearancePreferences(Database database) async {
    await database.execute('''
CREATE TABLE appearance_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  theme_mode TEXT NOT NULL CHECK(theme_mode IN ('system', 'light', 'dark'))
)
''');
  }

  static Future<void> _createLanguagePreferences(Database database) async {
    await database.execute('''
CREATE TABLE language_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  language TEXT NOT NULL CHECK(language IN ('system', 'fr', 'en'))
)
''');
  }

  static Future<void> _createInstallmentPurchases(Database database) async {
    await database.execute('''
CREATE TABLE $_installmentTable(
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  total_cents INTEGER NOT NULL CHECK(typeof(total_cents) = 'integer' AND total_cents >= installment_count),
  installment_count INTEGER NOT NULL CHECK(typeof(installment_count) = 'integer' AND installment_count BETWEEN 2 AND 120),
  first_payment_on TEXT NOT NULL CHECK(first_payment_on GLOB '$_civilDatePattern'),
  last_payment_on TEXT NOT NULL CHECK(last_payment_on GLOB '$_civilDatePattern'),
  source_id INTEGER REFERENCES $_sourcesTable(id) ON DELETE SET NULL,
  source_name TEXT,
  CHECK(last_payment_on >= first_payment_on)
)
''');
    await database.execute(
      'CREATE INDEX installment_purchases_dates '
      'ON $_installmentTable(last_payment_on, first_payment_on)',
    );
    await database.execute(
      'CREATE INDEX installment_purchases_source_id '
      'ON $_installmentTable(source_id)',
    );
  }

  // Theme writes replace their entire row. Keep this preference independent.
  static Future<void> _createAddButtonPreferences(Database database) async {
    await database.execute('''
CREATE TABLE add_button_preferences(
  id INTEGER PRIMARY KEY CHECK(id = 1),
  on_left INTEGER NOT NULL CHECK(on_left IN (0, 1))
)
''');
  }

  // SQLITE_CONSTRAINT and SQLITE_CONSTRAINT_UNIQUE.
  static const int _sqliteConstraint = 19;
  static const int _sqliteConstraintUnique = 2067;

  static Future<void> _createExpenseSources(Database database) async {
    await database.execute('''
CREATE TABLE expense_sources(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL UNIQUE,
  is_builtin INTEGER NOT NULL CHECK(is_builtin IN (0, 1))
)
''');
    for (final builtIn in BuiltInExpenseSource.values) {
      await database.insert(_sourcesTable, <String, Object?>{
        'id': builtIn.id,
        'name': builtIn.label,
        'name_key': builtIn.label.toLowerCase(),
        'is_builtin': 1,
      });
    }
    for (final table in const <String>[_table, _recurringTable]) {
      await database.execute(
        'ALTER TABLE $table ADD COLUMN source_id INTEGER '
        'REFERENCES $_sourcesTable(id) ON DELETE SET NULL',
      );
      await database.execute('ALTER TABLE $table ADD COLUMN source_name TEXT');
      await database.execute(
        'CREATE INDEX ${table}_source_id ON $table(source_id)',
      );
    }
  }

  static Future<void> _addSourceLogo(Database database) async {
    await database.execute(
      'ALTER TABLE $_sourcesTable ADD COLUMN logo_id TEXT',
    );
  }

  static Future<void> _createSelectedSourceLogos(Database database) async {
    await database.execute('''
CREATE TABLE $_sourceLogosTable(
  id TEXT NOT NULL PRIMARY KEY,
  png BLOB NOT NULL
)
''');
    await database.execute(
      'CREATE INDEX ${_sourcesTable}_logo_id ON $_sourcesTable(logo_id)',
    );
    const pruneUnreferencedLogo =
        '''
  DELETE FROM $_sourceLogosTable
  WHERE id = OLD.logo_id
    AND NOT EXISTS (
      SELECT 1 FROM $_sourcesTable WHERE logo_id = OLD.logo_id
    );
''';
    await database.execute('''
CREATE TRIGGER prune_source_logo_after_update
AFTER UPDATE OF logo_id ON $_sourcesTable
WHEN OLD.logo_id IS NOT NULL AND NEW.logo_id IS NOT OLD.logo_id
BEGIN
$pruneUnreferencedLogo
END
''');
    await database.execute('''
CREATE TRIGGER prune_source_logo_after_delete
AFTER DELETE ON $_sourcesTable
WHEN OLD.logo_id IS NOT NULL
BEGIN
$pruneUnreferencedLogo
END
''');
  }

  static Future<void> _addSourceFavorite(Database database) async {
    await database.execute(
      'ALTER TABLE $_sourcesTable ADD COLUMN is_favorite INTEGER NOT NULL '
      'DEFAULT 0 CHECK(is_favorite IN (0, 1))',
    );
  }

  Future<List<ExpenseSource>> listSources() async {
    final rows = await _database.query(
      _sourcesTable,
      columns: const <String>[
        'id',
        'name',
        'is_builtin',
        'logo_id',
        'is_favorite',
      ],
      orderBy:
          'is_favorite DESC, is_builtin, '
          'CASE WHEN is_builtin = 0 THEN name_key END, id',
    );
    return <ExpenseSource>[
      for (final row in rows)
        ExpenseSource(
          id: row['id'] as int,
          name: row['name'] as String,
          isBuiltIn: row['is_builtin'] == 1,
          logoId: row['logo_id'] as String?,
          isFavorite: row['is_favorite'] == 1,
        ),
    ];
  }

  Future<bool> setSourceFavorite(int id, {required bool isFavorite}) async {
    final updated = await _database.update(
      _sourcesTable,
      <String, Object?>{'is_favorite': isFavorite ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return updated > 0;
  }

  Future<ExpenseSource> createSource(
    String name, {
    String? logoId,
    Uint8List? logoBytes,
  }) async {
    final label = name.trim();
    if (label.isEmpty) {
      throw const SourceNameException(SourceNameProblem.blank);
    }
    try {
      final id = await _writeSourceLogo(logoId, logoBytes, (database) {
        return database.insert(_sourcesTable, <String, Object?>{
          'name': label,
          'name_key': label.toLowerCase(),
          'is_builtin': 0,
          'logo_id': logoId,
        });
      });
      return ExpenseSource(
        id: id,
        name: label,
        isBuiltIn: false,
        logoId: logoId,
      );
    } on DatabaseException catch (error) {
      final resultCode = error.getResultCode();
      if (resultCode != _sqliteConstraint &&
          resultCode != _sqliteConstraintUnique) {
        rethrow;
      }
      if (error.isUniqueConstraintError('$_sourcesTable.name_key')) {
        throw const SourceNameException(SourceNameProblem.duplicate);
      }
      rethrow;
    }
  }

  Future<bool> updateCustomSourceLogo(
    int id, {
    required String? logoId,
    Uint8List? logoBytes,
  }) async {
    final updated = await _writeSourceLogo(logoId, logoBytes, (database) {
      return database.update(
        _sourcesTable,
        <String, Object?>{'logo_id': logoId},
        where: 'id = ? AND is_builtin = 0',
        whereArgs: <Object?>[id],
      );
    });
    return updated > 0;
  }

  Future<int> _writeSourceLogo(
    String? logoId,
    Uint8List? logoBytes,
    Future<int> Function(DatabaseExecutor) write,
  ) {
    if (logoId == null || !DashboardIcon.isStoredId(logoId)) {
      if (logoBytes != null) {
        throw ArgumentError('Logo bytes require a Dashboard Icons ID.');
      }
      return write(_database);
    }
    if (logoBytes != null && logoBytes.isEmpty) {
      throw ArgumentError('Logo bytes must not be empty.');
    }

    return _database.transaction((transaction) async {
      final result = await write(transaction);
      if (result == 0) return result;

      if (logoBytes != null) {
        await transaction.insert(_sourceLogosTable, <String, Object?>{
          'id': logoId,
          'png': logoBytes,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      } else {
        final rows = await transaction.query(
          _sourceLogosTable,
          columns: const <String>['id'],
          where: 'id = ?',
          whereArgs: <Object?>[logoId],
        );
        if (rows.isEmpty) {
          throw ArgumentError('A downloaded logo requires local PNG bytes.');
        }
      }
      return result;
    });
  }

  Future<Uint8List?> loadSourceLogo(String logoId) async {
    if (!DashboardIcon.isStoredId(logoId)) return null;
    final rows = await _database.query(
      _sourceLogosTable,
      columns: const <String>['png'],
      where: 'id = ?',
      whereArgs: <Object?>[logoId],
    );
    return rows.isEmpty ? null : rows.single['png'] as Uint8List;
  }

  Future<bool> deleteCustomSource(int id) async {
    final removed = await _database.delete(
      _sourcesTable,
      where: 'id = ? AND is_builtin = 0',
      whereArgs: <Object?>[id],
    );
    return removed > 0;
  }

  Future<Payment> addPayment({
    required String name,
    required int amountCents,
    required DateTime date,
    bool isPreorder = false,
    ExpenseSource? source,
  }) async {
    final civilDate = _civilDate(date);
    final id = await _database.insert(_table, <String, Object?>{
      'name': name,
      'amount_cents': amountCents,
      'paid_on': _dateKey(civilDate),
      'is_preorder': isPreorder ? 1 : 0,
      'source_id': source?.id,
      'source_name': source?.name,
    });
    return Payment(
      id: id,
      name: name,
      amountCents: amountCents,
      date: civilDate,
      isPreorder: isPreorder,
      sourceId: source?.id,
      sourceName: source?.name,
    );
  }

  Future<InstallmentPurchase> addInstallmentPurchase({
    required String name,
    required InstallmentSchedule schedule,
    ExpenseSource? source,
  }) async {
    final id = await _database.insert(_installmentTable, <String, Object?>{
      'name': name,
      'total_cents': schedule.totalCents,
      'installment_count': schedule.count,
      if (schedule.amounts != null) 'due_amounts': jsonEncode(schedule.amounts),
      'first_payment_on': _dateKey(schedule.firstPaymentOn),
      'last_payment_on': _dateKey(schedule.lastPaymentOn),
      'source_id': source?.id,
      'source_name': source?.name,
    });
    return InstallmentPurchase(
      id: id,
      name: name,
      schedule: schedule,
      sourceId: source?.id,
      sourceName: source?.name,
    );
  }

  Future<RecurringCharge> addRecurringCharge({
    required RecurringKind kind,
    required String name,
    required int amountCents,
    required RecurrenceCadence cadence,
    required DateTime firstChargeOn,
    ExpenseSource? source,
  }) {
    final civilDate = _civilDate(firstChargeOn);
    final firstKey = _dateKey(civilDate);
    return _database.transaction((transaction) async {
      final today = _civilDate(_now());
      final id = await transaction.insert(_recurringTable, <String, Object?>{
        'kind': kind.name,
        'name': name,
        'amount_cents': amountCents,
        'cadence': cadence.name,
        'first_charge_on': firstKey,
        'next_due_on': firstKey,
        'source_id': source?.id,
        'source_name': source?.name,
      });
      if (civilDate.isBefore(today)) {
        await _postPastDues(transaction, today, seriesId: id);
      }
      return RecurringCharge(
        id: id,
        kind: kind,
        name: name,
        amountCents: amountCents,
        cadence: cadence,
        firstChargeOn: civilDate,
        sourceId: source?.id,
        sourceName: source?.name,
      );
    });
  }

  /// Schedules a price from [effectiveOn], without replacing later changes.
  Future<void> changeRecurringAmount({
    required int seriesId,
    required int amountCents,
    required DateTime effectiveOn,
  }) async {
    _checkRecurringAmount(amountCents);
    final effective = _civilDate(effectiveOn);
    final effectiveKey = _dateKey(effective);
    await _database.transaction((transaction) async {
      final today = _civilDate(_now());
      _checkEffectiveDate(effective, today);
      await _postPastDues(transaction, today, seriesId: seriesId);
      final row = await _recurringSeriesRow(transaction, seriesId);
      await _checkPostedBoundary(
        transaction,
        seriesId,
        effective,
        effectiveKey,
      );
      if (_chargeFromRow(row).nextDueOnOrAfter(effective) == null) {
        throw ArgumentError.value(
          effectiveOn,
          'effectiveOn',
          'No eligible due.',
        );
      }

      // After a clock rollback a later price may still govern the converted
      // due. Only clear its override if this edit takes effect on that due.
      final cursor = row['next_due_on'] as String?;
      if (row['next_due_amount'] != null &&
          cursor != null &&
          effectiveKey.compareTo(cursor) <= 0) {
        await transaction.update(
          _recurringTable,
          {'next_due_amount': null},
          where:
              '''
id = ? AND NOT EXISTS (
  SELECT 1 FROM $_recurringPricesTable
  WHERE series_id = ? AND effective_on > ? AND effective_on <= ?
)
''',
          whereArgs: [seriesId, seriesId, effectiveKey, cursor],
        );
      }
      final updated = await transaction.update(
        _recurringPricesTable,
        <String, Object?>{'amount_cents': amountCents},
        where: 'series_id = ? AND effective_on = ?',
        whereArgs: <Object?>[seriesId, effectiveKey],
      );
      if (updated == 0) {
        await transaction.insert(_recurringPricesTable, <String, Object?>{
          'series_id': seriesId,
          'effective_on': effectiveKey,
          'amount_cents': amountCents,
        });
      }
    });
  }

  /// Excludes all dues on or after [effectiveOn], retaining earlier dues.
  Future<void> endRecurringCharge({
    required int seriesId,
    required DateTime effectiveOn,
  }) async {
    final effective = _civilDate(effectiveOn);
    final effectiveKey = _dateKey(effective);
    await _database.transaction((transaction) async {
      final today = _civilDate(_now());
      _checkEffectiveDate(effective, today);
      await _postPastDues(transaction, today, seriesId: seriesId);
      final row = await _recurringSeriesRow(transaction, seriesId);
      if (row['ends_on'] != null) {
        throw StateError('Recurring series $seriesId already has an end date.');
      }
      await _checkPostedBoundary(
        transaction,
        seriesId,
        effective,
        effectiveKey,
      );

      final cursor = row['next_due_on'] as String?;
      await transaction.update(
        _recurringTable,
        <String, Object?>{
          'ends_on': effectiveKey,
          if (cursor != null && cursor.compareTo(effectiveKey) >= 0) ...{
            'next_due_on': null,
            'next_due_amount': null,
          },
        },
        where: 'id = ?',
        whereArgs: <Object?>[seriesId],
      );
      await transaction.delete(
        _recurringPricesTable,
        where: 'series_id = ? AND effective_on >= ?',
        whereArgs: <Object?>[seriesId, effectiveKey],
      );
    });
  }

  /// Corrects one past occurrence without changing its series or its source.
  Future<void> correctRecurringOccurrenceAmount({
    required int seriesId,
    required DateTime dueOn,
    required int amountCents,
  }) async {
    _checkRecurringAmount(amountCents);
    final due = _civilDate(dueOn);
    final dueKey = _dateKey(due);
    await _database.transaction((transaction) async {
      final today = _civilDate(_now());
      if (!due.isBefore(today)) {
        throw ArgumentError.value(dueOn, 'dueOn', 'Must be before today.');
      }
      await _postPastDues(transaction, today, seriesId: seriesId);
      final updated = await transaction.update(
        _occurrencesTable,
        <String, Object?>{'amount_cents': amountCents},
        where: 'series_id = ? AND due_on = ?',
        whereArgs: <Object?>[seriesId, dueKey],
      );
      if (updated == 0) {
        throw StateError('Occurrence $seriesId on $dueKey does not exist.');
      }
    });
  }

  Future<Payment> updatePayment({
    required Payment payment,
    required String name,
    required int amountCents,
    required DateTime date,
  }) async {
    final civilDate = _civilDate(date);
    return _database.transaction((transaction) async {
      final updated = await transaction.update(
        _table,
        <String, Object?>{
          'name': name,
          'amount_cents': amountCents,
          'paid_on': _dateKey(civilDate),
        },
        where: 'id = ?',
        whereArgs: <Object?>[payment.id],
      );
      if (updated == 0) {
        throw StateError('Payment ${payment.id} does not exist.');
      }
      final rows = await transaction.query(
        _table,
        columns: const <String>[
          'id',
          'is_preorder',
          'source_id',
          'source_name',
        ],
        where: 'id = ?',
        whereArgs: <Object?>[payment.id],
      );
      final row = rows.single;
      return Payment(
        id: row['id'] as int,
        name: name,
        amountCents: amountCents,
        date: civilDate,
        isPreorder: row['is_preorder'] == 1,
        sourceId: row['source_id'] as int?,
        sourceName: row['source_name'] as String?,
      );
    });
  }

  Future<LedgerCurrency> readCurrency() async =>
      (await _readCurrencyState(_database)).currency;

  Future<CurrencyPreview> previewCurrency(
    LedgerCurrency target, {
    FxProvider provider = const EcbProvider(),
  }) => _previewCurrency(this, target, provider);

  Future<void> applyCurrency(CurrencyPreview preview) =>
      _applyCurrency(this, preview);

  Future<LedgerPreferences> readLedgerPreferences() async {
    final rows = await _database.query(
      _preferencesTable,
      columns: const <String>['include_preorders', 'split_total'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
    if (rows.isEmpty) return defaultLedgerPreferences;
    final row = rows.single;
    return (
      includePreorders: row['include_preorders'] == 1,
      splitTotal: row['split_total'] == 1,
    );
  }

  Future<void> setLedgerPreferences(LedgerPreferences preferences) async {
    await _database.insert(_preferencesTable, <String, Object?>{
      'id': 1,
      'include_preorders': preferences.includePreorders ? 1 : 0,
      'split_total': preferences.splitTotal ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int?> readDefaultLimit() async {
    final rows = await _database.query(
      _limitsTable,
      columns: const ['amount_cents'],
      where: 'scope = ?',
      whereArgs: [_defaultScope],
    );
    return rows.isEmpty ? null : rows.single['amount_cents'] as int;
  }

  /// Omit [month] for the standing limit. Null clears only the selected scope.
  Future<void> setSpendingLimit(int? amountCents, {DateTime? month}) async {
    final scope = month == null
        ? _defaultScope
        : _dateKey(DateTime.utc(month.year, month.month));
    if (amountCents == null) {
      await _database.delete(
        _limitsTable,
        where: 'scope = ?',
        whereArgs: [scope],
      );
      return;
    }
    if (amountCents <= 0) throw ArgumentError.value(amountCents, 'amountCents');
    await _database.insert(_limitsTable, {
      'scope': scope,
      'amount_cents': amountCents,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<ThemeMode> readThemeMode() async {
    final rows = await _database.query(
      _appearanceTable,
      columns: const <String>['theme_mode'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
    if (rows.isEmpty) return ThemeMode.system;
    return ThemeMode.values.byName(rows.single['theme_mode'] as String);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _database.insert(_appearanceTable, <String, Object?>{
      'id': 1,
      'theme_mode': mode.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> readAddOnLeft() async {
    final rows = await _database.query(
      _addButtonTable,
      columns: const <String>['on_left'],
    );
    return rows.isNotEmpty && rows.single['on_left'] == 1;
  }

  Future<void> setAddOnLeft(bool onLeft) async {
    await _database.insert(_addButtonTable, <String, Object?>{
      'id': 1,
      'on_left': onLeft ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<AppLanguage> readLanguage() async {
    final rows = await _database.query(
      _languageTable,
      columns: const <String>['language'],
      where: 'id = ?',
      whereArgs: <Object?>[1],
    );
    if (rows.isEmpty) return AppLanguage.system;
    return AppLanguage.values.byName(rows.single['language'] as String);
  }

  Future<void> setLanguage(AppLanguage language) async {
    await _database.insert(_languageTable, <String, Object?>{
      'id': 1,
      'language': language.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deletePayment(int id) async {
    final deleted = await _database.delete(
      _table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (deleted == 0) {
      throw StateError('Payment $id does not exist.');
    }
  }

  Future<void> deleteInstallmentPurchase(int id) async {
    final deleted = await _database.delete(
      _installmentTable,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    if (deleted == 0) {
      throw StateError('Installment purchase $id does not exist.');
    }
  }

  Future<MonthExpenses> readMonth(DateTime month) {
    final first = DateTime.utc(month.year, month.month, 1);
    final last = DateTime.utc(month.year, month.month + 1, 0);
    final firstKey = _dateKey(first);
    final lastKey = _dateKey(last);
    return _database.transaction((transaction) async {
      final today = _civilDate(_now());
      await _postPastDues(transaction, today);

      final expenses = <LedgerExpense>[];
      final preorders = <Payment>[];
      var expenseToDate = BigInt.zero;
      var expenseExpected = BigInt.zero;
      var preorderToDate = BigInt.zero;
      var preorderExpected = BigInt.zero;

      void collect(LedgerExpense entry) {
        final amount = BigInt.from(entry.amountCents);
        if (entry is Payment && entry.isPreorder) {
          preorders.add(entry);
          if (entry.date.isAfter(today)) {
            preorderExpected += amount;
          } else {
            preorderToDate += amount;
          }
        } else {
          expenses.add(entry);
          if (entry.date.isAfter(today)) {
            expenseExpected += amount;
          } else {
            expenseToDate += amount;
          }
        }
      }

      final payments = await transaction.query(
        _table,
        columns: const [
          'id',
          'name',
          'amount_cents',
          'paid_on',
          'is_preorder',
          'source_id',
          'source_name',
        ],
        where: 'paid_on BETWEEN ? AND ?',
        whereArgs: <Object?>[firstKey, lastKey],
      );
      for (final row in payments) {
        final payment = Payment(
          id: row['id'] as int,
          name: row['name'] as String,
          amountCents: row['amount_cents'] as int,
          date: _dateFromKey(row['paid_on'] as String),
          isPreorder: row['is_preorder'] == 1,
          sourceId: row['source_id'] as int?,
          sourceName: row['source_name'] as String?,
        );
        collect(payment);
      }

      final booked = await transaction.rawQuery(
        '''
SELECT charge.*, occurrence.due_on, occurrence.amount_cents AS due_amount_cents,
       occurrence.source_name AS due_source_name
FROM $_occurrencesTable AS occurrence
JOIN $_recurringTable AS charge ON charge.id = occurrence.series_id
WHERE occurrence.due_on BETWEEN ? AND ?
''',
        <Object?>[firstKey, lastKey],
      );
      for (final row in booked) {
        final occurrence = RecurringOccurrence(
          charge: _chargeFromRow(row),
          date: _dateFromKey(row['due_on'] as String),
          amountCents: row['due_amount_cents'] as int,
          sourceName: row['due_source_name'] as String?,
        );
        collect(occurrence);
      }

      final installments = await transaction.query(
        _installmentTable,
        columns: const [
          'id',
          'name',
          'total_cents',
          'installment_count',
          'due_amounts',
          'first_payment_on',
          'source_id',
          'source_name',
        ],
        where: 'last_payment_on >= ? AND first_payment_on <= ?',
        whereArgs: <Object?>[firstKey, lastKey],
      );
      for (final row in installments) {
        final purchase = InstallmentPurchase(
          id: row['id'] as int,
          name: row['name'] as String,
          schedule: _scheduleFromRow(row),
          sourceId: row['source_id'] as int?,
          sourceName: row['source_name'] as String?,
        );
        final due = purchase.schedule.dueIn(first);
        if (due == null) {
          throw StateError(
            'Installment purchase ${purchase.id} has inconsistent dates.',
          );
        }
        final occurrence = InstallmentOccurrence(purchase: purchase, due: due);
        collect(occurrence);
      }

      if (!last.isBefore(today)) {
        final candidates = await transaction.query(
          _recurringTable,
          where: 'next_due_on <= ?',
          whereArgs: <Object?>[lastKey],
        );
        if (candidates.isNotEmpty) {
          final pricesBySeries = await _readPrices(
            transaction,
            seriesWhere: 'charge.next_due_on <= ?',
            seriesArgs: <Object?>[lastKey],
            firstKey: firstKey,
            lastKey: lastKey,
          );
          for (final row in candidates) {
            final charge = _chargeFromRow(row);
            final due = charge.dueOnIn(first);
            if (due == null || due.isBefore(today)) continue;
            final dueKey = _dateKey(due);
            if (dueKey.compareTo(row['next_due_on'] as String) < 0) continue;

            var amountCents = charge.amountCents;
            final prices = pricesBySeries[charge.id];
            if (prices != null) {
              for (var index = prices.length - 1; index >= 0; index--) {
                final price = prices[index];
                if (price.effectiveOn.compareTo(dueKey) <= 0) {
                  amountCents = price.amountCents;
                  break;
                }
              }
            }
            collect(
              RecurringOccurrence(
                charge: charge,
                date: due,
                amountCents: dueKey == row['next_due_on']
                    ? (row['next_due_amount'] as int?) ?? amountCents
                    : amountCents,
                sourceName: charge.sourceName,
              ),
            );
          }
        }
      }

      expenses.sort(compareLedgerExpenses);
      preorders.sort(compareLedgerExpenses);
      final limits = await transaction.query(
        _limitsTable,
        where: 'scope IN (?, ?)',
        whereArgs: [_defaultScope, firstKey],
      );
      final byScope = {
        for (final row in limits)
          row['scope'] as String: row['amount_cents'] as int,
      };
      return MonthExpenses(
        defaultLimitCents: byScope[_defaultScope],
        overrideLimitCents: byScope[firstKey],
        expenses: expenses,
        preorders: preorders,
        expenseSplit: (
          toDateCents: expenseToDate,
          expectedCents: expenseExpected,
        ),
        preorderSplit: (
          toDateCents: preorderToDate,
          expectedCents: preorderExpected,
        ),
      );
    });
  }

  static void _checkRecurringAmount(int amountCents) {
    if (amountCents <= 0) {
      throw ArgumentError.value(
        amountCents,
        'amountCents',
        'Must be positive.',
      );
    }
  }

  static Future<Map<String, Object?>> _recurringSeriesRow(
    DatabaseExecutor transaction,
    int seriesId,
  ) async {
    final rows = await transaction.query(
      _recurringTable,
      where: 'id = ?',
      whereArgs: <Object?>[seriesId],
    );
    if (rows.isEmpty) {
      throw StateError('Recurring series $seriesId does not exist.');
    }
    return rows.single;
  }

  static void _checkEffectiveDate(DateTime effective, DateTime today) {
    if (effective.isBefore(today)) {
      throw ArgumentError.value(
        effective,
        'effectiveOn',
        'Must not be before today.',
      );
    }
  }

  static Future<void> _checkPostedBoundary(
    DatabaseExecutor transaction,
    int seriesId,
    DateTime effective,
    String effectiveKey,
  ) async {
    // The device clock may have moved back since these dues were posted.
    final posted = await transaction.query(
      _occurrencesTable,
      columns: const <String>['due_on'],
      where: 'series_id = ? AND due_on >= ?',
      whereArgs: <Object?>[seriesId, effectiveKey],
      limit: 1,
    );
    if (posted.isNotEmpty) {
      throw ArgumentError.value(
        effective,
        'effectiveOn',
        'Includes a posted due.',
      );
    }
  }

  static InstallmentSchedule _scheduleFromRow(Map<String, Object?> row) {
    final amounts = row['due_amounts'] as String?;
    return InstallmentSchedule(
      totalCents: row['total_cents'] as int,
      count: row['installment_count'] as int,
      firstPaymentOn: _dateFromKey(row['first_payment_on'] as String),
      amounts: amounts == null
          ? null
          : (jsonDecode(amounts) as List).cast<int>(),
    );
  }

  static RecurringCharge _chargeFromRow(Map<String, Object?> row) {
    final endKey = row['ends_on'] as String?;
    return RecurringCharge(
      id: row['id'] as int,
      kind: RecurringKind.values.byName(row['kind'] as String),
      name: row['name'] as String,
      amountCents: row['amount_cents'] as int,
      cadence: RecurrenceCadence.values.byName(row['cadence'] as String),
      firstChargeOn: _dateFromKey(row['first_charge_on'] as String),
      sourceId: row['source_id'] as int?,
      sourceName: row['source_name'] as String?,
      endsOn: endKey == null ? null : _dateFromKey(endKey),
    );
  }

  // Share the catch-up calculation with a read-only conversion preview.
  // The cursor override belongs to one date, never to the price schedule.
  static Iterable<({DateTime date, int amount})> _pendingDues(
    Map<String, Object?> row,
    RecurringCharge charge,
    List<_DatedPrice> prices,
  ) sync* {
    final cursor = row['next_due_on'] as String?;
    if (cursor == null) return;
    var amount = charge.amountCents;
    var priceIndex = 0;
    DateTime? due = _dateFromKey(cursor);
    while (due != null) {
      final key = _dateKey(due);
      while (priceIndex < prices.length &&
          prices[priceIndex].effectiveOn.compareTo(key) <= 0) {
        amount = prices[priceIndex++].amountCents;
      }
      yield (
        date: due,
        amount: key == cursor
            ? (row['next_due_amount'] as int?) ?? amount
            : amount,
      );
      due = charge.nextDueOnOrAfter(due.add(const Duration(days: 1)));
    }
  }

  static Future<void> _postPastDues(
    DatabaseExecutor transaction,
    DateTime today, {
    int? seriesId,
  }) async {
    final todayKey = _dateKey(today);
    while (true) {
      final rows = await transaction.query(
        _recurringTable,
        where: seriesId == null
            ? 'next_due_on < ?'
            : 'next_due_on < ? AND id = ?',
        whereArgs: <Object?>[todayKey, ?seriesId],
        orderBy: 'next_due_on, id',
        limit: _postingSeriesBatchSize,
      );
      if (rows.isEmpty) return;

      final placeholders = List.filled(rows.length, '?').join(', ');
      final pricesBySeries = await _readPrices(
        transaction,
        seriesWhere: 'charge.id IN ($placeholders)',
        seriesArgs: <Object?>[for (final row in rows) row['id']],
        lastKey: _dateKey(today.subtract(const Duration(days: 1))),
      );
      var batch = transaction.batch();
      Future<void> flush() async {
        // Inserts return generated row IDs and cursor updates by primary key
        // return one. A silently skipped write must roll back both together.
        final results = await batch.commit();
        if (results.any((result) => result is! int || result <= 0)) {
          throw StateError('Recurring posting was not recorded.');
        }
        batch = transaction.batch();
      }

      for (final row in rows) {
        final charge = _chargeFromRow(row);
        final prices = pricesBySeries[charge.id] ?? const <_DatedPrice>[];
        String? next;
        for (final due in _pendingDues(row, charge, prices)) {
          if (!due.date.isBefore(today)) {
            next = _dateKey(due.date);
            break;
          }
          batch.insert(_occurrencesTable, <String, Object?>{
            'series_id': charge.id,
            'due_on': _dateKey(due.date),
            'amount_cents': due.amount,
            'source_name': charge.sourceName,
          });
          if (batch.length >= _postingWriteBatchSize) await flush();
        }
        batch.update(
          _recurringTable,
          <String, Object?>{'next_due_on': next, 'next_due_amount': null},
          where: 'id = ?',
          whereArgs: <Object?>[charge.id],
        );
        if (batch.length >= _postingWriteBatchSize) await flush();
      }
      if (batch.length > 0) await flush();
      // Advanced cursors leave the indexed range, so no offset is needed.
      if (rows.length < _postingSeriesBatchSize) return;
    }
  }

  static Future<Map<int, List<_DatedPrice>>> _readPrices(
    DatabaseExecutor transaction, {
    required String seriesWhere,
    required List<Object?> seriesArgs,
    String? firstKey,
    required String lastKey,
  }) async {
    final from = firstKey == null ? 'charge.next_due_on' : '?';
    // Keep only the last price already in effect at the start of the range,
    // then the changes within it.
    final rows = await transaction.rawQuery(
      '''
SELECT price.series_id, price.effective_on, price.amount_cents
FROM $_recurringTable AS charge
JOIN $_recurringPricesTable AS price ON price.series_id = charge.id
  AND price.effective_on BETWEEN COALESCE(
    (SELECT MAX(earlier.effective_on)
     FROM $_recurringPricesTable AS earlier
     WHERE earlier.series_id = charge.id AND earlier.effective_on <= $from),
    $from
  ) AND ?
WHERE $seriesWhere
ORDER BY price.series_id, price.effective_on
''',
      <Object?>[
        if (firstKey != null) ...[firstKey, firstKey],
        lastKey,
        ...seriesArgs,
      ],
    );
    final prices = <int, List<_DatedPrice>>{};
    for (final row in rows) {
      prices.putIfAbsent(row['series_id'] as int, () => []).add((
        effectiveOn: row['effective_on'] as String,
        amountCents: row['amount_cents'] as int,
      ));
    }
    return prices;
  }

  Future<void> close() {
    return _database.close();
  }

  static DateTime _civilDate(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static String _dateKey(DateTime date) {
    if (date.year < 1 || date.year > 9999) {
      throw ArgumentError.value(
        date,
        'date',
        'Year must be between 1 and 9999.',
      );
    }
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static DateTime _dateFromKey(String value) {
    final parts = value.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }
}
