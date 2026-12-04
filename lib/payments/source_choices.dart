import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'expense_source.dart';
import 'payment_page_parts.dart';
import 'payment_store.dart';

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
    final choices = [
      if (widget.onManual case final onManual?)
        PaymentChoice(
          label: 'Autre',
          semanticsLabel: 'Autre : saisir un nom manuellement',
          icon: Icons.add,
          onPressed: onManual,
        ),
      for (final source in BuiltInExpenseSource.values)
        PaymentChoice(
          label: source.label,
          icon: switch (source) {
            BuiltInExpenseSource.netflix => Icons.movie_outlined,
            BuiltInExpenseSource.spotify => Icons.graphic_eq,
            BuiltInExpenseSource.youtubePremium => Icons.smart_display_outlined,
          },
          onPressed: () => widget.onSelected(source.source),
        ),
    ];
    return Column(
      children: [
        _choiceRow(choices[0], choices[1]),
        const SizedBox(height: 10),
        _choiceRow(choices[2], choices.length == 4 ? choices[3] : null),
        FutureBuilder<List<ExpenseSource>>(
          future: _customSources,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Chargement des sources…'),
              );
            }
            if (snapshot.hasError) {
              return Padding(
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
              );
            }
            final sources = snapshot.requireData;
            if (sources.isEmpty) return const SizedBox.shrink();
            return Column(
              children: [
                for (final source in sources) ...[
                  const SizedBox(height: 10),
                  PaymentChoice(
                    label: source.name,
                    onPressed: () => widget.onSelected(source),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _choiceRow(Widget first, Widget? second) => Row(
    children: [
      Expanded(child: first),
      const SizedBox(width: 10),
      Expanded(child: second ?? const SizedBox.shrink()),
    ],
  );
}
