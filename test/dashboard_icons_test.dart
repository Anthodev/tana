import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tana/payments/dashboard_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('search stays local and downloading returns the original PNG', () async {
    final png = await File('assets/source_logos/jellyfin-mark.png').readAsBytes();
    final requests = <(Uri, int)>[];
    final client = DashboardIconsClient(fetch: (uri, limit) async {
      requests.add((uri, limit));
      return uri.path.endsWith('.json')
          ? _jsonBytes({'jellyfin': {'aliases': ['My Media']}})
          : png;
    });
    final catalog = await client.load();
    expect(catalog.search('a private query/with?punctuation'), isEmpty);
    final icon = catalog.search(' MY--MEDIA ').single;
    expect(icon.id, 'dashboard-icons:jellyfin');
    expect(icon.name, 'Jellyfin');
    expect(requests, [(_cdn('metadata.json'), 2 * 1024 * 1024)]);

    expect(await client.download(icon), orderedEquals(png));
    expect(requests, [
      (_cdn('metadata.json'), 2 * 1024 * 1024),
      (_cdn('png/jellyfin.png'), 512 * 1024),
    ]);
  });

  test('search folds all text fields, ranks exact matches, and caps results', () async {
    final catalog = await DashboardIconsClient(fetch: (_, _) async => _jsonBytes({
      for (var i = 0; i < 40; i++) 'media-$i': {},
      'jellyfin': {
        'name': 'Jellyfin Server',
        'title': 'Streaming Library',
        'aliases': [42, 'Media', ' media '],
        'unknown': {'nested': true},
      },
      'home-assistant': {'title': 'Home Assistant'},
      'invalid/slug': {'name': 'Do not index'},
      'invalid-row': false,
    })).load();

    expect(catalog.search('  --  '), isEmpty);
    final results = catalog.search('media');
    expect(results.map((icon) => icon.slug), [
      'jellyfin',
      for (var i = 0; i < 29; i++) 'media-$i',
    ]);
    expect(catalog.search('jellyfin server').single.slug, 'jellyfin');
    expect(catalog.search(' STREAMING -- LIBRARY ').single.name, 'Jellyfin Server');
    expect(catalog.search('home-assistant').single.name, 'Home Assistant');
    expect(catalog.search('invalid'), isEmpty);
  });

  test('ignores oversized text and bounds candidate rows and aliases', () async {
    final catalog = await DashboardIconsClient(
      fetch: (_, _) async => _jsonBytes({
        'media-server': {
          'name': 'bogus-name${'x' * 160}',
          'title': 'bogus-title${'x' * 160}',
          'aliases': [
            'bogus-alias${'x' * 160}',
            'serves media',
            ...List.filled(30, 0),
            'late alias',
          ],
        },
        for (var i = 1; i < 8191; i++) 'filler-$i': {},
        'edge-row': {},
        'late-row': {},
      }),
    ).load();

    expect(catalog.search('serves media').single.name, 'Media Server');
    expect(catalog.search('bogus'), isEmpty);
    expect(catalog.search('late alias'), isEmpty);
    expect(catalog.search('edge-row').single.slug, 'edge-row');
    expect(catalog.search('late-row'), isEmpty);
    expect(catalog.search('${' ' * 160}media-server'), isEmpty);
  });

  test('stored IDs cannot contain URI delimiters or traversal', () {
    expect(DashboardIcon.isStoredId('dashboard-icons:home-assistant'), isTrue);
    for (final id in [
      null,
      'jellyfin-mark',
      'dashboard-icons:',
      'dashboard-icons:../jellyfin',
      'dashboard-icons:jellyfin%2fother',
      'dashboard-icons:jellyfin?query=x',
      'dashboard-icons:jellyfin#fragment',
      'dashboard-icons:jellyfin\n',
      'dashboard-icons:Jellyfin',
    ]) {
      expect(DashboardIcon.isStoredId(id), isFalse, reason: '$id');
    }
  });

  test('catalog rejects invalid, empty, and oversized payloads', () async {
    for (final payload in [
      Uint8List.fromList([0xff]),
      _jsonBytes([]),
      _jsonBytes({'/path': <String, Object>{}}),
      Uint8List(2 * 1024 * 1024 + 1),
    ]) {
      final client = DashboardIconsClient(fetch: (_, _) async => payload);
      await expectLater(client.load(), throwsFormatException);
    }
  });

  test('HTTP rejects redirects and bounds bodies without Content-Length', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      expect(request.uri.hasQuery, isFalse);
      expect(request.headers[HttpHeaders.authorizationHeader], isNull);
      expect(request.headers[HttpHeaders.cookieHeader], isNull);
      expect(request.headers[HttpHeaders.userAgentHeader], isNull);
      final response = request.response;
      if (paths.length == 2) {
        response.bufferOutput = false;
        response.add(Uint8List(2 * 1024 * 1024 + 1));
      } else {
        response.statusCode = HttpStatus.found;
        response.headers.set(HttpHeaders.locationHeader, '/redirected');
      }
      await response.close();
    });

    await HttpOverrides.runWithHttpOverrides(() async {
      const client = DashboardIconsClient();
      await expectLater(client.load(), throwsA(isA<HttpException>()));
      await expectLater(client.load(), throwsFormatException);
    }, _LoopbackOverrides(server));
    expect(paths, List.filled(2, _cdn('metadata.json').path));
  });

  test('download rejects oversized, malformed, huge and animated PNGs', () async {
    final png = await File('assets/source_logos/jellyfin-mark.png').readAsBytes();
    for (final invalid in [
      Uint8List(512 * 1024 + 1),
      Uint8List.fromList(utf8.encode('<html>missing</html>')),
      Uint8List.sublistView(png, 0, png.length - 1),
      Uint8List.fromList(png)..[29] ^= 0x01,
      Uint8List.fromList(png)..[16] = 0xff,
      Uint8List.fromList([
        ...png.take(33),
        ...base64Decode('AAAACGFjVEwAAAACAAAAAPONk3A='),
        ...png.skip(33),
      ]),
    ]) {
      final client = DashboardIconsClient(fetch: (uri, _) async =>
          uri.path.endsWith('.json') ? _jsonBytes({'jellyfin': {}}) : invalid);
      final icon = (await client.load()).search('jellyfin').single;
      await expectLater(client.download(icon), throwsFormatException);
    }
  });

  test('download rejects invalid image data even with valid PNG checksums', () async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVRub3QgZGVmbGF0ZWWCmHUAAAAASUVORK5CYII=',
    );
    final client = DashboardIconsClient(fetch: (uri, _) async =>
        uri.path.endsWith('.json') ? _jsonBytes({'jellyfin': {}}) : png);
    final icon = (await client.load()).search('jellyfin').single;
    await expectLater(client.download(icon), throwsA(isA<Exception>()));
  });
}

Uint8List _jsonBytes(Object json) => Uint8List.fromList(utf8.encode(jsonEncode(json)));

Uri _cdn(String path) => Uri.parse('https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/$path');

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
  Future<HttpClientRequest> getUrl(Uri url) => _delegate.getUrl(
    url.replace(scheme: 'http', host: '127.0.0.1', port: _port),
  );

  @override
  void close({bool force = false}) => _delegate.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
