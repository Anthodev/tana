import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../payments/dashboard_icons.dart';
import '../payments/payment_page_parts.dart';
import '../payments/source_logo_catalog.dart';

final class SourceLogoSelection {
  const SourceLogoSelection(this.id, this.bytes);

  final String id;
  final Uint8List? bytes;
}

class SourceLogoPickerPage extends StatefulWidget {
  const SourceLogoPickerPage({
    super.key,
    required this.bundle,
    required this.loadStoredLogo,
    this.dashboardIconsClient,
  });

  static const Duration previewDelay = Duration(milliseconds: 180);
  static const int previewConcurrency = 3;

  final AssetBundle bundle;
  final Future<Uint8List?> Function(String) loadStoredLogo;
  final DashboardIconsClient? dashboardIconsClient;

  @override
  State<SourceLogoPickerPage> createState() => _SourceLogoPickerPageState();
}

class _SourceLogoPickerPageState extends State<SourceLogoPickerPage> {
  static const int _previewCacheLimit = 24;

  final _query = TextEditingController();
  final _queryFocus = FocusNode(debugLabel: 'source-logo-query');
  final _downloadStatusKey = GlobalKey();
  late final Future<SourceLogoCatalog> _catalog = SourceLogoCatalog.load(
    widget.bundle,
  );
  late final Future<DashboardIconCatalog>? _onlineFuture = widget
      .dashboardIconsClient
      ?.load();
  DashboardIconCatalog? _online;
  Object? _onlineError;
  DashboardIcon? _downloading;
  DashboardIcon? _failedDownload;
  SourceLogoSelection? _readyDownload;
  final Map<String, Future<Uint8List?>> _previewsInFlight = {};
  final Map<String, Uint8List> _previewsReady = {};
  int _activePreviews = 0;
  bool _popping = false;
  bool _creditsOpen = false;

  @override
  void initState() {
    super.initState();
    _onlineFuture?.then(
      (catalog) {
        if (mounted) setState(() => _online = catalog);
      },
      onError: (Object error) {
        if (mounted) setState(() => _onlineError = error);
      },
    );
  }

  @override
  void dispose() {
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  bool get _isCurrent => mounted && ModalRoute.of(context)?.isCurrent == true;

  void _pop([SourceLogoSelection? logo]) {
    if (_popping || _creditsOpen || !_isCurrent) return;
    _popping = true;
    Navigator.of(context).pop(logo);
  }

  Future<Uint8List?> _loadPreview(DashboardIcon icon) async {
    try {
      final stored = await widget.loadStoredLogo(icon.id);
      if (!mounted) return null;
      final bytes = stored ?? await widget.dashboardIconsClient!.download(icon);
      if (mounted) {
        if (_previewsReady.length >= _previewCacheLimit) {
          _previewsReady.remove(_previewsReady.keys.first);
        }
        _previewsReady[icon.id] = bytes;
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Returns null when a preview cannot start now; the row re-arms instead.
  Future<Uint8List?>? _startPreview(DashboardIcon icon) {
    if (!mounted ||
        _popping ||
        _creditsOpen ||
        _downloading != null ||
        !_isCurrent) {
      return null;
    }
    if (widget.dashboardIconsClient == null) return null;
    if (_failedDownload == icon) return null;
    final inFlight = _previewsInFlight[icon.id];
    if (inFlight != null) return inFlight;
    final ready = _previewsReady[icon.id];
    if (ready != null) return Future.value(ready);
    if (_activePreviews >= SourceLogoPickerPage.previewConcurrency) {
      return null;
    }
    _activePreviews++;
    final future = _loadPreview(icon).whenComplete(() {
      _previewsInFlight.remove(icon.id);
      _activePreviews--;
    });
    _previewsInFlight[icon.id] = future;
    return future;
  }

  void _handleRemoteSelect(DashboardIcon icon, _PreviewHandle? preview) {
    switch (preview) {
      case null:
        _download(icon);
      case _PreviewBytes(bytes: final bytes):
        _usePreview(icon, bytes);
      case _PreviewPending(future: final future):
        _adoptPreview(icon, future);
    }
  }

  void _usePreview(DashboardIcon icon, Uint8List bytes) {
    if (_popping || _creditsOpen || _downloading != null || !_isCurrent) return;
    _pop(SourceLogoSelection(icon.id, bytes));
  }

  Future<void> _adoptPreview(
    DashboardIcon icon,
    Future<Uint8List?> future,
  ) async {
    if (_popping || _creditsOpen || _downloading != null || !_isCurrent) return;
    setState(() {
      _downloading = icon;
      _failedDownload = null;
    });
    _ensureStatusVisible();
    final bytes = await future;
    if (!mounted || _popping || !_isCurrent) return;
    setState(() {
      _downloading = null;
      if (bytes == null) _failedDownload = icon;
    });
    if (bytes != null) _pop(SourceLogoSelection(icon.id, bytes));
  }

  Future<void> _download(DashboardIcon icon) async {
    if (_popping || _creditsOpen || _downloading != null || !_isCurrent) return;
    setState(() {
      _downloading = icon;
      _failedDownload = null;
    });
    _ensureStatusVisible();
    final Uint8List bytes;
    try {
      final stored = await widget.loadStoredLogo(icon.id);
      if (!mounted || _popping || (!_isCurrent && !_creditsOpen)) return;
      bytes = stored ?? await widget.dashboardIconsClient!.download(icon);
    } catch (_) {
      if (!mounted || _popping || (!_isCurrent && !_creditsOpen)) return;
      setState(() {
        _downloading = null;
        _failedDownload = icon;
      });
      return;
    }
    if (!mounted || _popping) return;
    final selection = SourceLogoSelection(icon.id, bytes);
    if (_creditsOpen) {
      _readyDownload = selection;
    } else {
      _pop(selection);
    }
  }

  void _ensureStatusVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_popping || !_isCurrent) return;
      final status = _downloadStatusKey.currentContext;
      if (status != null) Scrollable.ensureVisible(status);
    });
  }

  Future<void> _openCredits() async {
    if (_popping || _creditsOpen || !_isCurrent) return;
    _creditsOpen = true;
    try {
      final page = MaterialPageRoute<void>(
        builder: (_) => _SourceLogoCreditsPage(bundle: widget.bundle),
      );
      await Navigator.of(context).push(page);
      await page.completed;
    } finally {
      _creditsOpen = false;
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (_readyDownload case final selection?) {
      _readyDownload = null;
      _pop(selection);
      return;
    }
    _queryFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return PaymentPageLayout(
      onBack: _pop,
      sliverContent: true,
      child: CustomScrollView(
        scrollCacheExtent: ScrollCacheExtent.pixels(0),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PaymentHeading(
                  eyebrow: 'Sources',
                  title: 'Choisir un logo',
                  focusTitle: false,
                ),
                const SizedBox(height: 18),
                HaloTextField(
                  label: 'Rechercher un logo',
                  controller: _query,
                  focusNode: _queryFocus,
                  autofocus: true,
                  readOnly: _downloading != null,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() => _failedDownload = null),
                ),
                const SizedBox(height: 8),
                PaymentChoice(
                  label: 'Crédits des logos',
                  layout: PaymentChoiceLayout.line,
                  onPressed: _openCredits,
                ),
                const SizedBox(height: 12),
                if (_downloading != null || _failedDownload != null)
                  _buildDownloadStatus(),
              ],
            ),
          ),
          ..._buildCatalog(),
        ],
      ),
    );
  }

  Widget _buildDownloadStatus() {
    final failed = _failedDownload;
    return Padding(
      key: _downloadStatusKey,
      padding: const EdgeInsets.only(bottom: 12),
      child: failed == null
          ? const Row(
              children: [
                ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(child: _LogoStatus('Téléchargement du logo…')),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _LogoStatus(
                  'Impossible de télécharger le logo. Vous pouvez enregistrer la source sans logo.',
                  failed: true,
                ),
                HaloTextButton(
                  label: 'Réessayer',
                  onPressed: () => _download(failed),
                ),
              ],
            ),
    );
  }

  List<Widget> _buildCatalog() {
    final online = _online;
    if (online == null) {
      if (_onlineFuture == null) {
        return [SliverToBoxAdapter(child: _buildBundledSection())];
      }
      return [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_onlineError != null)
                const _LogoStatus(
                  'Catalogue en ligne indisponible.',
                  failed: true,
                )
              else
                const _LogoStatus('Chargement du catalogue en ligne…'),
              const SizedBox(height: 8),
              _buildBundledSection(),
            ],
          ),
        ),
      ];
    }
    final results = online.search(_query.text);
    return [
      SliverToBoxAdapter(
        child: _resultsStatus(
          results,
          name: (icon) => icon.name,
          capped: results.length == DashboardIconCatalog.resultLimit,
        ),
      ),
      if (results.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.only(top: 10),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              childCount: results.length,
              addAutomaticKeepAlives: false,
              (context, index) => _wrapChoice(
                _RemoteLogoChoice(
                  key: ValueKey(results[index].id),
                  icon: results[index],
                  startPreview: _startPreview,
                  onSelect: _handleRemoteSelect,
                ),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _buildBundledSection() {
    return FutureBuilder<SourceLogoCatalog>(
      future: _catalog,
      builder: (_, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _LogoStatus('Chargement des logos…');
        }
        if (!snapshot.hasData) {
          return const _LogoStatus(
            'Impossible de charger les logos. Vous pouvez enregistrer la source sans logo.',
            failed: true,
          );
        }
        final results = snapshot.requireData.search(_query.text);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _resultsStatus(
              results,
              name: (result) => result.name,
              capped: false,
            ),
            if (results.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final result in results)
                _wrapChoice(
                  PaymentChoice(
                    label: result.name,
                    layout: PaymentChoiceLayout.line,
                    image: SourceLogoImage(logo: result.logo),
                    onPressed: () =>
                        _pop(SourceLogoSelection(result.logo.id, null)),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _resultsStatus<T>(
    List<T> results, {
    required String Function(T) name,
    required bool capped,
  }) {
    final status = switch (results.length) {
      0 when _query.text.trim().isEmpty => 'Saisissez un nom de service.',
      0 => 'Aucun logo trouvé.',
      1 => '1 logo trouvé.',
      final count when capped =>
        '$count résultats affichés. Précisez votre recherche.',
      final count => '$count logos trouvés.',
    };
    return _LogoStatus(
      status,
      semanticsLabel: results.isEmpty || results.length > 3
          ? null
          : '$status ${results.map(name).join(', ')}.',
    );
  }

  Widget _wrapChoice(Widget choice) {
    final busy = _downloading != null;
    return IgnorePointer(
      ignoring: busy,
      child: ExcludeFocus(excluding: busy, child: choice),
    );
  }
}

sealed class _PreviewHandle {
  const _PreviewHandle();
}

final class _PreviewBytes extends _PreviewHandle {
  const _PreviewBytes(this.bytes);

  final Uint8List bytes;
}

final class _PreviewPending extends _PreviewHandle {
  const _PreviewPending(this.future);

  final Future<Uint8List?> future;
}

class _RemoteLogoChoice extends StatefulWidget {
  const _RemoteLogoChoice({
    required super.key,
    required this.icon,
    required this.startPreview,
    required this.onSelect,
  });

  final DashboardIcon icon;
  final Future<Uint8List?>? Function(DashboardIcon icon) startPreview;
  final void Function(DashboardIcon icon, _PreviewHandle? preview) onSelect;

  @override
  State<_RemoteLogoChoice> createState() => _RemoteLogoChoiceState();
}

class _RemoteLogoChoiceState extends State<_RemoteLogoChoice> {
  Timer? _timer;
  _PreviewHandle? _preview;

  @override
  void initState() {
    super.initState();
    _schedulePreview();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedulePreview() {
    _timer?.cancel();
    _timer = Timer(SourceLogoPickerPage.previewDelay, _reveal);
  }

  void _reveal() {
    if (!mounted) return;
    if (!_isLaidOutVisible) {
      _schedulePreview();
      return;
    }
    _beginPreview();
  }

  bool get _isLaidOutVisible {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null || !viewport.attached) return false;
    final topLeft = box.localToGlobal(
      box.paintBounds.topLeft,
      ancestor: viewport,
    );
    final bottomRight = box.localToGlobal(
      box.paintBounds.bottomRight,
      ancestor: viewport,
    );
    return Rect.fromPoints(topLeft, bottomRight).overlaps(viewport.paintBounds);
  }

  Future<void> _beginPreview() async {
    final future = widget.startPreview(widget.icon);
    if (future == null) {
      if (mounted) _schedulePreview();
      return;
    }
    if (mounted) setState(() => _preview = _PreviewPending(future));
    final bytes = await future;
    if (!mounted) return;
    setState(() => _preview = bytes == null ? null : _PreviewBytes(bytes));
  }

  @override
  Widget build(BuildContext context) {
    final bytes = switch (_preview) {
      _PreviewBytes(bytes: final bytes) => bytes,
      _ => null,
    };
    return PaymentChoice(
      label: widget.icon.name,
      layout: PaymentChoiceLayout.line,
      image: bytes == null
          ? const SizedBox.square(dimension: SourceLogoImage.size)
          : SourceLogoBytesImage(bytes),
      onPressed: () => widget.onSelect(widget.icon, _preview),
    );
  }
}

class _SourceLogoCreditsPage extends StatefulWidget {
  const _SourceLogoCreditsPage({required this.bundle});

  final AssetBundle bundle;

  @override
  State<_SourceLogoCreditsPage> createState() => _SourceLogoCreditsPageState();
}

class _SourceLogoCreditsPageState extends State<_SourceLogoCreditsPage> {
  static const String _creditsAsset = 'assets/source_logos/credits.txt';

  late final Future<String> _credits = widget.bundle.loadString(_creditsAsset);
  bool _popping = false;

  void _back() {
    if (_popping || ModalRoute.of(context)?.isCurrent != true) return;
    _popping = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return PaymentPageLayout(
      onBack: _back,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PaymentHeading(eyebrow: 'Sources', title: 'Crédits des logos'),
          const SizedBox(height: 18),
          FutureBuilder<String>(
            future: _credits,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const _LogoStatus('Chargement des crédits…');
              }
              if (!snapshot.hasData) {
                return const _LogoStatus(
                  'Crédits indisponibles.',
                  failed: true,
                );
              }
              return SelectableText(
                snapshot.requireData,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: colors.soft,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LogoStatus extends StatelessWidget {
  const _LogoStatus(this.text, {this.semanticsLabel, this.failed = false});

  final String text;
  final String? semanticsLabel;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Text(
        text,
        semanticsLabel: semanticsLabel,
        style: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: failed ? colors.error : colors.soft,
        ),
      ),
    );
  }
}
