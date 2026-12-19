import 'package:onespace/theme/destination_mark.dart';
import 'package:onespace/theme/space_icon.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/scene.dart';
import 'package:material_ui/material_ui.dart';

/// A compact shelf of destinations. Text sets the row height so an Arabic
/// label or a large accessibility font never has to fit a fixed grid cell.
class PlanPalette extends StatelessWidget {
  const PlanPalette({super.key, required this.children, this.columns = 3});
  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 9.0;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final count = ((box.maxWidth + gap) / (128 * scale + gap))
          .floor()
          .clamp(1, columns)
          .toInt();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < children.length; i += count) ...[
            if (i != 0) const SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  for (var j = i; j < i + count; ++j)
                    Expanded(
                      child: j < children.length
                          ? children[j]
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class PaletteTile extends StatelessWidget {
  const PaletteTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone = 0,
    this.selected,
    this.compact = false,
    this.art,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int tone;
  final bool? selected;
  final bool compact;
  final DestinationArt? art;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final accent = [c.primary, c.tertiary, c.secondary][tone % 3];
    final active = selected == true;
    final ink = active ? c.onPrimary : c.onSurface;
    final bg = active
        ? c.primary
        : Color.alphaBlend(accent.withValues(alpha: .08), c.surface);
    final glyph = art != null
        ? DestinationMark(art!, size: 36)
        : SpaceIcon(
            icon,
            size: compact ? 21 : 24,
            color: active ? ink : accent,
          );
    final title = Text(
      label,
      style: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: ink,
        height: 1.32,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                bg,
                Color.alphaBlend(
                  (active ? c.onPrimary : accent).withValues(alpha: .09),
                  bg,
                ),
              ],
            ),
          ),
          child: CustomPaint(
            painter: compact
                ? null
                : _ArcPrint(
                    (active ? c.onPrimary : accent).withValues(alpha: .17),
                    Directionality.of(context) == TextDirection.rtl,
                    tone,
                  ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: compact
                        ? 14
                        : art != null
                        ? 10
                        : 13,
                  ),
                  child: compact
                      ? Row(
                          children: [
                            glyph,
                            const SizedBox(width: 10),
                            Expanded(child: title),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                glyph,
                                const Spacer(),
                                if (active || selected == null)
                                  SpaceIcon(
                                    active
                                        ? Icons.check_circle_outline
                                        : Icons.arrow_forward_rounded,
                                    size: 17,
                                    color: ink,
                                  ),
                              ],
                            ),
                            SizedBox(height: art != null ? 10 : 16),
                            title,
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArcPrint extends CustomPainter {
  const _ArcPrint(this.ink, this.rtl, this.tone);
  final Color ink;
  final bool rtl;
  final int tone;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink;
    for (var i = 0; i < 4; ++i) {
      final y = 5.0 * i;
      final x = size.width;
      canvas.drawPath(
        Path()
          ..moveTo(x * .35, -6)
          ..cubicTo(
            x * .64,
            y + 2 + (tone % 3) * 8,
            x * .55,
            43 + y,
            x + 10,
            y + 24,
          ),
        pen,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArcPrint old) =>
      old.ink != ink || old.rtl != rtl || old.tone != tone;
}

/// A section with one reading order across all form factors.
class ChapterLabel extends StatelessWidget {
  const ChapterLabel(this.title, this.icon, {super.key});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: c.primaryContainer,
              child: SpaceIcon(icon, color: c.onPrimaryContainer, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reuses each screen's own read operation, with a progress state while
/// a retry is underway. In a list only the inline notice is rendered.
class PlanNotice extends StatefulWidget {
  const PlanNotice({
    super.key,
    required this.message,
    this.mode,
    this.onRetry,
    this.icon = Icons.cloud_off_rounded,
  });
  final String message;
  final SceneMode? mode;
  final IconData icon;
  final Future<void> Function()? onRetry;

  @override
  State<PlanNotice> createState() => _PlanNoticeState();
}

class _PlanNoticeState extends State<PlanNotice> {
  bool waiting = false;

  Future<void> retry() async {
    if (waiting) return;
    setState(() => waiting = true);
    try {
      await widget.onRetry!();
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final mode = widget.mode;
    final button = FilledButton.tonalIcon(
      onPressed: waiting ? null : retry,
      icon: waiting
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const SpaceIcon(Icons.refresh_rounded),
      label: Text(tt('Retry')),
    );
    if (mode != null) {
      return SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            SceneHeader(mode: mode, title: widget.message, icon: widget.icon),
            if (widget.onRetry != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: button,
                ),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SpaceIcon(widget.icon, color: c.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.message,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ],
          ),
          if (widget.onRetry != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 36, top: 8),
              child: button,
            ),
        ],
      ),
    );
  }
}
