import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:tana/l10n/app_language.dart';
import 'package:tana/l10n/l10n.dart';
import 'package:tana/payments/currency.dart';
import 'package:tana/payments/payment_format.dart';

void main() {
  setUpAll(initializePaymentDateFormatting);

  group('parsePaymentAmount', () {
    test('accepts comma and dot decimals', () {
      expect(parsePaymentAmount('12,50'), 1250);
      expect(parsePaymentAmount('12.5'), 1250);
      expect(parsePaymentAmount('12.50'), 1250);
    });

    test('accepts fractional amounts without a whole part', () {
      expect(parsePaymentAmount(',50'), 50);
      expect(parsePaymentAmount('.50'), 50);
      expect(parsePaymentAmount(',05'), 5);
    });

    test('accepts French grouped whole parts', () {
      expect(parsePaymentAmount('1 234,56'), 123456);
      expect(parsePaymentAmount('1\u00a0234,56'), 123456);
      expect(parsePaymentAmount('1\u202f234,56'), 123456);
      expect(parsePaymentAmount('12 345.6'), 1234560);
    });

    test('accepts ungrouped digits', () {
      expect(parsePaymentAmount('1234,56'), 123456);
      expect(parsePaymentAmount('1234.56'), 123456);
      expect(parsePaymentAmount('0,01'), 1);
    });

    test('trims surrounding whitespace', () {
      expect(parsePaymentAmount(' 12,50 '), 1250);
      expect(parsePaymentAmount('\u00a012,50\u202f'), 1250);
    });

    test('accepts the largest signed 64-bit cent amount', () {
      expect(parsePaymentAmount('92233720368547758,07'), 9223372036854775807);
    });

    test('rejects blank and malformed values', () {
      for (final value in <String>[
        '',
        '   ',
        'abc',
        '€12',
        '12 €',
        '1e3',
        '1,234',
        '1,234.56',
        '1,2,3',
        '1,',
        '1.',
        ',',
        '.',
        '1 23',
        '1 2345',
        '12 34',
        '1  234',
        '1\t234',
        '--1',
      ]) {
        expect(parsePaymentAmount(value), isNull, reason: value);
      }
    });

    test('rejects negative and zero values', () {
      expect(parsePaymentAmount('-1'), isNull);
      expect(parsePaymentAmount('-0,01'), isNull);
      expect(parsePaymentAmount('0'), isNull);
      expect(parsePaymentAmount('0,00'), isNull);
      expect(parsePaymentAmount(',00'), isNull);
    });

    test('rejects amounts above the signed 64-bit range', () {
      expect(parsePaymentAmount('92233720368547758,08'), isNull);
      expect(parsePaymentAmount('9223372036854775807'), isNull);
    });
  });

  const fr = Locale('fr', 'FR');
  const en = Locale('en', 'GB');

  test('minor units follow the ledger currency, not the language', () {
    const usd = LedgerCurrency.usd;
    const gbp = LedgerCurrency.gbp;
    expect(
      formatPaymentAmount(BigInt.from(123456), fr, currency: usd),
      '1\u202f234,56\u00a0\$',
    );
    expect(formatPaymentAmount(BigInt.from(-105), en, currency: gbp), '-£1.05');
    expect(formatEditableAmount(5, fr, currency: gbp), '0,05');
    expect(parsePaymentAmount('0,05', currency: usd), 5);
    expect(
      formatPaymentAmount(
        BigInt.from(100000),
        en,
        currency: usd,
        compact: true,
      ),
      r'$1,000',
    );
    expect(
      formatPaymentAmount(
        BigInt.from(100001),
        en,
        currency: gbp,
        compact: true,
      ),
      '£1,000.01',
    );
  });

  test('yen input rejects any fraction and retains the integer range', () {
    const jpy = LedgerCurrency.jpy;
    for (final invalid in ['5.0', '1,00', '.5', '0', '9223372036854775808']) {
      expect(
        parsePaymentAmount(invalid, currency: jpy),
        isNull,
        reason: invalid,
      );
    }
    expect(parsePaymentAmount('1 234', currency: jpy), 1234);
    expect(
      parsePaymentAmount('9223372036854775807', currency: jpy),
      9223372036854775807,
    );
    expect(formatEditableAmount(1234, fr, currency: jpy), '1234');
    expect(
      formatPaymentAmount(BigInt.from(1234), fr, currency: jpy),
      '1\u202f234\u00a0¥',
    );
    expect(
      formatPaymentAmount(BigInt.from(1000), en, currency: jpy, compact: true),
      '¥1,000',
    );
    expect(
      formatPaymentAmount(
        BigInt.parse('18446744073709551614'),
        en,
        currency: jpy,
      ),
      '¥18,446,744,073,709,551,614',
    );
  });

  group('formatPaymentAmount', () {
    test('formats zero in French and English', () {
      expect(formatPaymentAmount(BigInt.zero, fr), '0,00\u00a0€');
      expect(formatPaymentAmount(BigInt.zero, en), '€0.00');
    });

    test('formats 123456 cents in French and English', () {
      expect(
        formatPaymentAmount(BigInt.from(123456), fr),
        '1\u202f234,56\u00a0€',
      );
      expect(formatPaymentAmount(BigInt.from(123456), en), '€1,234.56');
      expect(formatPaymentAmount(BigInt.from(100), fr), '1,00\u00a0€');
      expect(formatPaymentAmount(BigInt.from(100), en), '€1.00');
    });

    test('puts the sign before the whole amount', () {
      expect(
        formatPaymentAmount(BigInt.from(-123456), fr),
        '-1\u202f234,56\u00a0€',
      );
      expect(formatPaymentAmount(BigInt.from(-123456), en), '-€1,234.56');
    });

    test('groups exact large totals, beyond int64 cents', () {
      expect(
        formatPaymentAmount(BigInt.from(9223372036854775807), fr),
        '92\u202f233\u202f720\u202f368\u202f547\u202f758,07\u00a0€',
      );
      final huge = BigInt.parse('18446744073709551614');
      expect(formatPaymentAmount(huge, en), '€184,467,440,737,095,516.14');
      expect(
        formatPaymentAmount(huge, fr),
        '184\u202f467\u202f440\u202f737\u202f095\u202f516,14\u00a0€',
      );
    });
  });

  group('formatEditableAmount', () {
    test('formats without grouping or currency in both locales', () {
      expect(formatEditableAmount(123456, fr), '1234,56');
      expect(formatEditableAmount(123456, en), '1234.56');
      expect(formatEditableAmount(0, fr), '0,00');
      expect(formatEditableAmount(0, en), '0.00');
      expect(formatEditableAmount(5, fr), '0,05');
      expect(formatEditableAmount(-105, en), '-1.05');
    });
  });

  group('dates', () {
    test('formats a capitalized month heading in French and English', () {
      expect(formatPaymentMonth(DateTime.utc(2026, 12), fr), 'Décembre 2026');
      expect(formatPaymentMonth(DateTime.utc(2026, 12), en), 'December 2026');
      expect(formatPaymentMonth(DateTime.utc(2027, 1), fr), 'Janvier 2027');
    });

    test('formats a short date in French and English', () {
      expect(formatPaymentShortDate(DateTime.utc(2026, 12, 12), fr), '12 déc.');
      expect(formatPaymentShortDate(DateTime.utc(2026, 12, 12), en), '12 Dec');
    });

    test('formats a long date in French and English', () {
      expect(
        formatPaymentLongDate(DateTime.utc(2026, 12, 12), fr),
        '12 décembre 2026',
      );
      expect(
        formatPaymentLongDate(DateTime.utc(2026, 12, 12), en),
        '12 December 2026',
      );
      expect(
        formatPaymentLongDate(DateTime.utc(2027, 1, 1), fr),
        '1 janvier 2027',
      );
    });

    test('formats a preorder date with weekday in French and English', () {
      expect(
        formatPreorderDate(DateTime.utc(2026, 12, 12), fr),
        'samedi 12 décembre',
      );
      expect(
        formatPreorderDate(DateTime.utc(2026, 12, 12), en),
        'Saturday 12 December',
      );
    });

    test('formats a civil date carried in UTC without zone conversion', () {
      expect(
        formatPaymentLongDate(DateTime.utc(1994, 12, 31), fr),
        '31 décembre 1994',
      );
      expect(formatPaymentShortDate(DateTime.utc(1994, 12, 31), fr), '31 déc.');
      expect(
        formatPaymentLongDate(DateTime.utc(1994, 12, 31), en),
        '31 December 1994',
      );
      expect(formatPaymentShortDate(DateTime.utc(1994, 12, 31), en), '31 Dec');
    });
  });

  group('app locale resolution', () {
    test('maps preferences to canonical locales, system included', () {
      expect(appLocale(AppLanguage.system), isNull);
      expect(appLocale(AppLanguage.fr), const Locale('fr', 'FR'));
      expect(appLocale(AppLanguage.en), const Locale('en', 'GB'));
    });

    test('keeps the canonical supported locale for the first match', () {
      expect(
        resolveAppLocale(const [
          Locale('de', 'DE'),
          Locale('en', 'US'),
          Locale('fr', 'FR'),
        ], supportedAppLocales),
        const Locale('en', 'GB'),
      );
      expect(
        resolveAppLocale(const [
          Locale('fr', 'CA'),
          Locale('en', 'GB'),
        ], supportedAppLocales),
        const Locale('fr', 'FR'),
      );
      expect(
        resolveAppLocale(const [
          Locale('en', 'US'),
          Locale('fr', 'FR'),
        ], supportedAppLocales),
        const Locale('en', 'GB'),
      );
    });

    test('falls back to French without a supported preference', () {
      expect(
        resolveAppLocale(const [Locale('de', 'DE')], supportedAppLocales),
        const Locale('fr', 'FR'),
      );
      expect(
        resolveAppLocale(null, supportedAppLocales),
        const Locale('fr', 'FR'),
      );
      expect(
        resolveAppLocale(const [], supportedAppLocales),
        const Locale('fr', 'FR'),
      );
    });
  });
}
