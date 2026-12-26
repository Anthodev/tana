import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'halo.dart';

/// Place last in a page Stack, keyed by the save that triggered the message.
class HaloStatusAnnouncement extends StatefulWidget {
  const HaloStatusAnnouncement(this.message, {required super.key});

  final String message;

  @override
  State<HaloStatusAnnouncement> createState() => _HaloStatusAnnouncementState();
}

class _HaloStatusAnnouncementState extends State<HaloStatusAnnouncement> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 2900), () {
      setState(() => _timer = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_timer == null) return const SizedBox.shrink();
    final colors = HaloColors.of(context);
    final maxWidth = (MediaQuery.sizeOf(context).width * .9).clamp(0.0, 390.0);
    return Positioned.fill(
      bottom: 18,
      child: IgnorePointer(
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Container(
                constraints: BoxConstraints(maxWidth: maxWidth),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.ink,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  widget.message,
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(fontSize: 14.4, color: colors.paper),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
