import 'package:onespace/theme/space_design.dart';

import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'today_scope.dart';

String todayCopy(String english, String arabic) =>
    OneSpacePhrases.arabic ? arabic : english;

/// Today uses a paper veil beneath the wash so the stitched background
/// remains visible at the same strength as in the approved light preview.
/// The dark preview uses the neutral sheet without a colored wash.
Color todayCardColor(BuildContext context, String tone) {
  final design = SpaceDesign.of(context);
  if (MediaQuery.highContrastOf(context)) return design.base;
  if (design.dark) return design.base.withValues(alpha: .9);
  final wash = switch (tone) {
    'rose' => SpaceDesign.rose,
    'jade' => SpaceDesign.jade,
    'amber' => SpaceDesign.orange,
    _ => SpaceDesign.blue,
  };
  return Color.alphaBlend(
    wash.withValues(alpha: tone == 'amber' ? .15 : .103),
    design.base.withValues(alpha: .57),
  );
}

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
    final design = SpaceDesign.of(context);
    final ar = OneSpacePhrases.arabic;
    final split = greeting.indexOf(RegExp('[,،] '));
    final size = (MediaQuery.sizeOf(context).width * .089)
        .clamp(28.0, 34.5)
        .toDouble();
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, end: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  todayDate(date),
                  style: TextStyle(
                    fontSize: ar ? 14 : 11.8,
                    letterSpacing: ar ? 0 : 1.42,
                    fontWeight: FontWeight.w700,
                    color: design.sub,
                  ),
                ),
              ),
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
                      minHeight: 48,
                      maxWidth: MediaQuery.sizeOf(context).width * .39,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SpaceIcon(
                          switch (scope) {
                            TodayScope.all => Icons.layers_outlined,
                            TodayScope.mine => Icons.lock_outline,
                            TodayScope.together => Icons.people_alt_outlined,
                          },
                          color: design.link,
                          size: 17,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            _label(scope),
                            style: TextStyle(
                              fontSize: 15,
                              color: design.link,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        SpaceIcon(
                          Icons.expand_more,
                          size: 19,
                          color: design.link,
                        ),
                      ],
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
                    text: split < 0
                        ? greeting
                        : greeting.substring(0, split + 1),
                  ),
                  if (split >= 0)
                    TextSpan(
                      text: ' ${greeting.substring(split + 2)}',
                      style: TextStyle(
                        color: design.link,
                        fontStyle: ar ? FontStyle.normal : FontStyle.italic,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
              style: design
                  .title(size)
                  .copyWith(height: 1.18, letterSpacing: ar ? 0 : -1.12),
            ),
          ),
          if (!compact)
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
      ),
    );
  }
}

/// A single text line carries the living arrangement. Only a confirmed
/// partner reaches this widget, and only future meetings get a countdown.
class TodayConnection extends StatelessWidget {
  const TodayConnection({
    super.key,
    required this.partner,
    required this.onConfigure,
    this.days,
    this.unset = false,
  });
  final String partner;
  final VoidCallback onConfigure;
  final int? days;
  final bool unset;

  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    final n = days;
    final ar = OneSpacePhrases.arabic;
    final quantity = n == null || n < 0
        ? null
        : n == 0
        ? todayCopy('today', 'اليوم')
        : todayCopy(
            n == 1 ? '1 day' : '$n days',
            n == 1
                ? 'يوم واحد'
                : n == 2
                ? 'يومان'
                : n <= 10
                ? '$n أيام'
                : '$n يومًا',
          );
    const strong = TextStyle(fontWeight: FontWeight.w700);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onConfigure,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(3, 7, 3, 7),
          child: Row(
            children: [
              SpaceIcon(Icons.favorite_rounded, size: 19, color: design.pink),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (unset)
                        TextSpan(text: tt('Tell OneSpace how you live'))
                      else if (quantity != null) ...[
                        if (n == 0) ...[
                          TextSpan(
                            text: todayCopy(
                              'You see $partner ',
                              'لقاؤك مع $partner ',
                            ),
                          ),
                          TextSpan(text: quantity, style: strong),
                        ] else ...[
                          TextSpan(text: quantity, style: strong),
                          TextSpan(
                            text: todayCopy(
                              ' until you see $partner',
                              ' حتى لقائك مع $partner',
                            ),
                          ),
                        ],
                      ] else ...[
                        TextSpan(
                          text: todayCopy('Your space with ', 'مساحتك مع '),
                        ),
                        TextSpan(text: partner, style: strong),
                      ],
                    ],
                  ),
                  style: TextStyle(
                    fontSize: 15.5,
                    color: design.ink,
                    letterSpacing: ar ? 0 : -.32,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Both wide editorial cards use a single row. Content can wrap naturally
/// for large text or long names, without covering the illustration.
class TodayFeature extends StatelessWidget {
  const TodayFeature({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onOpen,
    required this.art,
    required this.tone,
    this.trailing,
    this.unread = false,
  });
  final String title, subtitle, art, tone;
  final VoidCallback onOpen;
  final Widget? trailing;
  final bool unread;
  @override
  Widget build(BuildContext context) {
    final design = SpaceDesign.of(context);
    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(16) > 22;
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Material(
        color: todayCardColor(context, tone),
        borderRadius: BorderRadius.circular(21),
        child: InkWell(
          borderRadius: BorderRadius.circular(21),
          onTap: onOpen,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 98),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 12, 9, 12),
              child: Row(
                children: [
                  SpaceArt(art, width: compact ? 60 : 82),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: design.title(21.4),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 14.6, color: design.sub),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (unread) ...[
                    const SizedBox(width: 4),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: design.pink,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox.square(dimension: 8),
                    ),
                  ],
                  trailing ??
                      SpaceIcon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: design.sub,
                      ),
                ],
              ),
            ),
          ),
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
    return TodayFeature(
      title: sender.isEmpty
          ? tt('Letters')
          : todayCopy('A letter from $sender', 'رسالة من $sender'),
      // Unopened and sealed letter text is never fetched by Today.
      subtitle: tt('{} unread').replaceFirst(
        '{}',
        MaterialLocalizations.of(context).formatDecimal(unread),
      ),
      art: 'letter',
      tone: 'rose',
      unread: true,
      onOpen: onOpen,
    );
  }
}
