import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'dashboard_icons.dart';
import 'payment_store.dart';

enum SourceLogo {
  debian('debian-open-logo'),
  jellyfin('jellyfin-mark');

  const SourceLogo(this.id);

  final String id;

  String get assetKey => 'assets/source_logos/$id.png';

  static SourceLogo? fromId(String? id) {
    for (final logo in values) {
      if (logo.id == id) return logo;
    }
    return null;
  }
}

final class SourceLogoResult {
  const SourceLogoResult({required this.logo, required this.name});

  final SourceLogo logo;
  final String name;
}

final class SourceLogoCatalog {
  const SourceLogoCatalog._(this._entries);

  static const String _catalogAsset = 'assets/source_logos/catalog.json';

  final List<_CatalogEntry> _entries;

  static Future<SourceLogoCatalog> load(AssetBundle bundle) async {
    final source = await bundle.loadString(_catalogAsset);
    final decoded = jsonDecode(source);
    if (decoded is! List || decoded.isEmpty) {
      throw const FormatException('Invalid source logo catalog.');
    }
    final entries = <_CatalogEntry>[];
    final ids = <String>{};
    for (final item in decoded) {
      if (item is! Map) {
        throw const FormatException('Invalid source logo entry.');
      }
      final id = item['id'];
      final slug = item['slug'];
      final name = item['name'];
      final aliases = item['aliases'];
      if (id is! String ||
          id.trim().isEmpty ||
          slug is! String ||
          slug.trim().isEmpty ||
          name is! String ||
          name.trim().isEmpty ||
          aliases is! List) {
        throw const FormatException('Invalid source logo entry.');
      }
      final logo = SourceLogo.fromId(id);
      if (logo == null || !ids.add(id)) {
        throw const FormatException('Unknown or duplicate source logo.');
      }
      final folded = <String>[_fold(name), _fold(slug)];
      for (final alias in aliases) {
        if (alias is! String || alias.trim().isEmpty) {
          throw const FormatException('Invalid source logo alias.');
        }
        folded.add(_fold(alias));
      }
      entries.add(_CatalogEntry(logo: logo, name: name, folded: folded));
    }
    return SourceLogoCatalog._(entries);
  }

  List<SourceLogoResult> search(String query) {
    final needle = _fold(query);
    if (needle.isEmpty) return const <SourceLogoResult>[];
    return <SourceLogoResult>[
      for (final entry in _entries)
        if (entry.folded.any((field) => field.contains(needle)))
          SourceLogoResult(logo: entry.logo, name: entry.name),
    ];
  }

  static String _fold(String value) =>
      value.toLowerCase().trim().replaceAll(RegExp(r'[\s-]+'), '-');
}

final class _CatalogEntry {
  const _CatalogEntry({
    required this.logo,
    required this.name,
    required this.folded,
  });

  final SourceLogo logo;
  final String name;
  final List<String> folded;
}

class SourceLogoImage extends StatelessWidget {
  const SourceLogoImage({super.key, required this.logo});

  final SourceLogo logo;

  static const size = 26.0;

  static Widget? resolve({
    required PaymentStore store,
    required String? id,
    Uint8List? bytes,
  }) {
    final bundled = SourceLogo.fromId(id);
    if (bundled != null) return SourceLogoImage(logo: bundled);
    if (id == null || !DashboardIcon.isStoredId(id)) return null;
    if (bytes != null) return SourceLogoBytesImage(bytes);
    return _StoredSourceLogoImage(key: ValueKey((store, id)), store: store, id: id);
  }

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      logo.assetKey,
      width: size,
      height: size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}

class _StoredSourceLogoImage extends StatefulWidget {
  const _StoredSourceLogoImage({
    required super.key,
    required this.store,
    required this.id,
  });

  final PaymentStore store;
  final String id;

  @override
  State<_StoredSourceLogoImage> createState() => _StoredSourceLogoImageState();
}

class _StoredSourceLogoImageState extends State<_StoredSourceLogoImage> {
  late final Future<Uint8List?> _bytes = widget.store.loadSourceLogo(widget.id);

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: SourceLogoImage.size,
    child: FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) => switch (snapshot.data) {
        final bytes? => SourceLogoBytesImage(bytes),
        null => const SizedBox.shrink(),
      },
    ),
  );
}

/// Decorative 26 px image of already-validated logo bytes.
class SourceLogoBytesImage extends StatelessWidget {
  const SourceLogoBytesImage(this.bytes, {super.key});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    const size = SourceLogoImage.size;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    return Image(
      image: ResizeImage(
        MemoryImage(bytes),
        width: pixels,
        height: pixels,
        policy: ResizeImagePolicy.fit,
      ),
      width: size,
      height: size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}
