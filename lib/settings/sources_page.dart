import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../halo/status_announcement.dart';
import '../l10n/l10n.dart';
import '../payments/dashboard_icons.dart';
import '../payments/expense_icon.dart';
import '../payments/expense_source.dart';
import '../payments/payment_page_parts.dart';
import '../payments/payment_store.dart';
import '../payments/source_logo_catalog.dart';
import 'source_logo_picker_page.dart';

Future<ExpenseSource?> showCreateSourceDialog(
  BuildContext context, {
  required PaymentStore store,
  String initialName = '',
  DashboardIconsClient? dashboardIconsClient,
}) async {
  final outcome = await _showSourceEditorDialog(
    context,
    store: store,
    initialName: initialName,
    dashboardIconsClient: dashboardIconsClient,
  );
  return outcome?.created;
}

Future<_SourceEditorOutcome?> _showSourceEditorDialog(
  BuildContext context, {
  required PaymentStore store,
  required DashboardIconsClient? dashboardIconsClient,
  String initialName = '',
  ExpenseSource? source,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final theme = Theme.of(context);
  final dialog = DialogRoute<_SourceEditorOutcome>(
    context: context,
    requestFocus: true,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierColor:
        DialogTheme.of(context).barrierColor ??
        theme.dialogTheme.barrierColor ??
        (theme.useMaterial3
            ? theme.colorScheme.scrim.withValues(alpha: 0.32)
            : Colors.black54),
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
    builder: (_) => _SourceEditorDialog(
      store: store,
      source: source,
      initialName: initialName,
      dashboardIconsClient: dashboardIconsClient,
    ),
  );
  final outcome = await navigator.push(dialog);
  await dialog.completed;
  return outcome;
}

class SourcesPage extends StatefulWidget {
  const SourcesPage({
    super.key,
    required this.store,
    this.dashboardIconsClient,
  });

  final PaymentStore store;
  final DashboardIconsClient? dashboardIconsClient;

  @override
  State<SourcesPage> createState() => _SourcesPageState();
}

enum _SourceNotice {
  stale,
  created,
  logoUpdated,
  deleted,
  favoriteAdded,
  favoriteRemoved;

  String message(AppLocalizations strings) => switch (this) {
    stale => strings.sourceUnavailable,
    created => strings.sourceCreated,
    logoUpdated => strings.logoUpdated,
    deleted => strings.sourceDeleted,
    favoriteAdded => strings.favoriteAdded,
    favoriteRemoved => strings.favoriteRemoved,
  };
}

class _SourcesPageState extends State<SourcesPage> {
  final _createFocus = FocusNode(debugLabel: 'sources-create');
  final _retryDeleteFocus = FocusNode(debugLabel: 'sources-retry-delete');
  late Future<List<ExpenseSource>> _sources = widget.store.listSources();
  bool _dialogOpen = false;
  bool _deleting = false;
  bool _settingFavorite = false;
  int? _failedDeleteId;
  int? _failedFavoriteId;
  _SourceNotice? _notice;
  Key? _confirmationKey;

  bool get _isCurrent => mounted && ModalRoute.of(context)?.isCurrent == true;
  bool get _writing => _deleting || _settingFavorite;
  bool get _canAct => _isCurrent && !_dialogOpen && !_writing;

  @override
  void dispose() {
    _createFocus.dispose();
    _retryDeleteFocus.dispose();
    super.dispose();
  }

  void _back() {
    if (_canAct) Navigator.of(context).pop<void>();
  }

  void _retry() {
    if (!_canAct) return;
    setState(() => _sources = widget.store.listSources());
  }

  void _focusControl(FocusNode focus) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_canAct) return;
      final control = focus.context;
      if (control == null) return;
      focus.requestFocus();
      Scrollable.ensureVisible(control);
    });
  }

  void _reloadAfterChange(_SourceNotice notice) {
    setState(() {
      _deleting = false;
      _settingFavorite = false;
      _failedDeleteId = null;
      _failedFavoriteId = null;
      _notice = notice;
      _confirmationKey = notice == _SourceNotice.stale ? null : UniqueKey();
      _sources = widget.store.listSources();
    });
    _focusControl(_createFocus);
  }

  Future<void> _openEditor({
    ExpenseSource? source,
    FocusNode? editFocus,
  }) async {
    if (!_canAct) return;
    final launcher = editFocus ?? _createFocus;
    launcher.requestFocus();
    _dialogOpen = true;
    final outcome = await _showSourceEditorDialog(
      context,
      store: widget.store,
      source: source,
      dashboardIconsClient: widget.dashboardIconsClient,
    );
    _dialogOpen = false;
    if (!_isCurrent) return;
    if (outcome == null) {
      launcher.requestFocus();
    } else if (outcome.stale) {
      _reloadAfterChange(_SourceNotice.stale);
    } else {
      _reloadAfterChange(
        source == null ? _SourceNotice.created : _SourceNotice.logoUpdated,
      );
    }
  }

  Future<void> _delete(ExpenseSource source) async {
    if (!_canAct) return;
    _dialogOpen = true;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x88080d24),
      requestFocus: true,
      builder: (context) {
        void respond(bool confirmed) {
          if (ModalRoute.of(context)?.isCurrent != true) return;
          if (confirmed) {
            setState(() {
              _deleting = true;
              _failedDeleteId = null;
              _notice = null;
              _confirmationKey = null;
            });
          }
          Navigator.of(context).pop(confirmed);
        }

        return PaymentDeleteDialog(
          title: context.l10n.deleteSourceTitle,
          message: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(source.name),
              const SizedBox(height: 8),
              Text(context.l10n.deleteSourceMessage),
            ],
          ),
          onResponse: respond,
        );
      },
    );
    _dialogOpen = false;
    if (confirmed != true || !mounted) return;

    bool deleted;
    try {
      deleted = await widget.store.deleteCustomSource(source.id);
    } catch (_) {
      deleted = false;
    }
    if (!mounted) return;
    if (deleted) {
      _reloadAfterChange(_SourceNotice.deleted);
    } else {
      setState(() {
        _deleting = false;
        _failedDeleteId = source.id;
      });
      _focusControl(_retryDeleteFocus);
    }
  }

  Future<void> _setFavorite(
    ExpenseSource source,
    FocusNode favoriteFocus,
  ) async {
    if (!_canAct) return;
    final isFavorite = !source.isFavorite;
    setState(() {
      _settingFavorite = true;
      _failedFavoriteId = null;
      _notice = null;
      _confirmationKey = null;
    });

    final bool updated;
    try {
      updated = await widget.store.setSourceFavorite(
        source.id,
        isFavorite: isFavorite,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _settingFavorite = false;
        _failedFavoriteId = source.id;
      });
      _focusControl(favoriteFocus);
      return;
    }
    if (!mounted) return;
    _reloadAfterChange(
      !updated
          ? _SourceNotice.stale
          : isFavorite
          ? _SourceNotice.favoriteAdded
          : _SourceNotice.favoriteRemoved,
    );
  }

  Widget _buildCatalog(
    BuildContext context,
    AsyncSnapshot<List<ExpenseSource>> snapshot,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return _SourceMessage(context.l10n.loadingSources);
    }
    if (snapshot.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SourceMessage(context.l10n.sourcesLoadError, error: true),
          HaloTextButton(
            label: context.l10n.retry,
            onPressed: _writing ? null : _retry,
          ),
        ],
      );
    }

    final favorites = <Widget>[];
    final custom = <Widget>[];
    final builtIn = <Widget>[];
    var hasCustom = false;
    final catalog = _sources;
    for (final source in snapshot.requireData) {
      hasCustom |= !source.isBuiltIn;
      final rows = source.isFavorite
          ? favorites
          : source.isBuiltIn
          ? builtIn
          : custom;
      rows.add(
        _SourceRow(
          key: ValueKey(source.id),
          source: source,
          store: widget.store,
          favoriteFailed: _failedFavoriteId == source.id,
          deleteFocus: _failedDeleteId == source.id ? _retryDeleteFocus : null,
          onFavorite: _writing
              ? null
              : (focus) {
                  if (identical(catalog, _sources)) {
                    _setFavorite(source, focus);
                  }
                },
          onEdit: _writing || source.isBuiltIn
              ? null
              : (focus) => _openEditor(source: source, editFocus: focus),
          onDelete: _writing || source.isBuiltIn ? null : () => _delete(source),
        ),
      );
    }
    if (!hasCustom) {
      custom.add(_SourceMessage(context.l10n.noCustomSources));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (favorites.isNotEmpty) ...[
          _SourcePanel(title: context.l10n.favorites, children: favorites),
          if (custom.isNotEmpty || builtIn.isNotEmpty)
            const SizedBox(height: 12),
        ],
        if (custom.isNotEmpty) ...[
          _SourcePanel(title: context.l10n.mySources, children: custom),
          if (builtIn.isNotEmpty) const SizedBox(height: 12),
        ],
        if (builtIn.isNotEmpty)
          _SourcePanel(title: context.l10n.builtInSources, children: builtIn),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: Stack(
      children: [
        _buildPage(),
        if (_confirmationKey case final key?)
          HaloStatusAnnouncement(_notice!.message(context.l10n), key: key),
      ],
    ),
  );

  Widget _buildPage() => PaymentPageLayout(
    onBack: _writing ? null : _back,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PaymentHeading(
          eyebrow: context.l10n.preferences,
          title: context.l10n.sources,
        ),
        const SizedBox(height: 18),
        HaloPrimaryButton(
          focusNode: _createFocus,
          label: context.l10n.createSource,
          expand: true,
          icon: const Icon(Icons.add, size: 20),
          onPressed: _writing ? null : _openEditor,
        ),
        if (_notice == _SourceNotice.stale) ...[
          const SizedBox(height: 8),
          _SourceMessage(context.l10n.sourceUnavailable, error: true),
        ],
        const SizedBox(height: 18),
        FutureBuilder<List<ExpenseSource>>(
          future: _sources,
          builder: _buildCatalog,
        ),
      ],
    ),
  );
}

class _SourceRow extends StatefulWidget {
  const _SourceRow({
    required super.key,
    required this.source,
    required this.store,
    required this.favoriteFailed,
    required this.deleteFocus,
    required this.onFavorite,
    required this.onEdit,
    required this.onDelete,
  });

  final ExpenseSource source;
  final PaymentStore store;
  final bool favoriteFailed;
  final FocusNode? deleteFocus;
  final ValueChanged<FocusNode>? onFavorite;
  final ValueChanged<FocusNode>? onEdit;
  final VoidCallback? onDelete;

  @override
  State<_SourceRow> createState() => _SourceRowState();
}

class _SourceRowState extends State<_SourceRow> {
  final _favoriteFocus = FocusNode(debugLabel: 'sources-favorite');
  final _editFocus = FocusNode(debugLabel: 'sources-edit-logo');

  @override
  void dispose() {
    _favoriteFocus.dispose();
    _editFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final source = widget.source;
    final logo = SourceTile.forSource(store: widget.store, source: source);
    final favoriteLabel = source.isFavorite
        ? context.l10n.removeFavorite(source.name)
        : context.l10n.addFavorite(source.name);
    final onFavorite = widget.onFavorite;
    final toggleFavorite = onFavorite == null
        ? null
        : () => onFavorite(_favoriteFocus);
    final onEdit = widget.onEdit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            logo,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.name,
                    style: TextStyle(
                      color: colors.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!source.isBuiltIn)
                    Wrap(
                      spacing: 14,
                      children: [
                        TextButton(
                          focusNode: _editFocus,
                          style: _actionStyle(context),
                          onPressed: onEdit == null
                              ? null
                              : () => onEdit(_editFocus),
                          child: Semantics(
                            label: context.l10n.editSourceLogo(source.name),
                            excludeSemantics: true,
                            child: Text(context.l10n.editLogo),
                          ),
                        ),
                        TextButton(
                          focusNode: widget.deleteFocus,
                          style: _actionStyle(context, destructive: true),
                          onPressed: widget.onDelete,
                          child: Semantics(
                            label: context.l10n.deleteSource(source.name),
                            excludeSemantics: true,
                            child: Text(context.l10n.delete),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            MergeSemantics(
              child: Semantics(
                toggled: source.isFavorite,
                label: favoriteLabel,
                child: Tooltip(
                  message: favoriteLabel,
                  excludeFromSemantics: true,
                  child: TextButton(
                    focusNode: _favoriteFocus,
                    onPressed: toggleFavorite,
                    style:
                        paymentControlStyle(
                          context,
                          padding: EdgeInsets.zero,
                          minHeight: 44,
                        ).copyWith(
                          foregroundColor: WidgetStatePropertyAll(
                            toggleFavorite == null
                                ? colors.soft
                                : source.isFavorite
                                ? colors.accent
                                : colors.ink,
                          ),
                        ),
                    child: Icon(
                      source.isFavorite ? Icons.star : Icons.star_border,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),

        if (widget.favoriteFailed)
          _SourceMessage(context.l10n.favoritesUpdateError, error: true),
        if (widget.deleteFocus != null)
          _SourceMessage(context.l10n.sourceDeleteError, error: true),
        const SizedBox(height: 12),
        Divider(height: 1, color: colors.line),
      ],
    );
  }
}

typedef _SourceEditorOutcome = ({ExpenseSource? created, bool stale});

class _SourceEditorDialog extends StatefulWidget {
  const _SourceEditorDialog({
    required this.store,
    required this.source,
    required this.initialName,
    required this.dashboardIconsClient,
  });

  final PaymentStore store;
  final ExpenseSource? source;
  final String initialName;
  final DashboardIconsClient? dashboardIconsClient;

  @override
  State<_SourceEditorDialog> createState() => _SourceEditorDialogState();
}

class _SourceEditorDialogState extends State<_SourceEditorDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  final _nameFocus = FocusNode(debugLabel: 'sources-name');
  final _logoFocus = FocusNode(debugLabel: 'sources-logo');
  late SourceLogoSelection? _logo = switch (widget.source?.logoId) {
    final id? => SourceLogoSelection(id, null),
    null => null,
  };
  bool _logoUnavailable = false;
  bool _pickerOpen = false;
  TextEditingValue? _pendingName;
  bool _failed = false;
  SourceNameProblem? _nameProblem;

  bool get _saving => _pendingName != null;
  bool get _busy => _saving || _pickerOpen;
  bool get _canSubmit =>
      !_busy && (widget.source == null || _logo?.id != widget.source!.logoId);
  bool get _isCurrent => mounted && ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _logoFocus.dispose();
    super.dispose();
  }

  void _cancel() {
    if (!_busy && _isCurrent) Navigator.of(context).pop<_SourceEditorOutcome>();
  }

  Future<void> _pickLogo() async {
    if (_busy || !_isCurrent) return;
    final navigator = Navigator.of(context);
    final bundle = DefaultAssetBundle.of(context);
    final picker = MaterialPageRoute<SourceLogoSelection>(
      builder: (_) => SourceLogoPickerPage(
        bundle: bundle,
        loadStoredLogo: widget.store.loadSourceLogo,
        dashboardIconsClient: widget.dashboardIconsClient,
      ),
    );
    setState(() => _pickerOpen = true);
    final selected = await navigator.push(picker);
    await picker.completed;
    if (!mounted) return;
    setState(() {
      _pickerOpen = false;
      if (selected != null && _isCurrent) {
        _logo = selected;
        _logoUnavailable = false;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_busy || !_isCurrent) return;
      _logoFocus.requestFocus();
      final control = _logoFocus.context;
      if (control != null) Scrollable.ensureVisible(control);
    });
  }

  void _removeLogo() {
    if (_busy || !_isCurrent) return;
    _logoFocus.requestFocus();
    setState(() {
      _logo = null;
      _logoUnavailable = false;
    });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent != true) return;
    final navigator = Navigator.of(context);
    final submitted = _name.value;
    final source = widget.source;
    final submittedLogo = _logo;
    setState(() {
      _pendingName = submitted;
      _failed = false;
      _nameProblem = null;
    });
    final ExpenseSource? created;
    final bool stale;
    try {
      if (source == null) {
        created = await widget.store.createSource(
          submitted.text,
          logoId: submittedLogo?.id,
          logoBytes: submittedLogo?.bytes,
        );
        stale = false;
      } else {
        created = null;
        stale = !await widget.store.updateCustomSourceLogo(
          source.id,
          logoId: submittedLogo?.id,
          logoBytes: submittedLogo?.bytes,
        );
      }
    } on SourceNameException catch (error) {
      if (!mounted) return;
      setState(() {
        _pendingName = null;
        _nameProblem = error.problem;
      });
      if (route?.isCurrent == true) _nameFocus.requestFocus();
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pendingName = null;
        _failed = true;
      });
      if (source == null && route?.isCurrent == true) _nameFocus.requestFocus();
      return;
    }
    if (mounted && route?.isCurrent == true) {
      navigator.pop((created: created, stale: stale));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<_SourceEditorOutcome>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _cancel();
    },
    child: _buildDialog(context),
  );

  Widget _buildDialog(BuildContext context) {
    final source = widget.source;
    final draft = _logo;
    final unknown =
        draft != null &&
        SourceLogo.fromId(draft.id) == null &&
        !DashboardIcon.isStoredId(draft.id);
    final logo = SourceTile(
      store: widget.store,
      logoId: draft?.id,
      bytes: draft?.bytes,
      onUnavailable: _logoUnavailable
          ? null
          : () {
              if (mounted && identical(draft, _logo)) {
                setState(() => _logoUnavailable = true);
              }
            },
    );
    final visibleHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).vertical;
    final compact = visibleHeight < 360;
    // Leave room for the name and its validation message above the IME.
    ButtonStyle actionStyle({bool destructive = false}) {
      final style = paymentActionStyle(context, destructive: destructive);
      if (!compact) return style;
      return style.copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 8),
        ),
      );
    }

    return AlertDialog(
      scrollable: true,
      insetPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 4)
          : null,
      titlePadding: compact ? const EdgeInsets.fromLTRB(20, 8, 20, 0) : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(20, 4, 20, 0) : null,
      actionsPadding: compact ? const EdgeInsets.fromLTRB(12, 0, 12, 4) : null,
      title: Text(
        source == null ? context.l10n.createSource : context.l10n.editLogo,
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (source == null)
            HaloTextField(
              autofocus: true,
              readOnly: _busy,
              focusNode: _nameFocus,
              label: context.l10n.name,
              controller: _name,
              errorText: switch (_nameProblem) {
                SourceNameProblem.blank => context.l10n.invalidName,
                SourceNameProblem.duplicate => context.l10n.duplicateSourceName,
                null => null,
              },
              textInputAction: TextInputAction.done,
              onEditingComplete: _submit,
              onChanged: (_) {
                final pending = _pendingName;
                if (pending != null) {
                  _name.value = pending;
                  return;
                }
                if (_nameProblem != null) setState(() => _nameProblem = null);
              },
            )
          else
            Text(source.name),
          const SizedBox(height: 14),
          if (unknown || _logoUnavailable)
            _SourceMessage(context.l10n.logoUnavailable, error: true),
          TextButton(
            autofocus: source != null,
            focusNode: _logoFocus,
            style: paymentActionStyle(context),
            onPressed: _busy ? null : _pickLogo,
            child: Row(
              children: [
                logo,
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    draft == null
                        ? context.l10n.chooseLogo
                        : context.l10n.changeLogo,
                  ),
                ),
              ],
            ),
          ),
          if (draft != null)
            TextButton(
              style: _actionStyle(context, destructive: true),
              onPressed: _busy ? null : _removeLogo,
              child: Text(context.l10n.removeLogo),
            ),
          if (_failed) ...[
            const SizedBox(height: 8),
            _SourceMessage(
              source == null
                  ? context.l10n.sourceCreateError
                  : context.l10n.logoUpdateError,
              error: true,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          style: actionStyle(destructive: true),
          onPressed: _busy ? null : _cancel,
          child: Text(context.l10n.cancel),
        ),
        Opacity(
          opacity: _canSubmit ? 1 : .46,
          child: TextButton(
            style: actionStyle().copyWith(
              backgroundColor: WidgetStatePropertyAll(
                HaloColors.of(context).accent,
              ),
              foregroundColor: WidgetStatePropertyAll(
                HaloColors.of(context).onAccent,
              ),
            ),
            onPressed: _canSubmit ? _submit : null,
            child: Text(
              source == null ? context.l10n.create : context.l10n.save,
            ),
          ),
        ),
      ],
    );
  }
}

class _SourcePanel extends StatelessWidget {
  const _SourcePanel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: HaloTypography.sectionTitle(HaloColors.of(context)),
        ),
      ),
      const SizedBox(height: 8),
      ...children,
    ],
  );
}

class _SourceMessage extends StatelessWidget {
  const _SourceMessage(this.message, {this.error = false});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: HaloTypography.summaryNote(colors)
            .copyWith(color: error ? colors.error : null),
      ),
    );
  }
}

ButtonStyle _actionStyle(BuildContext context, {bool destructive = false}) {
  final colors = HaloColors.of(context);
  return paymentControlStyle(
    context,
    padding: const EdgeInsets.symmetric(vertical: 8),
    minHeight: 44,
  ).copyWith(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? colors.soft
          : destructive
          ? colors.error
          : colors.ink,
    ),
  );
}
