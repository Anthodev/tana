import 'dart:ui' show Locale;

import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

const String _narrowNoBreakSpace = '\u202f';
const String _noBreakSpace = '\u00a0';
final BigInt _maxSignedInt64 = BigInt.parse('9223372036854775807');

Future<void>? _initialization;

/// Loads the date symbols used by every formatter here, for every locale.
///
/// Call once after Flutter bindings are initialized and before formatting a
/// date.
Future<void> initializePaymentDateFormatting() {
  return _initialization ??= initializeDateFormatting();
}

/// Formats a month heading such as `Décembre 2026` / `December 2026`.
String formatPaymentMonth(DateTime month, Locale locale) {
  final formatted = DateFormat('MMMM yyyy', locale.toString()).format(month);
  return _capitalizeFirst(formatted);
}

/// Formats a compact row date such as `12 déc.` / `12 Dec`.
String formatPaymentShortDate(DateTime date, Locale locale) {
  return DateFormat('d MMM', locale.toString()).format(date);
}

/// Formats a full date such as `12 décembre 2026` / `12 December 2026`.
String formatPaymentLongDate(DateTime date, Locale locale) {
  return DateFormat('d MMMM yyyy', locale.toString()).format(date);
}

/// Formats a preorder release date such as `samedi 12 décembre` /
/// `Saturday 12 December`.
String formatPreorderDate(DateTime date, Locale locale) {
  return DateFormat('EEEE d MMMM', locale.toString()).format(date);
}

/// Formats an exact cent amount in euros for [locale]: `1␣234,56 €` in
/// French (narrow no-break space grouping, comma decimal, suffix) or
/// `€1,234.56` in English. The sign, if any, comes before the whole string.
String formatPaymentAmount(BigInt cents, Locale locale) {
  final negative = cents.isNegative;
  final absolute = cents.abs();
  final wholeEuros = absolute ~/ BigInt.from(100);
  final remainder = (absolute % BigInt.from(100)).toInt();
  final fraction = remainder.toString().padLeft(2, '0');
  final sign = negative ? '-' : '';
  if (locale.languageCode == 'fr') {
    final grouped = _groupThousands(wholeEuros.toString(), _narrowNoBreakSpace);
    return '$sign$grouped,$fraction$_noBreakSpace€';
  }
  final grouped = _groupThousands(wholeEuros.toString(), ',');
  return '$sign€$grouped.$fraction';
}

/// Formats an exact cent amount for an editable field in [locale], without
/// grouping or currency: `1234,56` in French, `1234.56` in English.
String formatEditableAmount(int cents, Locale locale) {
  final sign = cents.isNegative ? '-' : '';
  final absolute = cents.abs();
  final whole = absolute ~/ 100;
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  final decimal = locale.languageCode == 'fr' ? ',' : '.';
  return '$sign$whole$decimal$fraction';
}

/// Parses a French euro amount into exact cents.
///
/// Accepts ungrouped digits or groups of three separated by a space, a
/// no-break space or a narrow no-break space, optionally followed by `,` or
/// `.` and one or two fractional digits. Returns `null` for blank, malformed,
/// negative, zero or out-of-range input.
int? parsePaymentAmount(String text) {
  final input = text.trim();
  if (input.isEmpty) {
    return null;
  }

  var separatorIndex = -1;
  for (var index = 0; index < input.length; index++) {
    final character = input[index];
    if (character == ',' || character == '.') {
      if (separatorIndex != -1) {
        return null;
      }
      separatorIndex = index;
    }
  }

  final wholeText = separatorIndex == -1
      ? input
      : input.substring(0, separatorIndex);
  final fractionText = separatorIndex == -1
      ? ''
      : input.substring(separatorIndex + 1);

  if (separatorIndex != -1) {
    if (fractionText.isEmpty || fractionText.length > 2) {
      return null;
    }
    for (var index = 0; index < fractionText.length; index++) {
      if (!_isDigit(fractionText.codeUnitAt(index))) {
        return null;
      }
    }
  }

  final wholeDigits = _parseWholeDigits(wholeText);
  if (wholeDigits == null) {
    return null;
  }

  final whole = wholeDigits.isEmpty ? BigInt.zero : BigInt.parse(wholeDigits);
  final fraction = fractionText.isEmpty
      ? BigInt.zero
      : BigInt.parse(fractionText.padRight(2, '0'));
  final cents = whole * BigInt.from(100) + fraction;

  if (cents <= BigInt.zero || cents > _maxSignedInt64) {
    return null;
  }
  return cents.toInt();
}

String? _parseWholeDigits(String text) {
  if (text.isEmpty) {
    return '';
  }

  final groups = <String>[];
  final current = StringBuffer();
  for (var index = 0; index < text.length; index++) {
    final codeUnit = text.codeUnitAt(index);
    if (_isGroupingSpace(codeUnit)) {
      if (current.isEmpty) {
        return null;
      }
      groups.add(current.toString());
      current.clear();
    } else if (_isDigit(codeUnit)) {
      current.writeCharCode(codeUnit);
    } else {
      return null;
    }
  }
  if (current.isEmpty) {
    return null;
  }
  groups.add(current.toString());

  if (groups.length == 1) {
    return groups.single;
  }
  if (groups.first.length > 3) {
    return null;
  }
  for (final group in groups.skip(1)) {
    if (group.length != 3) {
      return null;
    }
  }
  return groups.join();
}

String _groupThousands(String digits, String separator) {
  if (digits.length <= 3) {
    return digits;
  }
  final firstGroupLength = digits.length % 3;
  final buffer = StringBuffer();
  if (firstGroupLength > 0) {
    buffer.write(digits.substring(0, firstGroupLength));
    buffer.write(separator);
  }
  for (var index = firstGroupLength; index < digits.length; index += 3) {
    if (index > firstGroupLength) {
      buffer.write(separator);
    }
    buffer.write(digits.substring(index, index + 3));
  }
  return buffer.toString();
}

String _capitalizeFirst(String value) {
  if (value.isEmpty) {
    return value;
  }
  return '${value[0].toUpperCase()}${value.substring(1)}';
}

bool _isGroupingSpace(int codeUnit) {
  return codeUnit == 0x20 || codeUnit == 0x00a0 || codeUnit == 0x202f;
}

bool _isDigit(int codeUnit) {
  return codeUnit >= 0x30 && codeUnit <= 0x39;
}
