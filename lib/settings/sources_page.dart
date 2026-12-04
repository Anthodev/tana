import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../payments/expense_source.dart';
import '../payments/payment_page_parts.dart';
import '../payments/payment_store.dart';

class SourcesPage extends StatefulWidget {
  const SourcesPage({super.key, required this.store});

  final PaymentStore store;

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

  Future<void> _create() async {
    if (!_canAct) return;
    _dialogOpen = true;
    final created = await showDialog<bool>(
      context: context,
      requestFocus: true,
      builder: (_) => _CreateSourceDialog(store: widget.store),
    );
    _dialogOpen = false;
    if (!_isCurrent) return;
    if (created == true) {
      _reloadAfterChange('Source créée.');
    } else {
      _createFocus.requestFocus();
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
              onPressed: _deleting ? null : _create,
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
                          _buildCustomSource(context, source),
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

  Widget _buildCustomSource(BuildContext context, ExpenseSource source) {
    final colors = HaloColors.of(context);
    return Column(
      key: ValueKey(source.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(source.name)),
            const SizedBox(width: 8),
            Flexible(
              child: TextButton(
                focusNode: _failedDeleteId == source.id
                    ? _retryDeleteFocus
                    : null,
                style: _actionStyle(context, destructive: true),
                onPressed: _deleting ? null : () => _delete(source),
                child: Semantics(
                  label: 'Supprimer la source ${source.name}',
                  excludeSemantics: true,
                  child: const Text('Supprimer'),
                ),
              ),
            ),
          ],
        ),
        if (_failedDeleteId == source.id)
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

class _CreateSourceDialog extends StatefulWidget {
  const _CreateSourceDialog({required this.store});

  final PaymentStore store;

  @override
  State<_CreateSourceDialog> createState() => _CreateSourceDialogState();
}

class _CreateSourceDialogState extends State<_CreateSourceDialog> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode(debugLabel: 'sources-name');
  TextEditingValue? _pendingName;
  bool _failed = false;
  String? _nameError;

  bool get _saving => _pendingName != null;
  bool get _isCurrent => mounted && ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _cancel() {
    if (!_saving && _isCurrent) Navigator.of(context).pop<bool>();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent != true) return;
    final navigator = Navigator.of(context);
    final submitted = _name.value;
    setState(() {
      _pendingName = submitted;
      _failed = false;
      _nameError = null;
    });
    try {
      await widget.store.createSource(submitted.text);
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
      if (route?.isCurrent == true) _nameFocus.requestFocus();
      return;
    }
    if (mounted && route?.isCurrent == true) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _cancel();
    },
    child: _buildDialog(context),
  );

  Widget _buildDialog(BuildContext context) {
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
      title: const Text('Créer une source'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          HaloTextField(
            autofocus: true,
            readOnly: _saving,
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
          ),
          if (_failed) ...[
            const SizedBox(height: 8),
            const _SourceMessage('Impossible de créer la source.', error: true),
          ],
        ],
      ),
      actions: [
        TextButton(
          style: _actionStyle(context),
          onPressed: _saving ? null : _cancel,
          child: const Text('Annuler'),
        ),
        TextButton(
          style: _actionStyle(context),
          onPressed: _saving ? null : _submit,
          child: const Text('Créer'),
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
