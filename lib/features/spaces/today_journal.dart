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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (compact)
          Row(
            children: [
              Expanded(child: dateWidget),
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
                  constraints: const BoxConstraints(
                    minHeight: 42,
                    minWidth: 44,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (scope != TodayScope.all)
                        Text(_label(scope), style: theme.textTheme.labelMedium),
                      const SizedBox(width: 5),
                      Icon(
                        Icons.tune_rounded,
                        size: 19,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          )
        else
          dateWidget,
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
                    text: '\n${greeting.substring(split + 2)}',
                    style: TextStyle(
                      fontStyle: ar ? FontStyle.normal : FontStyle.italic,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
            style: TextStyle(
              fontFamily: ar ? null : 'Editorial',
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
              fontSize: ar ? 36 : 41,
              height: ar ? 1.28 : 1.09,
              letterSpacing: ar ? 0 : -1.35,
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
    final ar = OneSpacePhrases.arabic;
    return LayoutBuilder(
      builder: (context, box) => ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/editorial/coast.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0, .1),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xffd8a982), Color(0xff733f59)],
                    ),
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, .42, 1],
                    colors: [
                      Color(0x0f140812),
                      Color(0x11140812),
                      Color(0xca1b0e15),
                    ],
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (box.maxWidth * .635).clamp(174.0, 318.0),
                minWidth: box.maxWidth,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(19, 54, 16, 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heading,
                      style: TextStyle(
                        fontFamily: ar ? null : 'Editorial',
                        fontWeight: FontWeight.w500,
                        fontSize: 18,
                        height: 1.25,
                        color: Colors.white,
                        shadows: const [
                          Shadow(color: Colors.black54, blurRadius: 6),
                        ],
                      ),
                    ),
                    if (value.isNotEmpty)
                      Text(
                        value,
                        style: TextStyle(
                          fontFamily: ar ? null : 'Editorial',
                          fontSize: value.length > 16 ? 28 : 43,
                          letterSpacing: ar ? 0 : -1,
                          fontStyle: ar ? FontStyle.normal : FontStyle.italic,
                          height: ar ? 1.3 : 1.13,
                          color: Colors.white,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onConfigure,
                  child: Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: IconButton(
                      tooltip: tt('How we live'),
                      onPressed: onConfigure,
                      icon: const CircleAvatar(
                        backgroundColor: Color(0x770e0713),
                        radius: 15,
                        child: Icon(
                          Icons.more_horiz_rounded,
                          color: Colors.white,
                          size: 20,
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

class TodayActions extends StatelessWidget {
  const TodayActions({
    super.key,
    required this.onLove,
    required this.onCheckIn,
    required this.onPlan,
  });
  final VoidCallback? onLove;
  final VoidCallback onCheckIn, onPlan;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceEvenly,
    children: [
      if (onLove != null)
        TextButton.icon(
          onPressed: onLove,
          icon: const Icon(Icons.favorite_border, size: 17),
          label: Text(todayCopy('Send love', 'أرسل حبًا')),
        ),
      TextButton.icon(
        onPressed: onCheckIn,
        icon: const Icon(Icons.mood_outlined, size: 17),
        label: Text(todayCopy('Check in', 'شارك شعورك')),
      ),
      TextButton.icon(
        onPressed: onPlan,
        icon: const Icon(Icons.add, size: 17),
        label: Text(todayCopy('Plan', 'خطط')),
      ),
    ],
  );
}
