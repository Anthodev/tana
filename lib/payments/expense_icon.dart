import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../halo/halo.dart';
import 'dashboard_icons.dart';
import 'expense_source.dart';
import 'payment.dart';
import 'payment_store.dart';
import 'recurrence.dart';
import 'source_logo_catalog.dart';

/// One snapshot per surface. Replacing the scope refreshes the catalog after
/// settings; rebuilding rows or switching months does not query it again.
class ExpenseIconScope extends StatefulWidget {
  const ExpenseIconScope({super.key, required this.store, required this.child});

  final PaymentStore store;
  final Widget child;

  @override
  State<ExpenseIconScope> createState() => _ExpenseIconScopeState();
}

class _ExpenseIconScopeState extends State<ExpenseIconScope> {
  late Future<_Catalog> _catalog = _Catalog.load(widget.store);

  @override
  void didUpdateWidget(ExpenseIconScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store)) {
      _catalog = _Catalog.load(widget.store);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Catalog>(
    key: ObjectKey(widget.store),
    future: _catalog,
    builder: (context, snapshot) =>
        _IconData(catalog: snapshot.data, child: widget.child),
  );
}

class _Catalog {
  _Catalog(this.store, this.logos);

  final PaymentStore store;
  final Map<int, String?> logos;
  final _images = <String, Future<Uint8List?>>{};

  static Future<_Catalog> load(PaymentStore store) async {
    final sources = await store.listSources();
    return _Catalog(store, {
      for (final source in sources) source.id: source.logoId,
    });
  }

  Future<Uint8List?> bytes(String id) =>
      _images.putIfAbsent(id, () async => store.loadSourceLogo(id));
}

class _IconData extends InheritedWidget {
  const _IconData({required this.catalog, required super.child});

  final _Catalog? catalog;

  @override
  bool updateShouldNotify(_IconData oldWidget) => oldWidget.catalog != catalog;
}

class ExpenseIcon extends StatelessWidget {
  const ExpenseIcon({super.key, required this.store, required this.expense});

  final PaymentStore store;
  final LedgerExpense expense;

  @override
  Widget build(BuildContext context) {
    final (sourceId, kind) = switch (expense) {
      Payment(:final sourceId, :final isPreorder) => (
        sourceId,
        isPreorder ? ExpenseGlyphKind.preorder : ExpenseGlyphKind.payment,
      ),
      RecurringOccurrence(:final charge) => (
        charge.sourceId,
        charge.kind == RecurringKind.subscription
            ? ExpenseGlyphKind.subscription
            : ExpenseGlyphKind.payment,
      ),
      InstallmentOccurrence(:final purchase) => (
        purchase.sourceId,
        ExpenseGlyphKind.payment,
      ),
    };
    final catalog = context
        .dependOnInheritedWidgetOfExactType<_IconData>()
        ?.catalog;
    final id = identical(catalog?.store, store)
        ? catalog?.logos[sourceId]
        : null;
    return SourceTile(
      store: store,
      logoId: id,
      kind: kind,
      storedBytes: id != null && DashboardIcon.isStoredId(id)
          ? catalog!.bytes(id)
          : null,
    );
  }
}

/// Decorative tile shared by the ledger, source choices and source editors.
class SourceTile extends StatelessWidget {
  const SourceTile({
    super.key,
    required this.store,
    this.logoId,
    this.kind = ExpenseGlyphKind.source,
    this.bytes,
    this.storedBytes,
    this.onUnavailable,
  });

  factory SourceTile.forSource({
    required PaymentStore store,
    required ExpenseSource source,
  }) {
    final builtIn = source.isBuiltIn
        ? BuiltInExpenseSource.values
              .where((item) => item.id == source.id)
              .firstOrNull
        : null;
    final kind = switch (builtIn) {
      BuiltInExpenseSource.netflix ||
      BuiltInExpenseSource.youtubePremium => ExpenseGlyphKind.video,
      BuiltInExpenseSource.spotify => ExpenseGlyphKind.music,
      null => ExpenseGlyphKind.source,
    };
    return SourceTile(store: store, logoId: source.logoId, kind: kind);
  }

  final PaymentStore store;
  final String? logoId;
  final ExpenseGlyphKind kind;
  final Uint8List? bytes;
  final Future<Uint8List?>? storedBytes;
  final VoidCallback? onUnavailable;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(child: ExpenseGlyph(kind: kind));
    return SizedBox.square(
      dimension: SourceLogoImage.size,
      child:
          SourceLogoImage.resolve(
            store: store,
            id: logoId,
            bytes: bytes,
            storedBytes: storedBytes,
            onUnavailable: onUnavailable,
            fallback: fallback,
          ) ??
          fallback,
    );
  }
}

enum ExpenseGlyphKind {
  payment,
  preorder,
  subscription,
  source,
  music,
  video,
  edit,
}

class ExpenseGlyph extends StatelessWidget {
  const ExpenseGlyph({
    super.key,
    required this.kind,
    this.size = 23,
    this.color,
  });

  final ExpenseGlyphKind kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GlyphPainter(kind, color ?? HaloColors.of(context).day),
  );
}

/// Paths from the approved 24-unit mobile reference.
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.kind, this.color);

  final ExpenseGlyphKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.7;
    final path = Path();
    switch (kind) {
      case ExpenseGlyphKind.payment:
        path
          ..moveTo(5, 7)
          ..lineTo(19, 7)
          ..lineTo(20.5, 21)
          ..lineTo(3.5, 21)
          ..close()
          ..moveTo(9, 9)
          ..lineTo(9, 6)
          ..arcToPoint(const Offset(15, 6), radius: const Radius.circular(3))
          ..lineTo(15, 9);
      case ExpenseGlyphKind.preorder:
        path
          ..moveTo(3, 7)
          ..lineTo(12, 2)
          ..lineTo(21, 7)
          ..lineTo(21, 17)
          ..lineTo(12, 22)
          ..lineTo(3, 17)
          ..close()
          ..moveTo(3, 7)
          ..lineTo(12, 12)
          ..lineTo(21, 7)
          ..moveTo(12, 12)
          ..lineTo(12, 22)
          ..moveTo(8, 4.5)
          ..lineTo(17, 9.5);
      case ExpenseGlyphKind.subscription:
        path
          ..moveTo(3, 11)
          ..lineTo(3, 9)
          ..arcToPoint(const Offset(6, 6), radius: const Radius.circular(3))
          ..lineTo(20, 6)
          ..moveTo(16, 2)
          ..lineTo(20, 6)
          ..lineTo(16, 10)
          ..moveTo(21, 13)
          ..lineTo(21, 15)
          ..arcToPoint(const Offset(18, 18), radius: const Radius.circular(3))
          ..lineTo(4, 18)
          ..moveTo(8, 14)
          ..lineTo(4, 18)
          ..lineTo(8, 22);
      case ExpenseGlyphKind.source:
        path
          ..moveTo(3, 4)
          ..lineTo(12, 4)
          ..lineTo(21, 13)
          ..lineTo(13, 21)
          ..lineTo(3, 11)
          ..close()
          ..moveTo(8, 8)
          ..lineTo(8.1, 8);
      case ExpenseGlyphKind.music:
        path
          ..moveTo(9, 17)
          ..lineTo(9, 6)
          ..lineTo(20, 3)
          ..lineTo(20, 15)
          ..moveTo(9, 17)
          ..arcToPoint(
            const Offset(6, 14),
            radius: const Radius.circular(3),
            largeArc: true,
          )
          ..lineTo(9, 14)
          ..moveTo(20, 15)
          ..arcToPoint(
            const Offset(17, 12),
            radius: const Radius.circular(3),
            largeArc: true,
          )
          ..lineTo(20, 12);
      case ExpenseGlyphKind.video:
        path
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTRB(3, 5, 21, 19),
              const Radius.circular(2),
            ),
          )
          ..moveTo(10, 9)
          ..lineTo(15, 12)
          ..lineTo(10, 15)
          ..close();
      case ExpenseGlyphKind.edit:
        path
          ..moveTo(4, 16)
          ..lineTo(17, 3)
          ..lineTo(21, 7)
          ..lineTo(8, 20)
          ..lineTo(3, 21)
          ..close()
          ..moveTo(14, 6)
          ..lineTo(18, 10);
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
