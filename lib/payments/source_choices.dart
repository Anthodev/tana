import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import '../l10n/l10n.dart';
import 'expense_icon.dart';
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
        final strings = context.l10n;
        final loading = snapshot.connectionState != ConnectionState.done;
        final sources = loading || snapshot.hasError
            ? const <ExpenseSource>[]
            : snapshot.requireData;
        final choices = [
          if (widget.onManual case final onManual?)
            PaymentChoice(
              label: strings.other,
              semanticsLabel: strings.otherSourceLabel,
              layout: PaymentChoiceLayout.card,
              image: const SizedBox.square(
                dimension: SourceLogoImage.size,
                child: Center(child: ExpenseGlyph(kind: ExpenseGlyphKind.edit)),
              ),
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
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(strings.loadingSources),
              ),
            if (!loading && snapshot.hasError)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        strings.sourcesLoadError,
                        style: TextStyle(color: HaloColors.of(context).error),
                      ),
                    ),
                    HaloTextButton(
                      label: strings.retry,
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
          ? context.l10n.favoriteSourceLabel(source.name)
          : null,
      layout: PaymentChoiceLayout.card,
      image: SourceTile.forSource(store: widget.store, source: source),
      labelMaxLines: 2,
      onPressed: () => widget.onSelected(source),
    );
    if (!source.isFavorite) return choice;

    return Stack(
      fit: StackFit.expand,
      children: [
        choice,
        Positioned(
          top: 6,
          right: 6,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Icon(
                Icons.star,
                size: 16,
                color: HaloColors.of(context).accent,
              ),
            ),
          ),
        ),
      ],
    );
  }

  double _cardHeight(BuildContext context) {
    const style = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
    );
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
