import 'package:flutter_test/flutter_test.dart';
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

  group('formatPaymentAmount', () {
    test('formats zero with French separators', () {
      expect(formatPaymentAmount(BigInt.zero), '0,00\u00a0€');
    });

    test('groups thousands with a narrow no-break space', () {
      expect(formatPaymentAmount(BigInt.from(123456)), '1\u202f234,56\u00a0€');
      expect(formatPaymentAmount(BigInt.from(100)), '1,00\u00a0€');
      expect(
        formatPaymentAmount(BigInt.from(9223372036854775807)),
        '92\u202f233\u202f720\u202f368\u202f547\u202f758,07\u00a0€',
      );
    });
  });

  group('French dates', () {
    test('formats a capitalized month heading', () {
      expect(formatPaymentMonth(DateTime.utc(2026, 12)), 'Décembre 2026');
      expect(formatPaymentMonth(DateTime.utc(2027, 1)), 'Janvier 2027');
    });

    test('formats a short date', () {
      expect(formatPaymentShortDate(DateTime.utc(2026, 12, 12)), '12 déc.');
    });

    test('formats the standalone abbreviated month for the preorder tile', () {
      expect(
        formatPaymentMonthAbbreviation(DateTime.utc(2026, 12, 31)),
        'déc.',
      );
    });

    test('formats a long date', () {
      expect(
        formatPaymentLongDate(DateTime.utc(2026, 12, 12)),
        '12 décembre 2026',
      );
      expect(formatPaymentLongDate(DateTime.utc(2027, 1, 1)), '1 janvier 2027');
    });

    test('formats a civil date carried in UTC without zone conversion', () {
      expect(
        formatPaymentLongDate(DateTime.utc(1994, 12, 31)),
        '31 décembre 1994',
      );
      expect(formatPaymentShortDate(DateTime.utc(1994, 12, 31)), '31 déc.');
    });
  });
}
