import '../../theme/header_art.dart';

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
    this.personal = false,
  });
  final DateTime date;
  final String greeting;
  final TodayScope scope;
  final ValueChanged<TodayScope> onChanged;
  final bool compact, personal;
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
    final heading = Semantics(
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
          fontSize: personal
              ? 27
              : ar
              ? 30
              : 31,
          letterSpacing: ar ? 0 : -1.2,
          height: 1.24,
        ),
      ),
    );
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
                        color: c.primary.withValues(alpha: .07),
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
        if (personal) PersonalMasthead(child: heading) else heading,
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

/// Personal space gets a quiet seasonal view behind the greeting. No
/// relationship prompt or shared imagery is shown before membership is known.
class PersonalMasthead extends StatelessWidget {
  const PersonalMasthead({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: AlignmentDirectional.centerStart,
    children: [
      PositionedDirectional(
        start: -16,
        end: -16,
        top: -10,
        bottom: -8,
        child: HeaderPhotograph(
          quiet: MediaQuery.textScalerOf(context).scale(16) > 21,
        ),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 142),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: FractionallySizedBox(
            widthFactor: MediaQuery.textScalerOf(context).scale(16) > 21
                ? .88
                : .53,
            alignment: AlignmentDirectional.centerStart,
            child: child,
          ),
        ),
      ),
    ],
  );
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
    final ar = OneSpacePhrases.arabic;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            const PositionedDirectional(
              start: -16,
              end: -16,
              top: -8,
              bottom: -8,
              child: HeaderPhotograph(paired: true),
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
                      end: width * .45,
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
                  backgroundColor: c.surface.withValues(alpha: .79),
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
