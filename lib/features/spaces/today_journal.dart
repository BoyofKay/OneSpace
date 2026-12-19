import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'today_scope.dart';

String todayCopy(String english, String arabic) =>
    OneSpacePhrases.arabic ? arabic : english;

String todayDate(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final weekday = OneSpacePhrases.weekdaysLong[date.weekday - 1];
  return OneSpacePhrases.arabic
      ? '$weekday، ${date.day} ${OneSpacePhrases.monthsShort[date.month - 1]}'
      : '$weekday, ${months[date.month - 1]} ${date.day}'.toUpperCase();
}

String _label(TodayScope scope) => switch (scope) {
  TodayScope.all => tt('All'),
  TodayScope.together => tt('Together'),
  TodayScope.mine => todayCopy('My space', 'مساحتي'),
};

class TodayMasthead extends StatelessWidget {
  const TodayMasthead({
    super.key,
    required this.date,
    required this.greeting,
    required this.scope,
    required this.onChanged,
    this.compact = false,
  });
  final DateTime date;
  final String greeting;
  final TodayScope scope;
  final ValueChanged<TodayScope> onChanged;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ar = OneSpacePhrases.arabic;
    final split = greeting.indexOf(RegExp('[,،] '));
    final dateWidget = Text(
      todayDate(date),
      style: theme.textTheme.labelMedium?.copyWith(
        fontSize: 11,
        letterSpacing: ar ? 0 : 1.85,
        fontWeight: FontWeight.w600,
        color: theme.colorScheme.onSurface,
      ),
    );
    final c = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: dateWidget),
            if (compact)
              PopupMenuButton<TodayScope>(
                tooltip: todayCopy('Filter Today', 'تصفية اليوم'),
                initialValue: scope,
                onSelected: onChanged,
                itemBuilder: (_) => [
                  for (final view in TodayScope.values)
                    CheckedPopupMenuItem(
                      value: view,
                      checked: view == scope,
                      child: Text(_label(view)),
                    ),
                ],
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: 46,
                    maxWidth: MediaQuery.sizeOf(context).width * .39,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SpaceIcon(
                              switch (scope) {
                                TodayScope.all => Icons.layers_outlined,
                                TodayScope.mine => Icons.lock_outline,
                                TodayScope.together =>
                                  Icons.people_alt_outlined,
                              },
                              color: c.primary,
                              size: 17,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _label(scope),
                                style: theme.textTheme.labelLarge,
                              ),
                            ),
                            const SpaceIcon(Icons.expand_more, size: 17),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Semantics(
          header: true,
          label: greeting,
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: split < 0 ? greeting : greeting.substring(0, split + 1),
                ),
                if (split >= 0)
                  TextSpan(
                    text: ' ${greeting.substring(split + 2)}',
                    style: TextStyle(
                      color: c.primary,
                      fontStyle: ar ? FontStyle.normal : FontStyle.italic,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontFamily: ar ? null : 'Editorial',
              fontSize: ar ? 30 : 31,
              letterSpacing: ar ? 0 : -1.2,
              height: 1.24,
            ),
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              for (final view in TodayScope.values)
                Expanded(
                  child: Semantics(
                    selected: scope == view,
                    child: TextButton(
                      key: ValueKey(view),
                      onPressed: () => onChanged(view),
                      child: Text(_label(view)),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 13),
      ],
    );
  }
}

class TodayPhotograph extends StatelessWidget {
  const TodayPhotograph({
    super.key,
    required this.heading,
    required this.value,
    required this.onConfigure,
  });
  final String heading, value;
  final VoidCallback onConfigure;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final contrast = MediaQuery.highContrastOf(context);
    final ar = OneSpacePhrases.arabic;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Extend through the page gutters. The photo dissolves on all four
            // sides so the same pigments continue under the title and clocks.
            PositionedDirectional(
              start: -16,
              end: -16,
              top: -17,
              bottom: -15,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black,
                        Colors.black,
                        Colors.transparent,
                      ],
                      stops: [0, .25, .68, 1],
                    ).createShader(rect),
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => LinearGradient(
                        begin: rtl
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        end: rtl ? Alignment.centerLeft : Alignment.centerRight,
                        colors: [
                          Colors.transparent,
                          Colors.black12,
                          Colors.black,
                          Colors.black,
                          Colors.transparent,
                        ],
                        stops: const [0, .17, .61, .88, 1],
                      ).createShader(rect),
                      child: TweenAnimationBuilder<double>(
                        duration: still
                            ? Duration.zero
                            : const Duration(milliseconds: 1600),
                        curve: Curves.easeOutQuart,
                        tween: Tween(begin: still ? 1.0 : 1.085, end: 1),
                        child: Image.asset(
                          'assets/editorial/coast.jpg',
                          fit: BoxFit.cover,
                          alignment: const Alignment(.36, .12),
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                        builder: (_, v, child) => Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(
                            rtl ? -v : v,
                            v,
                            1,
                          ),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: AlignmentDirectional(-.45, 0),
                      radius: .64,
                      colors: [
                        c.surface.withValues(alpha: contrast ? .98 : .81),
                        c.surface.withValues(alpha: contrast ? .70 : .42),
                        c.surface.withValues(alpha: 0),
                      ],
                      stops: const [0, .55, 1],
                    ),
                  ),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onConfigure,
                borderRadius: BorderRadius.circular(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: width,
                    minHeight: (width * .56).clamp(180.0, 288.0),
                  ),
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      top: 30,
                      bottom: 30,
                      end: width * .43,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SpaceIcon(
                          Icons.favorite_rounded,
                          size: 20,
                          color: c.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          heading,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: c.onSurface,
                            fontWeight: FontWeight.w700,
                            shadows: [Shadow(color: c.surface, blurRadius: 8)],
                          ),
                        ),
                        if (value.isNotEmpty)
                          Text(
                            value,
                            style: theme.textTheme.headlineLarge?.copyWith(
                              fontSize: value.length > 16 ? 24 : 42,
                              letterSpacing: ar ? 0 : -1.4,
                              fontStyle: ar
                                  ? FontStyle.normal
                                  : FontStyle.italic,
                              fontWeight: FontWeight.w500,
                              color: c.onSurface,
                              height: ar ? 1.38 : 1.18,
                              shadows: [
                                Shadow(color: c.surface, blurRadius: 8),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 0,
              end: 0,
              child: IconButton(
                tooltip: tt('How we live'),
                onPressed: onConfigure,
                icon: CircleAvatar(
                  radius: 15,
                  backgroundColor: c.surface.withValues(alpha: .87),
                  child: SpaceIcon(
                    Icons.more_horiz,
                    color: c.primary,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class TodayLetter extends StatelessWidget {
  const TodayLetter({
    super.key,
    required this.sender,
    required this.unread,
    required this.onOpen,
  });
  final String sender;
  final int unread;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ar = OneSpacePhrases.arabic;
    final title = sender.isEmpty
        ? tt('Letters')
        : todayCopy('A letter from $sender', 'رسالة من $sender');
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Semantics(
        label: tt('{} unread').replaceFirst(
          '{}',
          MaterialLocalizations.of(context).formatDecimal(unread),
        ),
        child: Material(
          color: dark ? const Color(0xff472f36) : const Color(0xfff5e7dd),
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onOpen,
            child: Row(
              children: [
                SizedBox(
                  width: 91,
                  height: 66,
                  child: ClipRect(
                    child: Transform.rotate(
                      angle: -.24,
                      child: CustomPaint(painter: _Envelope()),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: ar ? null : 'Script',
                      fontSize: ar ? 18 : 24,
                      height: 1.3,
                      color: dark
                          ? const Color(0xfffff0e7)
                          : const Color(0xff4b1e2e),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: CircleAvatar(
                    radius: 5,
                    backgroundColor: dark
                        ? const Color(0xffffbec9)
                        : const Color(0xff803254),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Envelope extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.translate(-18, 10);
    final rect = Rect.fromLTWH(-8, 0, s.width + 12, s.height + 15);
    final body = Path()..addRect(rect);
    c.drawShadow(body, const Color(0xff603c2d), 6, false);
    c.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xffd2ad93), Color(0xfff4e4d4)],
        ).createShader(rect),
    );
    final flap = Path()
      ..moveTo(-8, 0)
      ..lineTo(46, 40)
      ..lineTo(s.width + 4, 0)
      ..close();
    c.drawShadow(flap, const Color(0xff5e3527), 4, false);
    c.drawPath(
      flap,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffebceba), Color(0xfffff5e9)],
        ).createShader(rect),
    );
    c.drawCircle(
      const Offset(46, 38),
      10,
      Paint()..color = const Color(0xff722e26),
    );
    c.drawCircle(
      const Offset(46, 38),
      8,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xffc78364),
    );
    c.drawPath(
      Path()
        ..moveTo(46, 42)
        ..cubicTo(34, 33, 45, 33, 46, 37)
        ..cubicTo(49, 31, 56, 35, 46, 42),
      Paint()..color = const Color(0xffa65745),
    );
  }

  @override
  bool shouldRepaint(_Envelope oldDelegate) => false;
}
