import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'expense_source.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';
import 'source_logo_catalog.dart';

class SourceChoices extends StatefulWidget {
  const SourceChoices({
    super.key,
    required this.store,
    required this.onSelected,
    this.onManual,
  });

  final PaymentStore store;
  final ValueChanged<ExpenseSource> onSelected;
  final VoidCallback? onManual;

  @override
  State<SourceChoices> createState() => _SourceChoicesState();
}

class _SourceChoicesState extends State<SourceChoices> {
  late Future<List<ExpenseSource>> _sources;

  @override
  void initState() {
    super.initState();
    _sources = widget.store.listSources();
  }

  @override
  Widget build(BuildContext context) {
    final cardHeight = _cardHeight(context);
    return FutureBuilder<List<ExpenseSource>>(
      future: _sources,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final sources = loading || snapshot.hasError
            ? const <ExpenseSource>[]
            : snapshot.requireData;
        final choices = [
          if (widget.onManual case final onManual?)
            PaymentChoice(
              label: 'Autre',
              semanticsLabel: 'Autre : saisir un nom manuellement',
              icon: Icons.add,
              labelMaxLines: 2,
              onPressed: onManual,
            ),
          for (final source in sources) _sourceChoice(context, source),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < choices.length; index += 2) ...[
              if (index > 0) const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(height: cardHeight, child: choices[index]),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: index + 1 < choices.length
                        ? SizedBox(
                            height: cardHeight,
                            child: choices[index + 1],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ],
            if (loading)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Chargement des sources…'),
              ),
            if (!loading && snapshot.hasError)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Impossible de charger les sources.',
                        style: TextStyle(color: HaloColors.of(context).error),
                      ),
                    ),
                    HaloTextButton(
                      label: 'Réessayer',
                      onPressed: () => setState(() {
                        _sources = widget.store.listSources();
                      }),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _sourceChoice(BuildContext context, ExpenseSource source) {
    final choice = PaymentChoice(
      label: source.name,
      semanticsLabel: source.isFavorite
          ? '${source.name}, source favorite'
          : null,
      icon: source.isBuiltIn ? _builtInIcon(source.id) : null,
      image: source.isBuiltIn
          ? null
          : SourceLogoImage.resolve(store: widget.store, id: source.logoId),
      labelMaxLines: 2,
      onPressed: () => widget.onSelected(source),
    );
    if (!source.isFavorite) return choice;

    return Stack(
      fit: StackFit.expand,
      children: [
        choice,
        Positioned(
          top: 8,
          right: 8,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Icon(
                Icons.star,
                size: 14,
                color: HaloColors.of(context).dateInk,
              ),
            ),
          ),
        ),
      ],
    );
  }

  IconData? _builtInIcon(int id) {
    for (final source in BuiltInExpenseSource.values) {
      if (source.id != id) continue;
      return switch (source) {
        BuiltInExpenseSource.netflix => Icons.movie_outlined,
        BuiltInExpenseSource.spotify => Icons.graphic_eq,
        BuiltInExpenseSource.youtubePremium => Icons.smart_display_outlined,
      };
    }
    return null;
  }

  double _cardHeight(BuildContext context) {
    final style =
        Theme.of(context).textTheme.labelLarge ??
        const TextStyle(fontSize: 14, height: 1.43);
    final painter = TextPainter(
      text: TextSpan(text: 'A\nA', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final labelHeight = painter.height;
    painter.dispose();
    return 14 * 2 + SourceLogoImage.size + 7 + labelHeight + 4;
  }
}
