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
  const SourceLogoImage({
    super.key,
    required this.logo,
    this.fallback,
    this.onUnavailable,
  });

  final SourceLogo logo;
  final Widget? fallback;
  final VoidCallback? onUnavailable;

  static const size = 40.0;
  static const _imageSize = 30.0;

  static Widget? resolve({
    required PaymentStore store,
    required String? id,
    Uint8List? bytes,
    Future<Uint8List?>? storedBytes,
    Widget? fallback,
    VoidCallback? onUnavailable,
  }) {
    final bundled = SourceLogo.fromId(id);
    if (bundled != null) {
      return SourceLogoImage(
        logo: bundled,
        fallback: fallback,
        onUnavailable: onUnavailable,
      );
    }
    if (id == null || !DashboardIcon.isStoredId(id)) return null;
    if (bytes != null) {
      return SourceLogoBytesImage(
        bytes,
        fallback: fallback,
        onUnavailable: onUnavailable,
      );
    }
    return _StoredSourceLogoImage(
      key: ValueKey((store, id, storedBytes)),
      store: store,
      id: id,
      storedBytes: storedBytes,
      fallback: fallback,
      onUnavailable: onUnavailable,
    );
  }

  @override
  Widget build(BuildContext context) {
    return _LogoTile(
      image: AssetImage(logo.assetKey),
      white: logo == SourceLogo.debian,
      fallback: fallback,
      onUnavailable: onUnavailable,
    );
  }
}

class _StoredSourceLogoImage extends StatefulWidget {
  const _StoredSourceLogoImage({
    required super.key,
    required this.store,
    required this.id,
    required this.storedBytes,
    required this.fallback,
    required this.onUnavailable,
  });

  final PaymentStore store;
  final String id;
  final Future<Uint8List?>? storedBytes;
  final Widget? fallback;
  final VoidCallback? onUnavailable;

  @override
  State<_StoredSourceLogoImage> createState() => _StoredSourceLogoImageState();
}

class _StoredSourceLogoImageState extends State<_StoredSourceLogoImage> {
  late final Future<Uint8List?> _bytes =
      widget.storedBytes ??
      Future.sync(() => widget.store.loadSourceLogo(widget.id));

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: SourceLogoImage.size,
    child: FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, snapshot) => switch (snapshot.data) {
        final bytes? => SourceLogoBytesImage(
          bytes,
          fallback: widget.fallback,
          onUnavailable: widget.onUnavailable,
        ),
        null when snapshot.connectionState == ConnectionState.done =>
          _unavailable(context, widget.fallback, widget.onUnavailable),
        null => widget.fallback ?? const SizedBox.shrink(),
      },
    ),
  );
}

/// Decorative image of already-validated logo bytes.
class SourceLogoBytesImage extends StatelessWidget {
  const SourceLogoBytesImage(
    this.bytes, {
    super.key,
    this.fallback,
    this.onUnavailable,
  });

  final Uint8List bytes;
  final Widget? fallback;
  final VoidCallback? onUnavailable;

  @override
  Widget build(BuildContext context) {
    final pixels =
        (SourceLogoImage._imageSize * MediaQuery.devicePixelRatioOf(context))
            .ceil();
    return _LogoTile(
      image: ResizeImage(
        MemoryImage(bytes),
        width: pixels,
        height: pixels,
        policy: ResizeImagePolicy.fit,
      ),
      fallback: fallback,
      onUnavailable: onUnavailable,
    );
  }
}

class _LogoTile extends StatelessWidget {
  const _LogoTile({
    required this.image,
    required this.fallback,
    required this.onUnavailable,
    this.white = false,
  });

  final ImageProvider image;
  final Widget? fallback;
  final VoidCallback? onUnavailable;
  final bool white;

  @override
  Widget build(BuildContext context) {
    final placeholder = fallback ?? const SizedBox.shrink();
    return SizedBox.square(
      dimension: SourceLogoImage.size,
      child: Image(
        image: image,
        width: SourceLogoImage._imageSize,
        height: SourceLogoImage._imageSize,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (context, _, _) =>
            _unavailable(context, placeholder, onUnavailable),
        frameBuilder: (context, child, frame, _) {
          if (frame == null) return placeholder;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: white || Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(child: child),
          );
        },
      ),
    );
  }
}

Widget _unavailable(
  BuildContext context,
  Widget? fallback,
  VoidCallback? notify,
) {
  // Both image and storage failures arrive during build, unlike a pending frame.
  if (notify != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) notify();
    });
  }
  return fallback ?? const SizedBox.shrink();
}
