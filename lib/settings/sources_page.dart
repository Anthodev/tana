import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../payments/dashboard_icons.dart';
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
  const SourcesPage({super.key, required this.store, this.dashboardIconsClient});

  final PaymentStore store;
  final DashboardIconsClient? dashboardIconsClient;

  @override
  State<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends State<SourcesPage> {
  final _createFocus = FocusNode(debugLabel: 'sources-create');
  final _retryDeleteFocus = FocusNode(debugLabel: 'sources-retry-delete');
  late Future<List<ExpenseSource>> _sources = widget.store.listCustomSources();
  bool _dialogOpen = false;
  bool _deleting = false;
  int? _failedDeleteId;
  String? _notice;

  bool get _isCurrent => mounted && ModalRoute.of(context)?.isCurrent == true;
  bool get _canAct => _isCurrent && !_dialogOpen && !_deleting;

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
    setState(() => _sources = widget.store.listCustomSources());
  }

  void _focusControl(FocusNode focus) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_canAct) return;
      focus.requestFocus();
      final control = focus.context;
      if (control != null) Scrollable.ensureVisible(control);
    });
  }

  void _reloadAfterChange(String notice) {
    setState(() {
      _deleting = false;
      _failedDeleteId = null;
      _notice = notice;
      _sources = widget.store.listCustomSources();
    });
    _focusControl(_createFocus);
  }

  Future<void> _openEditor({ExpenseSource? source, FocusNode? editFocus}) async {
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
      _reloadAfterChange('Cette source n’est plus disponible.');
    } else {
      _reloadAfterChange(source == null ? 'Source créée.' : 'Logo mis à jour.');
    }
  }

  Future<void> _delete(ExpenseSource source) async {
    if (!_canAct) return;
    _dialogOpen = true;
    final confirmed = await showDialog<bool>(
      context: context,
      requestFocus: true,
      builder: (context) {
        void respond(bool confirmed) {
          if (ModalRoute.of(context)?.isCurrent != true) return;
          if (confirmed) {
            setState(() {
              _deleting = true;
              _failedDeleteId = null;
              _notice = null;
            });
          }
          Navigator.of(context).pop(confirmed);
        }

        return AlertDialog(
          scrollable: true,
          title: const Text('Supprimer cette source ?'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(source.name),
              const SizedBox(height: 8),
              const Text('Les fiches existantes seront conservées.'),
            ],
          ),
          actions: [
            TextButton(
              autofocus: true,
              style: _actionStyle(context),
              onPressed: () => respond(false),
              child: const Text('Annuler'),
            ),
            TextButton(
              style: _actionStyle(context, destructive: true),
              onPressed: () => respond(true),
              child: const Text('Supprimer'),
            ),
          ],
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
      _reloadAfterChange('Source supprimée.');
    } else {
      setState(() {
        _deleting = false;
        _failedDeleteId = source.id;
      });
      _focusControl(_retryDeleteFocus);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: HaloScaffold(
      child: HaloContent(
        scrollable: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HaloPageHeader(onBack: _deleting ? null : _back),
            const SizedBox(height: 18),
            const PaymentHeading(eyebrow: 'Préférences', title: 'Sources'),
            const SizedBox(height: 18),
            HaloPrimaryButton(
              focusNode: _createFocus,
              label: 'Créer une source',
              onPressed: _deleting ? null : _openEditor,
            ),
            if (_notice case final notice?) ...[
              const SizedBox(height: 8),
              _SourceMessage(notice),
            ],
            const SizedBox(height: 18),
            _SourcePanel(
              title: 'Mes sources',
              children: [
                FutureBuilder<List<ExpenseSource>>(
                  future: _sources,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const _SourceMessage('Chargement des sources…');
                    }
                    if (snapshot.hasError) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _SourceMessage(
                            'Impossible de charger les sources.',
                            error: true,
                          ),
                          HaloTextButton(
                            label: 'Réessayer',
                            onPressed: _deleting ? null : _retry,
                          ),
                        ],
                      );
                    }
                    final sources = snapshot.requireData;
                    if (sources.isEmpty) {
                      return const _SourceMessage(
                        'Aucune source personnalisée.',
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final source in sources)
                          _CustomSourceRow(
                            key: ValueKey(source.id),
                            source: source,
                            store: widget.store,
                            deleteFocus: _failedDeleteId == source.id
                                ? _retryDeleteFocus
                                : null,
                            onEdit: _deleting
                                ? null
                                : (focus) =>
                                      _openEditor(source: source, editFocus: focus),
                            onDelete: _deleting ? null : () => _delete(source),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SourcePanel(
              title: 'Sources intégrées',
              children: [
                for (final source in BuiltInExpenseSource.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(source.label),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _CustomSourceRow extends StatefulWidget {
  const _CustomSourceRow({
    required super.key,
    required this.source,
    required this.store,
    required this.deleteFocus,
    required this.onEdit,
    required this.onDelete,
  });

  final ExpenseSource source;
  final PaymentStore store;
  final FocusNode? deleteFocus;
  final ValueChanged<FocusNode>? onEdit;
  final VoidCallback? onDelete;

  @override
  State<_CustomSourceRow> createState() => _CustomSourceRowState();
}

class _CustomSourceRowState extends State<_CustomSourceRow> {
  final _editFocus = FocusNode(debugLabel: 'sources-edit-logo');

  @override
  void dispose() {
    _editFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = HaloColors.of(context);
    final source = widget.source;
    final logo = SourceLogoImage.resolve(store: widget.store, id: source.logoId);
    final onEdit = widget.onEdit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (logo != null) ...[
              logo,
              const SizedBox(width: 8),
            ],
            Expanded(child: Text(source.name)),
          ],
        ),
        Wrap(
          children: [
            TextButton(
              focusNode: _editFocus,
              style: _actionStyle(context),
              onPressed: onEdit == null ? null : () => onEdit(_editFocus),
              child: Semantics(
                label: 'Modifier le logo de la source ${source.name}',
                excludeSemantics: true,
                child: const Text('Modifier le logo'),
              ),
            ),
            TextButton(
              focusNode: widget.deleteFocus,
              style: _actionStyle(context, destructive: true),
              onPressed: widget.onDelete,
              child: Semantics(
                label: 'Supprimer la source ${source.name}',
                excludeSemantics: true,
                child: const Text('Supprimer'),
              ),
            ),
          ],
        ),
        if (widget.deleteFocus != null)
          const _SourceMessage(
            'Impossible de supprimer la source.',
            error: true,
          ),
        const SizedBox(height: 4),
        Divider(height: 1, color: colors.inputRim),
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
  bool _pickerOpen = false;
  TextEditingValue? _pendingName;
  bool _failed = false;
  String? _nameError;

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
      if (selected != null && _isCurrent) _logo = selected;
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
    setState(() => _logo = null);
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
      _nameError = null;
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
        _nameError = switch (error.problem) {
          SourceNameProblem.blank => 'Indiquez un nom.',
          SourceNameProblem.duplicate => 'Ce nom de source existe déjà.',
        };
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
    final logo = SourceLogoImage.resolve(
      store: widget.store,
      id: draft?.id,
      bytes: draft?.bytes,
    );
    final visibleHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).vertical;
    final compact = visibleHeight < 360;
    return AlertDialog(
      scrollable: true,
      insetPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 24, vertical: 4)
          : null,
      titlePadding: compact ? const EdgeInsets.fromLTRB(20, 8, 20, 0) : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(20, 4, 20, 0) : null,
      actionsPadding: compact ? const EdgeInsets.fromLTRB(12, 0, 12, 4) : null,
      title: Text(source == null ? 'Créer une source' : 'Modifier le logo'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (source == null)
            HaloTextField(
              autofocus: true,
              readOnly: _busy,
              focusNode: _nameFocus,
              label: 'Nom',
              controller: _name,
              errorText: _nameError,
              textInputAction: TextInputAction.done,
              onEditingComplete: _submit,
              onChanged: (_) {
                final pending = _pendingName;
                if (pending != null) {
                  _name.value = pending;
                  return;
                }
                if (_nameError != null) setState(() => _nameError = null);
              },
            )
          else
            Text(source.name),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?logo,
              TextButton(
                autofocus: source != null,
                focusNode: _logoFocus,
                style: _actionStyle(context),
                onPressed: _busy ? null : _pickLogo,
                child: Text(draft == null ? 'Choisir un logo' : 'Changer le logo'),
              ),
              if (draft != null)
                TextButton(
                  style: _actionStyle(context),
                  onPressed: _busy ? null : _removeLogo,
                  child: const Text('Retirer le logo'),
                ),
            ],
          ),
          if (_failed) ...[
            const SizedBox(height: 8),
            _SourceMessage(
              source == null
                  ? 'Impossible de créer la source.'
                  : 'Impossible de modifier le logo.',
              error: true,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          style: _actionStyle(context),
          onPressed: _busy ? null : _cancel,
          child: const Text('Annuler'),
        ),
        TextButton(
          style: _actionStyle(context),
          onPressed: _canSubmit ? _submit : null,
          child: Text(source == null ? 'Créer' : 'Enregistrer'),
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
  Widget build(BuildContext context) => HaloPanel(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: HaloTypography.fieldLabel(HaloColors.of(context)),
          ),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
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
        style: HaloTypography.summaryNote(colors).copyWith(
          color: error ? colors.error : null,
        ),
      ),
    );
  }
}

ButtonStyle _actionStyle(BuildContext context, {bool destructive = false}) {
  final colors = HaloColors.of(context);
  return paymentControlStyle(
    context,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
