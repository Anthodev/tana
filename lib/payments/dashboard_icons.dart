import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

final class DashboardIconsClient {
  const DashboardIconsClient({this._fetch});

  static const _host = 'cdn.jsdelivr.net';
  static const _root = '/gh/homarr-labs/dashboard-icons';
  static const _metadataLimit = 2 * 1024 * 1024;
  static const _pngLimit = 512 * 1024;
  static const _requestTimeout = Duration(seconds: 10);

  final Future<Uint8List> Function(Uri, int)? _fetch;

  Future<DashboardIconCatalog> load() async {
    final bytes = await _read('$_root/metadata.json', _metadataLimit);
    return DashboardIconCatalog._parse(jsonDecode(utf8.decode(bytes)));
  }

  Future<Uint8List> download(DashboardIcon icon) async {
    final bytes = await _read('$_root/png/${icon.slug}.png', _pngLimit);
    _validatePngChunks(bytes);
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      if (codec.frameCount != 1) {
        throw const FormatException('Animated source logo');
      }
      (await codec.getNextFrame()).image.dispose();
    } finally {
      codec.dispose();
    }
    return bytes;
  }

  Future<Uint8List> _read(String path, int limit) async {
    final uri = Uri.https(_host, path);
    final bytes = await (_fetch ?? _httpGet)(uri, limit);
    if (bytes.length > limit) {
      throw const FormatException('Dashboard Icons response exceeds size limit');
    }
    return bytes;
  }

  static Future<Uint8List> _httpGet(Uri uri, int limit) async {
    final client = HttpClient()
      ..autoUncompress = false
      ..userAgent = null;
    try {
      return await _receive(client, uri, limit).timeout(_requestTimeout);
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> _receive(HttpClient client, Uri uri, int limit) async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Dashboard Icons HTTP ${response.statusCode}',
        uri: uri,
      );
    }
    if (response.contentLength > limit) {
      throw const FormatException('Dashboard Icons response exceeds size limit');
    }
    final body = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (chunk.length > limit - body.length) {
        throw const FormatException(
          'Dashboard Icons response exceeds size limit',
        );
      }
      body.add(chunk);
    }
    return body.takeBytes();
  }
}

final class DashboardIcon {
  DashboardIcon._(this.slug, this.name, this._terms);

  static const _prefix = 'dashboard-icons:';
  static final _slugPattern = RegExp(r'^[a-z0-9][a-z0-9-]{0,127}$');

  final String slug;
  final String name;
  final Set<String> _terms;

  String get id => '$_prefix$slug';

  static bool isStoredId(String? id) =>
      id != null &&
      id.startsWith(_prefix) &&
      _validSlug(id.substring(_prefix.length));

  static bool _validSlug(String slug) =>
      _slugPattern.firstMatch(slug)?.end == slug.length;
}

final class DashboardIconCatalog {
  DashboardIconCatalog._(this._icons);

  static const resultLimit = 30;

  static final _separator = RegExp(r'[\s-]+');
  static const _rowLimit = 8192;
  static const _aliasLimit = 32;
  static const _textLimit = 160;

  final List<DashboardIcon> _icons;

  static DashboardIconCatalog _parse(Object? metadata) {
    if (metadata is! Map<String, dynamic>) {
      throw const FormatException('Invalid Dashboard Icons metadata');
    }
    final icons = <DashboardIcon>[];
    for (final MapEntry(key: slug, value: row)
        in metadata.entries.take(_rowLimit)) {
      if (!DashboardIcon._validSlug(slug) || row is! Map<String, dynamic>) {
        continue;
      }
      final name = _label(row['name']);
      final title = _label(row['title']);
      final aliases = row['aliases'];
      final terms = {
        _fold(slug),
        if (name != null) _fold(name),
        if (title != null) _fold(title),
        if (aliases is List)
          ...aliases
              .take(_aliasLimit)
              .whereType<String>()
              .where((alias) => alias.length <= _textLimit)
              .map(_fold),
      }..remove('');
      icons.add(
        DashboardIcon._(slug, name ?? title ?? _titleFromSlug(slug), terms),
      );
    }
    if (icons.isEmpty) {
      throw const FormatException('Empty Dashboard Icons catalog');
    }
    return DashboardIconCatalog._(icons);
  }

  List<DashboardIcon> search(String query) {
    if (query.length > _textLimit) return const [];
    final term = _fold(query);
    if (term.isEmpty) return const [];

    final exact = <DashboardIcon>[];
    final partial = <DashboardIcon>[];
    for (final icon in _icons) {
      if (icon._terms.contains(term)) {
        exact.add(icon);
        if (exact.length == resultLimit) return exact;
      } else if (partial.length < resultLimit &&
          icon._terms.any((value) => value.contains(term))) {
        partial.add(icon);
      }
    }
    exact.addAll(partial.take(resultLimit - exact.length));
    return exact;
  }

  static String _fold(String value) =>
      value.toLowerCase().replaceAll(_separator, ' ').trim();

  static String? _label(Object? value) =>
      value is String && value.length <= _textLimit && _fold(value).isNotEmpty
      ? value.trim()
      : null;

  static String _titleFromSlug(String slug) => _fold(slug)
      .split(' ')
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');
}

const _pngSignature = 0x89504e470d0a1a0a;
const _ihdr = 0x49484452;
const _idat = 0x49444154;
const _iend = 0x49454e44;
const _animationChunks = {0x6163544c, 0x6663544c, 0x66644154};
const _maxDimension = 2048;

final _crcTable = List<int>.generate(256, (index) {
  var crc = index;
  for (var bit = 0; bit < 8; bit++) {
    crc = (crc >>> 1) ^ (crc.isOdd ? 0xedb88320 : 0);
  }
  return crc;
}, growable: false);

void _validatePngChunks(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  if (data.lengthInBytes < 33 || data.getUint64(0) != _pngSignature) {
    throw const FormatException('Invalid PNG source logo');
  }
  var hasImageData = false;
  for (var offset = 8; offset <= bytes.length - 12;) {
    final length = data.getUint32(offset);
    final type = data.getUint32(offset + 4);
    if (length > bytes.length - offset - 12 || _animationChunks.contains(type)) {
      break;
    }
    if (offset == 8) {
      if (type != _ihdr || length != 13) break;
      final width = data.getUint32(16);
      final height = data.getUint32(20);
      if (width == 0 ||
          height == 0 ||
          width > _maxDimension ||
          height > _maxDimension) {
        throw const FormatException('PNG source logo dimensions out of bounds');
      }
    } else if (type == _ihdr) {
      break;
    }
    final crcOffset = offset + 8 + length;
    var crc = 0xffffffff;
    for (var i = offset + 4; i < crcOffset; i++) {
      crc = _crcTable[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
    }
    if (data.getUint32(crcOffset) != (crc ^ 0xffffffff)) break;
    offset = crcOffset + 4;
    if (type == _idat) hasImageData = true;
    if (type == _iend) {
      if (length == 0 && hasImageData && offset == bytes.length) return;
      break;
    }
  }
  throw const FormatException('Invalid PNG source logo');
}
