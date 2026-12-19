import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'today_scope.dart';

String todayCopy(String english, String arabic) =>
    OneSpacePhrases.arabic ? arabic : english;

class TodayMasthead extends StatelessWidget {
  const TodayMasthead({
    super.key,
    required this.date,
    required this.greeting,
    required this.scope,
    required this.onChanged,
  });
  final DateTime date;
  final String greeting;
  final TodayScope scope;
  final ValueChanged<TodayScope> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final ar = OneSpacePhrases.arabic;
    final dateLabel = MaterialLocalizations.of(context).formatFullDate(date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ar ? dateLabel : dateLabel.toUpperCase(),
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: ar ? 0 : 1.35,
            color: c.primary,
          ),
        ),
        const SizedBox(height: 5),
        Semantics(
          header: true,
          child: Text(
            greeting,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontSize: 31,
              fontWeight: FontWeight.w700,
              letterSpacing: ar ? 0 : -.95,
              height: 1.14,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Material(
          color: Color.alphaBlend(c.primary.withValues(alpha: .085), c.surface),
          borderRadius: BorderRadius.circular(25),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                for (final view in TodayScope.values)
                  Expanded(
                    flex: view == TodayScope.all ? 8 : 13,
                    child: Semantics(
                      selected: scope == view,
                      button: true,
                      child: Material(
                        color: scope == view ? c.surface : Colors.transparent,
                        elevation: scope == view ? 1.5 : 0,
                        shadowColor: c.primary.withValues(alpha: .25),
                        borderRadius: BorderRadius.circular(22),
                        child: InkWell(
                          key: ValueKey(view),
                          onTap: () => onChanged(view),
                          borderRadius: BorderRadius.circular(22),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                  vertical: 6,
                                ),
                                child: Text(
                                  switch (view) {
                                    TodayScope.mine => todayCopy(
                                      'My space',
                                      'مساحتي',
                                    ),
                                    TodayScope.all => tt('All'),
                                    TodayScope.together => tt('Together'),
                                  },
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: scope == view
                                        ? c.primary
                                        : c.onSurfaceVariant,
                                    fontWeight: scope == view
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// A hand-painted twilight landscape behind live content. The small lit
/// windows echo the home in the mark. No raster art or location inference.
class TodaySky extends StatelessWidget {
  const TodaySky({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final seed = base.colorScheme.primary;
    final dark = ThemeData(brightness: Brightness.dark);
    return Material(
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFF202450),
      borderRadius: BorderRadius.circular(28),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              const Color(0xFF171C4E),
              Color.lerp(const Color(0xFF35357C), seed, .14)!,
              const Color(0xFF594495),
            ],
          ),
        ),
        child: CustomPaint(
          painter: _Twilight(Directionality.of(context) == TextDirection.rtl),
          child: Theme(
            data: dark.copyWith(
              colorScheme: dark.colorScheme.copyWith(
                primary: const Color(0xFFE2DDFF),
                onSurface: Colors.white,
                onSurfaceVariant: const Color(0xFFE3E3FF),
              ),
              textTheme: dark.textTheme.apply(
                bodyColor: Colors.white,
                displayColor: Colors.white,
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
              ),
            ),
            child: DefaultTextStyle(
              style: dark.textTheme.bodyMedium!.copyWith(color: Colors.white),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 16, 46),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Twilight extends CustomPainter {
  const _Twilight(this.rtl);
  final bool rtl;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.save();
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final fill = Paint();
    fill.shader =
        const RadialGradient(colors: [Color(0xAAA779CA), Color(0x00A779CA)])
            .createShader(
              Rect.fromCircle(center: Offset(w * .91, h + 10), radius: 150),
            );
    canvas.drawRect(Offset.zero & size, fill);
    fill.shader = null;
    for (var i = 0; i < 24; i++) {
      final x = (i * 73 % 101) / 101 * w;
      final y = (i * 41 % 103) / 103 * h;
      fill.color = i % 4 == 0
          ? const Color(0xB3FFDEDD)
          : const Color(0x55E6DFFF);
      canvas.drawCircle(Offset(x, y), i % 4 == 0 ? 1.25 : .75, fill);
    }
    for (final point in [
      Offset(.67 * w, h - 33),
      Offset(.19 * w, h - 41),
      Offset(.81 * w, 19),
    ]) {
      fill.color = const Color(0xC9FFEBDB);
      final star = Path();
      for (var i = 0; i < 8; i++) {
        final radius = i.isEven ? 4.6 : 1.3;
        final x = point.dx + radius * math.cos(i * math.pi / 4);
        final y = point.dy + radius * math.sin(i * math.pi / 4);
        if (i == 0) {
          star.moveTo(x, y);
        } else {
          star.lineTo(x, y);
        }
      }
      canvas.drawPath(star..close(), fill);
    }
    final moon = Offset(w * .84, h - 33);
    fill.color = const Color(0xFFFFD5CB);
    canvas.drawCircle(moon, 10, fill);
    for (final (depth, color) in [
      (0.0, const Color(0xFF7F6BB9)),
      (8.0, const Color(0xFF514D9A)),
      (17.0, const Color(0xFF292E66)),
    ]) {
      final path = Path()..moveTo(0, h);
      for (var i = 0; i <= 70; i++) {
        final x = w * i / 70;
        path.lineTo(
          x,
          h -
              28 +
              depth +
              7 * math.sin(8 * i / 70 + depth * .26) +
              4 * math.cos(15 * i / 70),
        );
      }
      path.lineTo(w, h);
      canvas.drawPath(path..close(), fill..color = color);
    }
    final home = Offset(w * .69, h - 15);
    fill.color = const Color(0xFF272955);
    canvas.drawPath(
      Path()
        ..moveTo(home.dx - 10, home.dy)
        ..lineTo(home.dx - 10, home.dy - 12)
        ..lineTo(home.dx, home.dy - 21)
        ..lineTo(home.dx + 10, home.dy - 12)
        ..lineTo(home.dx + 10, home.dy)
        ..close(),
      fill,
    );
    fill.color = const Color(0xFFFFD0AC);
    for (final dx in [-5.0, 2.0]) {
      canvas.drawRect(Rect.fromLTWH(home.dx + dx, home.dy - 10, 3, 4), fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Twilight oldDelegate) => oldDelegate.rtl != rtl;
}

class TodayActions extends StatelessWidget {
  const TodayActions({
    super.key,
    required this.onLove,
    required this.onCheckIn,
    required this.onPlan,
  });
  final VoidCallback? onLove;
  final VoidCallback onCheckIn;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final actions = [
      if (onLove != null)
        (
          Icons.favorite_rounded,
          todayCopy('Send love', 'أرسل حبًا'),
          c.tertiary,
          onLove!,
        ),
      (
        Icons.mood_rounded,
        todayCopy('Check in', 'سجّل شعورك'),
        c.secondary,
        onCheckIn,
      ),
      (
        Icons.calendar_month_rounded,
        todayCopy('Make a plan', 'خطّط'),
        c.primary,
        onPlan,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (icon, label, tone, action) in actions)
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: action,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                tone.withValues(alpha: .13),
                                c.surface,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 25, color: tone),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
