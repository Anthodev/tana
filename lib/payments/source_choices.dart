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
  late Future<List<ExpenseSource>> _customSources;

  @override
  void initState() {
    super.initState();
    _customSources = widget.store.listCustomSources();
  }

  @override
  Widget build(BuildContext context) {
    final cardHeight = _cardHeight(context);
    final builtIns = [
      for (final source in BuiltInExpenseSource.values)
        PaymentChoice(
          label: source.label,
          icon: switch (source) {
            BuiltInExpenseSource.netflix => Icons.movie_outlined,
            BuiltInExpenseSource.spotify => Icons.graphic_eq,
            BuiltInExpenseSource.youtubePremium => Icons.smart_display_outlined,
          },
          labelMaxLines: 2,
          onPressed: () => widget.onSelected(source.source),
        ),
    ];
    return FutureBuilder<List<ExpenseSource>>(
      future: _customSources,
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
          for (final source in sources)
            PaymentChoice(
              label: source.name,
              image: SourceLogoImage.resolve(
                store: widget.store,
                id: source.logoId,
              ),
              labelMaxLines: 2,
              onPressed: () => widget.onSelected(source),
            ),
          ...builtIns,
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
            if (snapshot.hasError)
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
                        _customSources = widget.store.listCustomSources();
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
