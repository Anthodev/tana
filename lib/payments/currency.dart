import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

/// The single currency used for every monetary value in the ledger.
///
/// This is independent of the UI locale: the selected currency stays the
/// same when the language changes, and amounts are never relabelled without
/// a conversion through [FxRate.convert].
enum LedgerCurrency {
  eur(code: 'EUR', symbol: '€', digits: 2),
  usd(code: 'USD', symbol: r'$', digits: 2),
  gbp(code: 'GBP', symbol: '£', digits: 2),
  jpy(code: 'JPY', symbol: '¥', digits: 0);

  const LedgerCurrency({
    required this.code,
    required this.symbol,
    required this.digits,
  });

  /// Uppercase ISO 4217 code, for example `EUR`.
  final String code;

  /// Currency symbol shown next to amounts in this currency.
  final String symbol;

  /// Minor units per major unit, as a power of ten: cents for EUR, USD and
  /// GBP, whole yen for JPY.
  final int digits;
}

final BigInt _maxInt64 = BigInt.parse('9223372036854775807');
final List<BigInt> _powersOfTen = [BigInt.one];

BigInt _pow10(int exponent) {
  while (_powersOfTen.length <= exponent) {
    _powersOfTen.add(_powersOfTen.last * BigInt.from(10));
  }
  return _powersOfTen[exponent];
}

/// One published reference-rate publication, expressed as its two ECB legs.
///
/// The ECB quotes every currency against the euro, so a leg is the price of
/// one euro in that currency: EUR itself has the implicit leg `1`, USD
/// `1.0597` means 1 EUR = 1.0597 USD on that date. A cross rate such as
/// USD to JPY is therefore [targetRate] / [sourceRate], computed exactly
/// from both legs in [convert] instead of through a rounded intermediate.
///
/// [date] is a civil date in UTC (time components are dropped). These are
/// published reference rates, not live tradable quotes.
final class FxRate {
  FxRate({
    required DateTime date,
    required String sourceRate,
    required String targetRate,
  }) : date = DateTime.utc(date.year, date.month, date.day),
       sourceRate = _validatedRate(sourceRate, 'sourceRate'),
       targetRate = _validatedRate(targetRate, 'targetRate');

  /// Publication date as a civil UTC date.
  final DateTime date;

  /// ECB decimal leg for the source currency (`1` for EUR).
  final String sourceRate;

  /// ECB decimal leg for the target currency (`1` for EUR).
  final String targetRate;

  /// Converts a positive [amount] in minor units of [from] to minor units
  /// of [to] with exact rational arithmetic and half-up rounding to the
  /// smallest unit of [to]:
  ///
  /// `amount * targetRate / sourceRate * 10^(to.digits - from.digits)`
  ///
  /// Throws a [RangeError] when [amount] is not positive, when the result
  /// rounds to zero minor units, or when it does not fit in a 64-bit
  /// integer. Callers treat that as an unrepresentable conversion and must
  /// leave the ledger unchanged.
  int convert(int amount, LedgerCurrency from, LedgerCurrency to) {
    if (amount <= 0) {
      throw RangeError.value(
        amount,
        'amount',
        'Must be a positive number of minor units.',
      );
    }
    final source = _parseRate(sourceRate, 'sourceRate');
    final target = _parseRate(targetRate, 'targetRate');
    // result = amount * target / source, with each leg scaled by its own
    // fractional digits and the amount rescaled between minor units.
    final shift =
        source.fractionDigits + to.digits - target.fractionDigits - from.digits;
    var numerator = BigInt.from(amount) * target.numerator;
    var denominator = source.numerator;
    if (shift >= 0) {
      numerator *= _pow10(shift);
    } else {
      denominator *= _pow10(-shift);
    }
    var result = numerator ~/ denominator;
    final remainder = numerator % denominator;
    if (remainder * BigInt.two >= denominator) {
      result += BigInt.one;
    }
    if (result == BigInt.zero) {
      throw RangeError.value(
        amount,
        'amount',
        'Converts to zero ${to.code} minor units.',
      );
    }
    if (result > _maxInt64) {
      throw RangeError.value(
        amount,
        'amount',
        'Conversion overflows a 64-bit integer.',
      );
    }
    return result.toInt();
  }

  @override
  bool operator ==(Object other) =>
      other is FxRate &&
      other.date == date &&
      other.sourceRate == sourceRate &&
      other.targetRate == targetRate;

  @override
  int get hashCode => Object.hash(date, sourceRate, targetRate);

  @override
  String toString() =>
      'FxRate(date: $date, sourceRate: $sourceRate, targetRate: $targetRate)';
}

/// A source of published reference rates for one currency pair.
abstract interface class FxProvider {
  /// Returns every published rate for [from] to [to], sorted ascending by
  /// publication date. Fails as a whole when any required publication is
  /// unavailable or malformed.
  Future<List<FxRate>> fetch(LedgerCurrency from, LedgerCurrency to);
}

/// Fetches the ECB's static daily reference-rate history, and nothing else.
///
/// The only request is a credential-free `GET` of the fixed
/// `eurofxref-hist.xml` document: no ledger amounts, names, dates or any
/// other user data are sent, and the URL carries no query. The response is
/// size-bounded, timed out, never redirected, and read uncompressed so a
/// hostile or broken endpoint cannot expand it past the bound. Parsing runs
/// in a worker isolate (via [compute]) and is validated strictly: a missing
/// leg on any published day, a malformed rate or date, a duplicated day or
/// currency, or truncated XML fails the whole fetch instead of returning a
/// partial series (fail closed).
///
/// Rates are the European Central Bank's published reference rates for the
/// covered dates. They are not live quotes and will differ slightly from
/// tradable rates.
final class EcbProvider implements FxProvider {
  const EcbProvider({
    this._fetchBytes,
    this._timeout = _defaultTimeout,
    this._maxBytes = _defaultMaxBytes,
  });

  static const _defaultTimeout = Duration(seconds: 20);
  static const _defaultMaxBytes = 16 * 1024 * 1024;
  static final Uri _endpoint = Uri.parse(
    'https://www.ecb.europa.eu/stats/eurofxref/eurofxref-hist.xml',
  );

  /// Test seam with the same shape as the dashboard-icons client. When set,
  /// it replaces the real HTTP read entirely (no socket is opened).
  final Future<Uint8List> Function(Uri uri, int limit)? _fetchBytes;
  final Duration _timeout;
  final int _maxBytes;

  @override
  Future<List<FxRate>> fetch(LedgerCurrency from, LedgerCurrency to) async {
    if (_maxBytes <= 0) {
      throw ArgumentError.value(_maxBytes, 'maxBytes', 'Must be positive.');
    }
    if (_timeout <= Duration.zero) {
      throw ArgumentError.value(_timeout, 'timeout', 'Must be positive.');
    }
    return _load(from, to).timeout(_timeout);
  }

  Future<List<FxRate>> _load(LedgerCurrency from, LedgerCurrency to) async {
    final fetch = _fetchBytes;
    final bytes = fetch != null
        ? await fetch(_endpoint, _maxBytes)
        : await _httpGet(_endpoint, _maxBytes);
    if (bytes.length > _maxBytes) {
      throw const FormatException('ECB response exceeds size limit');
    }
    // Throws FormatException on invalid UTF-8.
    final xml = utf8.decode(bytes);
    return compute(_parseEuroFxRefHist, (xml, from.code, to.code));
  }

  Future<Uint8List> _httpGet(Uri uri, int limit) async {
    final client = HttpClient()
      ..autoUncompress = false
      ..userAgent = null
      ..connectionTimeout = _timeout;
    try {
      return await _receive(client, uri, limit).timeout(_timeout);
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> _receive(
    HttpClient client,
    Uri uri,
    int limit,
  ) async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('ECB HTTP ${response.statusCode}', uri: uri);
    }
    if (response.contentLength > limit) {
      throw const FormatException('ECB response exceeds size limit');
    }
    final body = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (chunk.length > limit - body.length) {
        throw const FormatException('ECB response exceeds size limit');
      }
      body.add(chunk);
    }
    return body.takeBytes();
  }
}

// ---------------------------------------------------------------------------
// Validated ECB history parsing. This runs in a worker isolate; it is a
// single forward pass over the document and only extracts the two requested
// legs, while still validating every Cube it walks past.
// ---------------------------------------------------------------------------

const _maxPublishedDays = 20000;

List<FxRate> _parseEuroFxRefHist(
  (String xml, String sourceCode, String targetCode) args,
) {
  final (xml, sourceCode, targetCode) = args;
  return _EuroFxRefParser(xml, sourceCode, targetCode).run();
}

enum _CubeKind { other, wrapper, day, currency }

final class _OpenTag {
  const _OpenTag(this.name, this.kind);

  final String name;
  final _CubeKind kind;
}

final class _EuroFxRefParser {
  _EuroFxRefParser(this.xml, this.sourceCode, this.targetCode);

  final String xml;
  final String sourceCode;
  final String targetCode;

  final List<FxRate> _results = [];
  final List<_OpenTag> _stack = [];
  final Set<int> _seenDates = {};
  Set<String> _seenCurrencies = {};
  DateTime? _currentDate;
  String? _currentSourceRate;
  String? _currentTargetRate;
  bool _seenWrapper = false;
  bool _seenElement = false;

  List<FxRate> run() {
    var index = 0;
    while (true) {
      final start = xml.indexOf('<', index);
      if (start < 0) break;
      final end = _findTagEnd(start);
      _handleTag(xml.substring(start + 1, end));
      index = end + 1;
    }
    if (_stack.isNotEmpty) {
      throw const FormatException('Truncated ECB feed: unclosed element');
    }
    if (_results.isEmpty) {
      throw const FormatException('ECB feed contains no reference rates');
    }
    _results.sort((a, b) => a.date.compareTo(b.date));
    return List.unmodifiable(_results);
  }

  int _findTagEnd(int start) {
    var quote = 0;
    for (var i = start + 1; i < xml.length; i++) {
      final unit = xml.codeUnitAt(i);
      if (quote != 0) {
        if (unit == quote) quote = 0;
        continue;
      }
      if (unit == 0x22 || unit == 0x27) {
        quote = unit;
      } else if (unit == 0x3e) {
        return i;
      } else if (unit == 0x3c) {
        throw const FormatException('Unexpected < inside a tag in ECB feed');
      }
    }
    throw const FormatException('Unterminated tag in ECB feed');
  }

  void _handleTag(String inner) {
    if (inner.isEmpty) {
      throw const FormatException('Empty tag in ECB feed');
    }
    final first = inner.codeUnitAt(0);
    if (first == 0x3f) {
      // XML declaration / processing instruction: only before the document
      // element, and it must be properly terminated with ?>.
      if (_seenElement || !inner.trimRight().endsWith('?')) {
        throw const FormatException('Misplaced XML declaration in ECB feed');
      }
      return;
    }
    if (first == 0x21) {
      // Comments, DOCTYPE and entity declarations are not part of this feed;
      // refusing them also refuses DTD-based attacks outright.
      throw const FormatException('Unsupported markup in ECB feed');
    }
    if (first == 0x2f) {
      _handleClosingTag(inner.substring(1));
      return;
    }
    _seenElement = true;
    _handleOpeningTag(inner);
  }

  void _handleClosingTag(String rest) {
    final trimmed = rest.trim();
    final name = _tagNameToken(trimmed);
    if (trimmed.substring(name.length).trim().isNotEmpty) {
      throw const FormatException('Malformed closing tag in ECB feed');
    }
    if (_stack.isEmpty || _stack.last.name != name) {
      throw FormatException('Mismatched closing tag $name in ECB feed');
    }
    final closed = _stack.removeLast();
    if (closed.kind == _CubeKind.day) {
      _finishDay();
    }
  }

  void _handleOpeningTag(String inner) {
    var body = inner;
    var selfClosing = false;
    final trimmedRight = body.trimRight();
    if (trimmedRight.endsWith('/')) {
      selfClosing = true;
      body = trimmedRight.substring(0, trimmedRight.length - 1);
    }
    final name = _tagNameToken(body);
    if (!_isValidTagName(name)) {
      throw FormatException('Invalid element name $name in ECB feed');
    }
    final attributes = _parseAttributes(body, name.length);
    final isCube = name.substring(name.lastIndexOf(':') + 1) == 'Cube';
    if (!isCube) {
      if (_currentDate != null) {
        throw const FormatException('Unexpected element inside a Cube day');
      }
      if (!selfClosing) _stack.add(_OpenTag(name, _CubeKind.other));
      return;
    }
    if (attributes.isEmpty) {
      if (selfClosing || _currentDate != null || _seenWrapper) {
        throw const FormatException('Misplaced wrapper Cube in ECB feed');
      }
      _seenWrapper = true;
      _stack.add(_OpenTag(name, _CubeKind.wrapper));
      return;
    }
    if (attributes.containsKey('time')) {
      if (attributes.length != 1 || selfClosing || _currentDate != null) {
        throw const FormatException('Malformed day Cube in ECB feed');
      }
      final date = _parseCivilDate(attributes['time']!);
      final key = date.year * 10000 + date.month * 100 + date.day;
      if (!_seenDates.add(key)) {
        throw FormatException('Duplicate publication date $key in ECB feed');
      }
      if (_seenDates.length > _maxPublishedDays) {
        throw const FormatException('ECB feed exceeds publication limit');
      }
      _currentDate = date;
      _seenCurrencies = {};
      _currentSourceRate = null;
      _currentTargetRate = null;
      _stack.add(_OpenTag(name, _CubeKind.day));
      return;
    }
    if (attributes.containsKey('currency') || attributes.containsKey('rate')) {
      if (attributes.length != 2 ||
          !attributes.containsKey('currency') ||
          !attributes.containsKey('rate')) {
        throw const FormatException('Malformed currency Cube in ECB feed');
      }
      final date = _currentDate;
      if (date == null || _stack.isEmpty || _stack.last.kind != _CubeKind.day) {
        throw const FormatException('Currency Cube outside a day in ECB feed');
      }
      final code = attributes['currency']!;
      if (!_isCurrencyCode(code)) {
        throw FormatException('Invalid currency code $code in ECB feed');
      }
      if (!_seenCurrencies.add(code)) {
        throw FormatException('Duplicate $code rate for $date in ECB feed');
      }
      final rate = attributes['rate']!;
      if (!_isDecimalRate(rate)) {
        throw FormatException('Invalid $code rate "$rate" in ECB feed');
      }
      if (code == sourceCode) _currentSourceRate = rate;
      if (code == targetCode) _currentTargetRate = rate;
      if (!selfClosing) _stack.add(_OpenTag(name, _CubeKind.currency));
      return;
    }
    throw const FormatException('Unexpected attributes on Cube in ECB feed');
  }

  void _finishDay() {
    final date = _currentDate!;
    final source = _legFor(sourceCode, _currentSourceRate, date);
    final target = _legFor(targetCode, _currentTargetRate, date);
    _results.add(FxRate(date: date, sourceRate: source, targetRate: target));
    _currentDate = null;
    _seenCurrencies = {};
    _currentSourceRate = null;
    _currentTargetRate = null;
  }

  String _legFor(String code, String? leg, DateTime date) {
    if (code == LedgerCurrency.eur.code) return '1';
    if (leg == null) {
      throw FormatException(
        'Missing $code reference rate for '
        '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')} in ECB feed',
      );
    }
    return leg;
  }

  Map<String, String> _parseAttributes(String body, int start) {
    final attributes = <String, String>{};
    var i = start;
    while (true) {
      while (i < body.length && _isSpace(body.codeUnitAt(i))) {
        i++;
      }
      if (i >= body.length) return attributes;
      final nameStart = i;
      while (i < body.length && _isNameChar(body.codeUnitAt(i))) {
        i++;
      }
      if (i == nameStart) {
        throw const FormatException('Malformed attribute in ECB feed');
      }
      final name = body.substring(nameStart, i);
      while (i < body.length && _isSpace(body.codeUnitAt(i))) {
        i++;
      }
      if (i >= body.length || body.codeUnitAt(i) != 0x3d) {
        throw const FormatException('Attribute without value in ECB feed');
      }
      i++;
      while (i < body.length && _isSpace(body.codeUnitAt(i))) {
        i++;
      }
      if (i >= body.length) {
        throw const FormatException('Attribute without value in ECB feed');
      }
      final quote = body.codeUnitAt(i);
      if (quote != 0x22 && quote != 0x27) {
        throw const FormatException('Unquoted attribute value in ECB feed');
      }
      final valueEnd = body.indexOf(String.fromCharCode(quote), i + 1);
      if (valueEnd < 0) {
        throw const FormatException('Unterminated attribute value in ECB feed');
      }
      final value = body.substring(i + 1, valueEnd);
      if (value.contains('<')) {
        throw const FormatException('Invalid attribute value in ECB feed');
      }
      if (attributes.containsKey(name)) {
        throw FormatException('Duplicate attribute $name in ECB feed');
      }
      attributes[name] = value;
      i = valueEnd + 1;
    }
  }
}

String _tagNameToken(String text) {
  var end = 0;
  while (end < text.length && !_isSpace(text.codeUnitAt(end))) {
    end++;
  }
  return text.substring(0, end);
}

bool _isSpace(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0a || unit == 0x0d;

bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

bool _isNameStart(int unit) =>
    (unit >= 0x41 && unit <= 0x5a) ||
    (unit >= 0x61 && unit <= 0x7a) ||
    unit == 0x5f ||
    unit == 0x3a;

bool _isNameChar(int unit) =>
    _isNameStart(unit) || _isDigit(unit) || unit == 0x2d || unit == 0x2e;

bool _isValidTagName(String name) {
  if (name.isEmpty || !_isNameStart(name.codeUnitAt(0))) return false;
  for (var i = 1; i < name.length; i++) {
    if (!_isNameChar(name.codeUnitAt(i))) return false;
  }
  return true;
}

bool _isCurrencyCode(String code) {
  if (code.length != 3) return false;
  for (var i = 0; i < code.length; i++) {
    final unit = code.codeUnitAt(i);
    if (unit < 0x41 || unit > 0x5a) return false;
  }
  return true;
}

/// True for a plain positive decimal such as `1`, `0.83448` or `172.23`:
/// digits with at most one fractional part, no sign, exponent or grouping,
/// and a non-zero value. The length bound keeps conversion arithmetic small.
bool _isDecimalRate(String value) {
  if (value.isEmpty || value.length > 32) return false;
  var fractionDigits = 0;
  var seenDot = false;
  var seenDigit = false;
  var seenNonZero = false;
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (_isDigit(unit)) {
      seenDigit = true;
      if (unit != 0x30) seenNonZero = true;
      if (seenDot) fractionDigits++;
    } else if (unit == 0x2e) {
      if (seenDot || i == 0) return false;
      seenDot = true;
    } else {
      return false;
    }
  }
  return seenDigit && seenNonZero && (!seenDot || fractionDigits > 0);
}

String _validatedRate(String value, String name) {
  if (!_isDecimalRate(value)) {
    throw FormatException(
      'Invalid $name "$value": expected a positive decimal',
    );
  }
  return value;
}

({BigInt numerator, int fractionDigits}) _parseRate(String value, String name) {
  if (!_isDecimalRate(value)) {
    throw FormatException(
      'Invalid $name "$value": expected a positive decimal',
    );
  }
  final dot = value.indexOf('.');
  if (dot < 0) return (numerator: BigInt.parse(value), fractionDigits: 0);
  final digits = value.substring(0, dot) + value.substring(dot + 1);
  return (
    numerator: BigInt.parse(digits),
    fractionDigits: value.length - dot - 1,
  );
}

DateTime _parseCivilDate(String value) {
  bool digits(int from, int to) {
    for (var i = from; i < to; i++) {
      if (!_isDigit(value.codeUnitAt(i))) return false;
    }
    return true;
  }

  if (value.length != 10 ||
      value.codeUnitAt(4) != 0x2d ||
      value.codeUnitAt(7) != 0x2d ||
      !digits(0, 4) ||
      !digits(5, 7) ||
      !digits(8, 10)) {
    throw FormatException('Invalid publication date "$value" in ECB feed');
  }
  final year = int.parse(value.substring(0, 4));
  final month = int.parse(value.substring(5, 7));
  final day = int.parse(value.substring(8, 10));
  if (year < 1 || month < 1 || month > 12) {
    throw FormatException('Invalid publication date "$value" in ECB feed');
  }
  final leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
  const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
  if (day < 1 || day > maxDay) {
    throw FormatException('Invalid publication date "$value" in ECB feed');
  }
  return DateTime.utc(year, month, day);
}
