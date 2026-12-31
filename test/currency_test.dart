import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tana/payments/currency.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  FxRate fxRate(String sourceRate, String targetRate) => FxRate(
    date: DateTime.utc(2026, 12, 30),
    sourceRate: sourceRate,
    targetRate: targetRate,
  );

  group('LedgerCurrency', () {
    test('exposes code, symbol and minor-unit digits in declared order', () {
      expect(LedgerCurrency.values, [
        LedgerCurrency.eur,
        LedgerCurrency.usd,
        LedgerCurrency.gbp,
        LedgerCurrency.jpy,
      ]);
      expect(LedgerCurrency.values.map((currency) => currency.code), [
        'EUR',
        'USD',
        'GBP',
        'JPY',
      ]);
      expect(LedgerCurrency.eur.symbol, '€');
      expect(LedgerCurrency.usd.symbol, r'$');
      expect(LedgerCurrency.gbp.symbol, '£');
      expect(LedgerCurrency.jpy.symbol, '¥');
      expect(LedgerCurrency.eur.digits, 2);
      expect(LedgerCurrency.usd.digits, 2);
      expect(LedgerCurrency.gbp.digits, 2);
      expect(LedgerCurrency.jpy.digits, 0);
    });
  });

  group('FxRate conversion', () {
    test('normalizes the date to a civil UTC date and compares by value', () {
      final rate = FxRate(
        date: DateTime(2026, 12, 30, 23, 59),
        sourceRate: '1',
        targetRate: '1.10',
      );
      expect(rate.date, DateTime.utc(2026, 12, 30));
      expect(rate.date.isUtc, isTrue);
      expect(rate, fxRate('1', '1.10'));
      expect(rate.hashCode, fxRate('1', '1.10').hashCode);
      expect(rate, isNot(fxRate('1.10', '1')));
    });

    test('converts EUR to USD and back using the single ECB leg', () {
      expect(
        fxRate(
          '1',
          '1.10',
        ).convert(10000, LedgerCurrency.eur, LedgerCurrency.usd),
        11000,
      );
      expect(
        fxRate(
          '1.10',
          '1',
        ).convert(11000, LedgerCurrency.usd, LedgerCurrency.eur),
        10000,
      );
    });

    test('converts a cross rate exactly from both legs', () {
      // $100.00 at USD leg 1.10 / GBP leg 0.85 is £77.2727..., i.e. 7727p.
      expect(
        fxRate(
          '1.10',
          '0.85',
        ).convert(10000, LedgerCurrency.usd, LedgerCurrency.gbp),
        7727,
      );
      // ¥10,000 at JPY leg 172.23 / USD leg 1.0597 is $61.53.
      expect(
        fxRate(
          '172.23',
          '1.0597',
        ).convert(10000, LedgerCurrency.jpy, LedgerCurrency.usd),
        6153,
      );
    });

    test('does not round the cross rate before converting', () {
      // Exact legs 1.0597 / 172.23 give 1499 JPY for $9.22. Rounding the
      // cross rate to 162.5271 first would give 1498 JPY instead.
      expect(
        fxRate(
          '1.0597',
          '172.23',
        ).convert(922, LedgerCurrency.usd, LedgerCurrency.jpy),
        1499,
      );
      expect(
        fxRate(
          '1.0597',
          '172.23',
        ).convert(10000, LedgerCurrency.usd, LedgerCurrency.jpy),
        16253,
      );
    });

    test('rounds half-up to the destination minor unit, JPY included', () {
      // €1.00 at 160.5 JPY/EUR is exactly 160.5 yen: the tie rounds up.
      expect(
        fxRate(
          '1',
          '160.5',
        ).convert(100, LedgerCurrency.eur, LedgerCurrency.jpy),
        161,
      );
      // And 161 yen back is €1.0031...: 100 cents.
      expect(
        fxRate(
          '160.5',
          '1',
        ).convert(161, LedgerCurrency.jpy, LedgerCurrency.eur),
        100,
      );
      // €1.00 at 1.005 USD/EUR is exactly 100.5 cents: the tie rounds up,
      // which binary floating point would get wrong.
      expect(
        fxRate(
          '1',
          '1.005',
        ).convert(100, LedgerCurrency.eur, LedgerCurrency.usd),
        101,
      );
    });

    test('identity conversions keep the amount', () {
      expect(
        fxRate('1', '1').convert(12345, LedgerCurrency.eur, LedgerCurrency.eur),
        12345,
      );
      expect(
        fxRate(
          '1.10',
          '1.10',
        ).convert(12345, LedgerCurrency.usd, LedgerCurrency.usd),
        12345,
      );
      expect(
        fxRate(
          '172.23',
          '172.23',
        ).convert(10000, LedgerCurrency.jpy, LedgerCurrency.jpy),
        10000,
      );
    });

    test(
      'rejects zero, negative and zero-result amounts as unrepresentable',
      () {
        final rate = fxRate('1', '1.10');
        expect(
          () => rate.convert(0, LedgerCurrency.eur, LedgerCurrency.usd),
          throwsRangeError,
        );
        expect(
          () => rate.convert(-100, LedgerCurrency.eur, LedgerCurrency.usd),
          throwsRangeError,
        );
        // 1 yen at 300 JPY/EUR is a third of a euro cent: rounds to zero.
        expect(
          () => fxRate(
            '300',
            '1',
          ).convert(1, LedgerCurrency.jpy, LedgerCurrency.eur),
          throwsRangeError,
        );
      },
    );

    test('rejects results that overflow a 64-bit integer', () {
      expect(
        () => fxRate(
          '1',
          '2',
        ).convert(9223372036854775807, LedgerCurrency.eur, LedgerCurrency.usd),
        throwsRangeError,
      );
      expect(
        () => fxRate(
          '1',
          '999999999999',
        ).convert(9223372036854775807, LedgerCurrency.eur, LedgerCurrency.usd),
        throwsRangeError,
      );
    });

    test('rejects malformed or non-positive rate legs', () {
      for (final bad in [
        '0',
        '0.000',
        '-1.1',
        '+1.1',
        '1,10',
        '',
        'abc',
        '1.1.1',
        '1e3',
        '.5',
        '5.',
        ' 1.1',
        '1.1 ',
      ]) {
        expect(
          () => fxRate(bad, '1'),
          throwsFormatException,
          reason: 'sourceRate "$bad"',
        );
        expect(
          () => fxRate('1', bad),
          throwsFormatException,
          reason: 'targetRate "$bad"',
        );
      }
    });
  });

  group('EcbProvider parsing', () {
    test('returns the full requested series sorted ascending', () async {
      final requests = <Uri>[];
      final provider = _provider(_feed(_days), requests: requests);

      final eurUsd = await provider.fetch(
        LedgerCurrency.eur,
        LedgerCurrency.usd,
      );
      expect(requests, [
        Uri.parse(
          'https://www.ecb.europa.eu/stats/eurofxref/eurofxref-hist.xml',
        ),
      ]);
      expect(eurUsd.map((rate) => rate.date), [
        DateTime.utc(2026, 12, 28),
        DateTime.utc(2026, 12, 29),
        DateTime.utc(2026, 12, 30),
      ]);
      expect(eurUsd.map((rate) => rate.sourceRate), ['1', '1', '1']);
      expect(eurUsd.map((rate) => rate.targetRate), [
        '1.0677',
        '1.0662',
        '1.0597',
      ]);

      final usdJpy = await provider.fetch(
        LedgerCurrency.usd,
        LedgerCurrency.jpy,
      );
      expect(usdJpy.map((rate) => (rate.sourceRate, rate.targetRate)), [
        ('1.0677', '173.58'),
        ('1.0662', '173.57'),
        ('1.0597', '172.23'),
      ]);

      final gbpEur = await provider.fetch(
        LedgerCurrency.gbp,
        LedgerCurrency.eur,
      );
      expect(gbpEur.map((rate) => rate.targetRate), ['1', '1', '1']);
      expect(gbpEur.map((rate) => rate.sourceRate), [
        '0.83538',
        '0.83415',
        '0.83448',
      ]);

      final usdUsd = await provider.fetch(
        LedgerCurrency.usd,
        LedgerCurrency.usd,
      );
      expect(usdUsd.map((rate) => rate.sourceRate), [
        '1.0677',
        '1.0662',
        '1.0597',
      ]);
      expect(usdUsd.map((rate) => rate.targetRate), [
        '1.0677',
        '1.0662',
        '1.0597',
      ]);
    });

    test('tolerates whitespace, attribute order and single quotes', () async {
      const xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">
  <gesmes:subject>Reference rates</gesmes:subject>
  <gesmes:Sender>
    <gesmes:name>European Central Bank</gesmes:name>
  </gesmes:Sender>
  <Cube>
    <Cube time='2026-12-30'>
      <Cube rate='1.10' currency='USD' />
      <Cube currency = "JPY" rate = "160.5" />
    </Cube>
  </Cube>
</gesmes:Envelope>
''';
      final rates = await _provider(xml)
          .fetch(LedgerCurrency.eur, LedgerCurrency.jpy);
      expect(rates, [
        FxRate(
          date: DateTime.utc(2026, 12, 30),
          sourceRate: '1',
          targetRate: '160.5',
        ),
      ]);
    });

    test('fails the whole fetch when a requested leg is missing', () async {
      final days = [
        ('2026-12-30', [('USD', '1.0597')]),
        ('2026-12-29', [('USD', '1.0662'), ('JPY', '173.57')]),
      ];
      final provider = _provider(_feed(days));
      await expectLater(
        provider.fetch(LedgerCurrency.eur, LedgerCurrency.jpy),
        throwsFormatException,
      );
      await expectLater(
        provider.fetch(LedgerCurrency.jpy, LedgerCurrency.gbp),
        throwsFormatException,
      );
      // A pair whose legs are present on every day still succeeds.
      expect(
        await provider.fetch(LedgerCurrency.eur, LedgerCurrency.usd),
        hasLength(2),
      );
    });

    final malformed = <String, String>{
      'empty body': '',
      'html error page': '<html><body>Service unavailable</body></html>',
      'invalid rate': _feed([
        ('2026-12-30', [('USD', 'abc')]),
      ]),
      'zero rate': _feed([
        ('2026-12-30', [('USD', '0')]),
      ]),
      'negative rate': _feed([
        ('2026-12-30', [('USD', '-1.10')]),
      ]),
      'rate with comma': _feed([
        ('2026-12-30', [('USD', '1,10')]),
      ]),
      'malformed unrequested rate': _feed([
        ('2026-12-30', [('USD', '1.10'), ('CHF', 'bogus')]),
      ]),
      'impossible date': _feed([
        ('2026-02-30', [('USD', '1.10')]),
      ]),
      'month out of range': _feed([
        ('2026-13-01', [('USD', '1.10')]),
      ]),
      'wrong date shape': _feed([
        ('30/12/2026', [('USD', '1.10')]),
      ]),
      'duplicate publication date': _feed([
        ('2026-12-30', [('USD', '1.10')]),
        ('2026-12-30', [('USD', '1.20')]),
      ]),
      'duplicate currency in one day': _feed([
        ('2026-12-30', [('USD', '1.10'), ('USD', '1.20')]),
      ]),
      'lowercase currency code': _feed([
        ('2026-12-30', [('usd', '1.10')]),
      ]),
      'truncated document': _feed(_days).substring(0, _feed(_days).length - 25),
      'cut off mid-tag': '${_feed(_days)}<Cube time="2026-12-3',
      'duplicate attribute': _feed(_days).replaceFirst(
        '<Cube currency="USD" rate="1.0597"/>',
        '<Cube currency="USD" currency="JPY" rate="1.0597"/>',
      ),
      'unexpected currency attribute': _feed(_days).replaceFirst(
        '<Cube currency="USD" rate="1.0597"/>',
        '<Cube currency="USD" rate="1.0597" unit="x"/>',
      ),
      'mismatched closing tag': _feed(_days)
          .replaceFirst('</gesmes:Envelope>', '</Cube></gesmes:Envelope>'),
      'comment markup': _feed(_days)
          .replaceFirst('<Cube>', '<!-- rates --><Cube>'),
    };
    for (final entry in malformed.entries) {
      test('rejects malformed feed: ${entry.key}', () async {
        await expectLater(
          _provider(entry.value).fetch(LedgerCurrency.eur, LedgerCurrency.usd),
          throwsFormatException,
        );
      });
    }

    test('rejects invalid UTF-8', () async {
      final provider = EcbProvider(
        fetchBytes: (_, _) async => Uint8List.fromList([0xff, 0xfe, 0x3c]),
      );
      await expectLater(
        provider.fetch(LedgerCurrency.eur, LedgerCurrency.usd),
        throwsFormatException,
      );
    });

    test('enforces the byte bound on the fetched body', () async {
      int? seenLimit;
      final provider = EcbProvider(
        maxBytes: 8,
        fetchBytes: (uri, limit) async {
          seenLimit = limit;
          return Uint8List.fromList(utf8.encode(_feed(_days)));
        },
      );
      await expectLater(
        provider.fetch(LedgerCurrency.eur, LedgerCurrency.usd),
        throwsFormatException,
      );
      expect(seenLimit, 8);
    });

    test('times out a hung fetch instead of waiting forever', () async {
      final provider = EcbProvider(
        timeout: const Duration(milliseconds: 30),
        fetchBytes: (_, _) async {
          await Future.delayed(const Duration(milliseconds: 150));
          return Uint8List.fromList(utf8.encode(_feed(_days)));
        },
      );
      await expectLater(
        provider.fetch(LedgerCurrency.eur, LedgerCurrency.usd),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('rejects non-positive timeout and size bound', () async {
      await expectLater(
        EcbProvider(timeout: Duration.zero)
            .fetch(LedgerCurrency.eur, LedgerCurrency.usd),
        throwsArgumentError,
      );
      await expectLater(
        EcbProvider(maxBytes: 0).fetch(LedgerCurrency.eur, LedgerCurrency.usd),
        throwsArgumentError,
      );
    });
  });

  group('EcbProvider HTTP', () {
    test('sends only the fixed static request and rejects redirects', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final paths = <String>[];
      final queries = <String>[];
      final authorizations = <String?>[];
      final cookies = <String?>[];
      final userAgents = <String?>[];
      server.listen((request) async {
        paths.add(request.uri.path);
        queries.add(request.uri.query);
        authorizations.add(
          request.headers.value(HttpHeaders.authorizationHeader),
        );
        cookies.add(request.headers.value(HttpHeaders.cookieHeader));
        userAgents.add(request.headers.value(HttpHeaders.userAgentHeader));
        final response = request.response;
        if (paths.length == 1) {
          response.statusCode = HttpStatus.found;
          response.headers.set(HttpHeaders.locationHeader, '/elsewhere');
        } else {
          // Far larger than the 64-byte bound configured below.
          response.write(_feed(_days));
        }
        await response.close();
      });

      await HttpOverrides.runWithHttpOverrides(() async {
        const provider = EcbProvider(maxBytes: 64);
        await expectLater(
          provider.fetch(LedgerCurrency.eur, LedgerCurrency.usd),
          throwsA(isA<HttpException>()),
        );
        await expectLater(
          provider.fetch(LedgerCurrency.eur, LedgerCurrency.usd),
          throwsFormatException,
        );
      }, _LoopbackOverrides(server));

      expect(paths, [
        '/stats/eurofxref/eurofxref-hist.xml',
        '/stats/eurofxref/eurofxref-hist.xml',
      ]);
      expect(queries, ['', '']);
      expect(authorizations, [null, null]);
      expect(cookies, [null, null]);
      expect(userAgents, [null, null]);
    });
  });
}

typedef _Day = (String, List<(String, String)>);

final _days = <_Day>[
  (
    '2026-12-30',
    [
      ('USD', '1.0597'),
      ('JPY', '172.23'),
      ('GBP', '0.83448'),
      ('CHF', '0.921'),
    ],
  ),
  (
    '2026-12-29',
    [
      ('USD', '1.0662'),
      ('JPY', '173.57'),
      ('GBP', '0.83415'),
      ('CHF', '0.9242'),
    ],
  ),
  (
    '2026-12-28',
    [
      ('USD', '1.0677'),
      ('JPY', '173.58'),
      ('GBP', '0.83538'),
      ('CHF', '0.9237'),
    ],
  ),
];

String _feed(List<_Day> days) {
  final cubes = days
      .map(
        (day) =>
            '<Cube time="${day.$1}">'
            '${day.$2.map((row) => '<Cube currency="${row.$1}" rate="${row.$2}"/>').join()}'
            '</Cube>',
      )
      .join();
  return '<?xml version="1.0" encoding="UTF-8"?>'
      '<gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" '
      'xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">'
      '<gesmes:subject>Reference rates</gesmes:subject>'
      '<gesmes:Sender><gesmes:name>European Central Bank</gesmes:name></gesmes:Sender>'
      '<Cube>$cubes</Cube>'
      '</gesmes:Envelope>';
}

EcbProvider _provider(
  String xml, {
  List<Uri>? requests,
  Duration? timeout,
  int? maxBytes,
}) {
  return EcbProvider(
    timeout: timeout ?? const Duration(seconds: 20),
    maxBytes: maxBytes ?? 16 * 1024 * 1024,
    fetchBytes: (uri, limit) async {
      requests?.add(uri);
      return Uint8List.fromList(utf8.encode(xml));
    },
  );
}

final class _LoopbackOverrides extends HttpOverrides {
  _LoopbackOverrides(this.server);

  final HttpServer server;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _LoopbackClient(super.createHttpClient(context), server.port);
}

final class _LoopbackClient implements HttpClient {
  _LoopbackClient(this._delegate, this._port);

  final HttpClient _delegate;
  final int _port;

  @override
  set autoUncompress(bool value) => _delegate.autoUncompress = value;

  @override
  set userAgent(String? value) => _delegate.userAgent = value;

  @override
  set connectionTimeout(Duration? value) => _delegate.connectionTimeout = value;

  @override
  Future<HttpClientRequest> getUrl(Uri url) => _delegate.getUrl(
    url.replace(scheme: 'http', host: '127.0.0.1', port: _port),
  );

  @override
  void close({bool force = false}) => _delegate.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
