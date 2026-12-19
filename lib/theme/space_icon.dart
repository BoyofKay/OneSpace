import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// OneSpace's small illustrations share a 24-unit grid, rounded ink lines and
/// translucent washes. The caller keeps its original icon identity, including
/// the directional and accessible behaviour of a Flutter Icon.
class SpaceIcon extends Icon {
  const SpaceIcon(
    super.icon, {
    super.key,
    super.size,
    super.fill,
    super.weight,
    super.grade,
    super.opticalSize,
    super.color,
    super.shadows,
    super.semanticLabel,
    super.textDirection,
    super.applyTextScaling,
    super.blendMode,
    super.fontWeight,
  });

  static final _drawings = <IconData, _Drawing>{
    for (final drawing in _Drawing.values)
      for (final symbol in drawing.symbols) symbol: drawing,
  };

  @override
  Widget build(BuildContext context) {
    final symbol = icon;
    final drawing = _drawings[symbol];
    if (symbol == null || drawing == null) return super.build(context);

    final inherited = IconTheme.of(context);
    final direction = textDirection ?? Directionality.of(context);
    final base = size ?? inherited.size ?? 24.0;
    final scaled = applyTextScaling ?? inherited.applyTextScaling ?? false;
    final edge = scaled ? MediaQuery.textScalerOf(context).scale(base) : base;
    final colors = Theme.of(context).colorScheme;
    final raw = color ?? inherited.color ?? colors.onSurface;
    final ink = raw.withValues(alpha: raw.a * (inherited.opacity ?? 1));
    final wash = Color.lerp(ink, colors.tertiary, .35)!.withValues(
      alpha:
          ink.a * (MediaQuery.maybeHighContrastOf(context) == true ? .34 : .22),
    );
    final penWeight = ((weight ?? inherited.weight ?? 400) / 400).clamp(
      .8,
      1.35,
    );
    final stroke =
        (edge < 19
            ? 1.92
            : edge > 36
            ? 1.5
            : 1.7) *
        penWeight;
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: edge,
          child: Center(
            child: CustomPaint(
              size: Size.square(edge),
              painter: _Illustration(
                drawing,
                ink,
                wash,
                stroke,
                direction == TextDirection.rtl && symbol.matchTextDirection,
                shadows ?? inherited.shadows,
                blendMode ?? BlendMode.srcOver,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Drawing {
  home([Icons.home_outlined]),
  homeLit([Icons.home_rounded]),
  calendar([
    Icons.event_outlined,
    Icons.calendar_today_outlined,
    Icons.calendar_month_outlined,
    Icons.date_range_outlined,
    Icons.today_outlined,
  ]),
  calendarLit([Icons.calendar_today, Icons.event]),
  calendarCheck([
    Icons.event_available_outlined,
    Icons.event_available_rounded,
  ]),
  calendarEdit([Icons.edit_calendar_outlined]),
  heart([
    Icons.favorite_outline,
    Icons.favorite_border,
    Icons.favorite_border_rounded,
    Icons.favorite_outline_rounded,
  ]),
  heartLit([Icons.favorite, Icons.favorite_rounded]),
  care([
    Icons.volunteer_activism,
    Icons.volunteer_activism_outlined,
    Icons.volunteer_activism_rounded,
  ]),
  album([
    Icons.photo_library_outlined,
    Icons.collections_outlined,
    Icons.photo_album_outlined,
  ]),
  albumLit([Icons.photo_library]),
  picture([Icons.image_outlined, Icons.photo_outlined]),
  pictureAdd([Icons.add_photo_alternate_outlined]),
  camera([Icons.photo_camera_outlined]),
  selfie([Icons.photo_camera_front_outlined]),
  cameraAdd([Icons.add_a_photo_outlined]),
  book([Icons.auto_stories_outlined, Icons.menu_book_outlined]),
  note([
    Icons.sticky_note_2_outlined,
    Icons.note_alt_outlined,
    Icons.note_outlined,
    Icons.description_outlined,
    Icons.notes,
    Icons.notes_outlined,
    Icons.notes_rounded,
  ]),
  noteAdd([Icons.note_add_outlined]),
  noteEdit([
    Icons.edit_note,
    Icons.edit_note_outlined,
    Icons.edit_note_rounded,
  ]),
  pen([Icons.edit, Icons.edit_outlined, Icons.draw_outlined]),
  star([
    Icons.star_border,
    Icons.star_border_rounded,
    Icons.star_outline,
    Icons.star_outline_rounded,
  ]),
  starLit([Icons.star, Icons.star_rounded]),
  magic([
    Icons.auto_awesome,
    Icons.auto_awesome_outlined,
    Icons.auto_awesome_rounded,
  ]),
  gift([Icons.card_giftcard_outlined]),
  cake([Icons.cake_outlined]),
  party([Icons.celebration_outlined]),
  flower([Icons.local_florist_outlined]),
  leaf([Icons.eco_outlined, Icons.spa_outlined]),
  day([Icons.wb_sunny_outlined, Icons.light_mode_outlined]),
  night([
    Icons.dark_mode_outlined,
    Icons.bedtime_outlined,
    Icons.nights_stay_outlined,
    Icons.nightlight_round,
  ]),
  alarm([Icons.alarm_outlined, Icons.alarm_rounded]),
  alarmAdd([Icons.alarm_add_outlined, Icons.add_alarm_outlined]),
  clock([Icons.schedule, Icons.schedule_outlined, Icons.schedule_rounded]),
  history([
    Icons.history,
    Icons.history_outlined,
    Icons.history_rounded,
    Icons.restore,
    Icons.restore_rounded,
    Icons.restore_outlined,
  ]),
  timer([
    Icons.hourglass_bottom_outlined,
    Icons.hourglass_bottom_rounded,
    Icons.hourglass_empty,
  ]),
  bell([
    Icons.notifications_outlined,
    Icons.notifications_none_outlined,
    Icons.notifications_none_rounded,
  ]),
  ring([Icons.notifications_active_outlined]),
  list([
    Icons.checklist,
    Icons.checklist_rounded,
    Icons.checklist_outlined,
    Icons.fact_check_outlined,
    Icons.list_alt_outlined,
  ]),
  task([Icons.add_task_outlined]),
  tick([Icons.check, Icons.done, Icons.check_rounded]),
  tickRing([
    Icons.task_alt,
    Icons.task_alt_rounded,
    Icons.check_circle_outline,
  ]),
  tickDone([Icons.check_circle, Icons.check_circle_rounded]),
  suitcase([Icons.luggage, Icons.luggage_outlined]),
  flight([Icons.flight, Icons.flight_outlined, Icons.flight_rounded]),
  takeoff([
    Icons.flight_takeoff,
    Icons.flight_takeoff_outlined,
    Icons.flight_takeoff_rounded,
  ]),
  landing([Icons.flight_land_outlined]),
  ticket([Icons.confirmation_number_outlined, Icons.local_activity_outlined]),
  map([Icons.map_outlined]),
  compass([Icons.explore, Icons.explore_outlined]),
  place([Icons.place_outlined, Icons.location_on]),
  route([Icons.route_outlined, Icons.timeline, Icons.linear_scale]),
  globe([
    Icons.language,
    Icons.language_rounded,
    Icons.public,
    Icons.public_outlined,
    Icons.public_rounded,
  ]),
  research([
    Icons.travel_explore,
    Icons.travel_explore_outlined,
    Icons.travel_explore_rounded,
  ]),
  coffee([Icons.local_cafe_outlined]),
  food([Icons.restaurant_outlined]),
  card([
    Icons.contacts_outlined,
    Icons.badge_outlined,
    Icons.contact_phone_outlined,
  ]),
  person([Icons.person_outline, Icons.person_outline_rounded]),
  people([
    Icons.people_outline,
    Icons.people_alt_outlined,
    Icons.people_outline_rounded,
    Icons.group_outlined,
  ]),
  personAdd([
    Icons.person_add_alt_outlined,
    Icons.person_add_alt_1,
    Icons.person_add_alt_1_rounded,
  ]),
  personRemove([Icons.person_remove_outlined]),
  face([Icons.mood_outlined, Icons.emoji_emotions_outlined]),
  mail([
    Icons.mail_outline,
    Icons.mail_outline_rounded,
    Icons.mail_outlined,
    Icons.email_outlined,
    Icons.local_post_office_outlined,
  ]),
  mailRead([Icons.mark_email_read_outlined]),
  mailNew([Icons.mark_email_unread_outlined]),
  chat([Icons.chat_bubble_outline, Icons.sms_outlined]),
  forum([Icons.forum_outlined]),
  send([Icons.send_outlined, Icons.send_rounded]),
  movie([
    Icons.movie_outlined,
    Icons.theaters_outlined,
    Icons.movie_creation_outlined,
  ]),
  phone([
    Icons.phone_outlined,
    Icons.call_outlined,
    Icons.phone_in_talk_outlined,
  ]),
  mic([
    Icons.mic_none_outlined,
    Icons.mic_none_rounded,
    Icons.mic,
    Icons.mic_rounded,
  ]),
  lock([Icons.lock_outline, Icons.lock_outline_rounded]),
  lockClosed([Icons.lock_rounded]),
  shield([
    Icons.privacy_tip_outlined,
    Icons.verified_user_outlined,
    Icons.shield_outlined,
  ]),
  eye([Icons.visibility_outlined]),
  hidden([Icons.visibility_off_outlined]),
  pin([Icons.push_pin, Icons.push_pin_outlined, Icons.push_pin_rounded]),
  flag([Icons.flag_outlined]),
  tag([Icons.sell_outlined, Icons.label_outline]),
  bookmark([Icons.bookmark_border]),
  bookmarkLit([Icons.bookmark]),
  bookmarkAdd([Icons.bookmark_add_outlined]),
  inbox([Icons.inbox_outlined]),
  archive([Icons.archive_outlined, Icons.inventory_2_outlined]),
  bag([Icons.shopping_bag_outlined]),
  cash([Icons.payments_outlined]),
  job([Icons.work_outline]),
  idea([Icons.lightbulb_outline]),
  color([Icons.palette_outlined]),
  settings([Icons.tune, Icons.tune_rounded, Icons.tune_outlined]),
  delete([Icons.delete_outline, Icons.delete_outline_rounded, Icons.delete]),
  search([Icons.search, Icons.search_rounded]),
  open([Icons.open_in_new]),
  link([Icons.link, Icons.link_rounded]),
  linkAdd([Icons.add_link, Icons.add_link_outlined]),
  linkOff([Icons.link_off, Icons.link_off_rounded, Icons.link_off_outlined]),
  share([Icons.share, Icons.hub_outlined]),
  copy([Icons.copy, Icons.copy_outlined]),
  reload([Icons.refresh, Icons.refresh_rounded]),
  add([Icons.add, Icons.add_rounded, Icons.add_outlined]),
  subtract([Icons.remove]),
  addRing([Icons.add_circle_outline]),
  minusRing([Icons.remove_circle_outline]),
  close([Icons.close, Icons.close_rounded, Icons.clear]),
  next([
    Icons.chevron_right,
    Icons.chevron_right_rounded,
    Icons.arrow_forward_ios,
    Icons.arrow_forward_ios_rounded,
  ]),
  previous([Icons.chevron_left]),
  down([
    Icons.expand_more,
    Icons.expand_more_rounded,
    Icons.keyboard_arrow_down_rounded,
  ]),
  up([Icons.expand_less]),
  forward([
    Icons.arrow_forward,
    Icons.arrow_forward_rounded,
    Icons.arrow_right_alt,
  ]),
  back([Icons.arrow_back]),
  info([Icons.info_outline, Icons.info_outline_rounded]),
  help([Icons.help_outline]),
  warning([Icons.error_outline, Icons.error_outline_rounded]),
  more([Icons.more_horiz, Icons.more_horiz_rounded]),
  moreVertical([Icons.more_vert]);

  const _Drawing(this.symbols);
  final List<IconData> symbols;
}

class _Illustration extends CustomPainter {
  const _Illustration(
    this.drawing,
    this.ink,
    this.wash,
    this.stroke,
    this.mirror,
    this.shadows,
    this.mode,
  );
  final _Drawing drawing;
  final Color ink, wash;
  final double stroke;
  final bool mirror;
  final List<Shadow>? shadows;
  final BlendMode mode;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.shortestSide / 24;
    canvas.save();
    canvas.translate(
      (size.width - size.shortestSide) / 2,
      (size.height - size.shortestSide) / 2,
    );
    canvas.scale(scale);
    if (mirror) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    if (shadows != null) {
      for (final shadow in shadows!) {
        canvas.save();
        canvas.translate(shadow.offset.dx / scale, shadow.offset.dy / scale);
        final paint = shadow.toPaint();
        _Nib(
          canvas,
          shadow.color,
          shadow.color.withValues(alpha: shadow.color.a * .25),
          stroke,
          mode,
          paint.maskFilter,
        ).draw(drawing);
        canvas.restore();
      }
    }
    _Nib(canvas, ink, wash, stroke, mode, null).draw(drawing);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Illustration old) =>
      old.drawing != drawing ||
      old.ink != ink ||
      old.wash != wash ||
      old.stroke != stroke ||
      old.mirror != mirror ||
      old.shadows != shadows ||
      old.mode != mode;
}

/// Local drawing tools. Use one paint per glyph, reusing it for every layer.
class _Nib {
  _Nib(
    this.c,
    this.ink,
    this.wash,
    this.width,
    BlendMode mode,
    MaskFilter? shadow,
  ) {
    pen
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..blendMode = mode
      ..maskFilter = shadow;
  }
  final Canvas c;
  final Color ink, wash;
  final double width;
  final pen = Paint();

  Path p(double x, double y) => Path()..moveTo(x, y);
  Path oval(double x, double y, double radius) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));
  Path box(double left, double top, double right, double bottom, double r) =>
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(left, top, right, bottom),
          Radius.circular(r),
        ),
      );
  void fill(Path path, [Color? shade]) => c.drawPath(
    path,
    pen
      ..style = PaintingStyle.fill
      ..color = shade ?? wash,
  );
  void trace(Path path, [double? w]) => c.drawPath(
    path,
    pen
      ..style = PaintingStyle.stroke
      ..strokeWidth = w ?? width
      ..color = ink,
  );
  void tile(Path path, {bool solid = false}) {
    fill(path, solid ? ink : wash);
    trace(path);
  }

  void dot(double x, double y, [double r = 1.16]) => fill(oval(x, y, r), ink);
  void line(double a, double b, double x, double y, [double? w]) =>
      trace(p(a, b)..lineTo(x, y), w);
  void plus(double x, double y, double r) {
    line(x - r, y, x + r, y);
    line(x, y - r, x, y + r);
  }

  void check(double x, double y, double r) => trace(
    p(x - r, y)
      ..lineTo(x - r * .26, y + r * .69)
      ..lineTo(x + r, y - r * .71),
  );
  void rotate(double angle, void Function() paint) {
    c.save();
    c.translate(12, 12);
    c.rotate(angle);
    c.translate(-12, -12);
    paint();
    c.restore();
  }

  void glint(double x, double y, double r) {
    fill(
      p(x, y - r)
        ..quadraticBezierTo(x + .14 * r, y - .12 * r, x + r, y)
        ..quadraticBezierTo(x + .12 * r, y + .14 * r, x, y + r)
        ..quadraticBezierTo(x - .15 * r, y + .13 * r, x - r, y)
        ..quadraticBezierTo(x - .14 * r, y - .16 * r, x, y - r)
        ..close(),
      ink,
    );
  }

  void draw(_Drawing d) {
    switch (d) {
      // Home and the three other primary destinations.
      case _Drawing.home:
      case _Drawing.homeLit:
        final house = p(3.6, 10)
          ..lineTo(10, 4)
          ..quadraticBezierTo(12, 2, 14, 4)
          ..lineTo(20.4, 10)
          ..lineTo(20.4, 17.6)
          ..quadraticBezierTo(20.4, 21, 17, 21)
          ..lineTo(7, 21)
          ..quadraticBezierTo(3.6, 21, 3.6, 17.6)
          ..close();
        final door = p(9, 21)
          ..lineTo(9, 16)
          ..cubicTo(9, 12, 15, 12, 15, 16)
          ..lineTo(15, 21);
        if (d == _Drawing.homeLit) {
          fill(
            Path.combine(PathOperation.difference, house, door..close()),
            ink,
          );
        } else {
          tile(house);
          trace(door);
          dot(12, 9, 1.3);
        }
        trace(
          p(2, 11.4)
            ..lineTo(10, 4)
            ..quadraticBezierTo(12, 2, 14, 4)
            ..lineTo(22, 11.4),
        );
      case _Drawing.calendar:
      case _Drawing.calendarLit:
      case _Drawing.calendarEdit:
      case _Drawing.calendarCheck:
        final page = box(3, 4.7, 21, 21, 3.8);
        if (d == _Drawing.calendarEdit) {
          fill(page);
          trace(
            p(9, 21)
              ..lineTo(7, 21)
              ..quadraticBezierTo(3, 21, 3, 17)
              ..lineTo(3, 8)
              ..quadraticBezierTo(3, 4.7, 7, 4.7)
              ..lineTo(17, 4.7)
              ..quadraticBezierTo(21, 4.7, 21, 8)
              ..lineTo(21, 10),
          );
          tile(
            p(12, 21)
              ..lineTo(13, 18)
              ..lineTo(18.5, 12.5)
              ..quadraticBezierTo(22.8, 11, 21.3, 15.2)
              ..lineTo(15.4, 20.3)
              ..close(),
          );
        } else {
          tile(page);
        }
        line(8, 2.6, 8, 6.6, 2);
        line(16, 2.6, 16, 6.6, 2);
        line(3, 9, 21, 9);
        if (d == _Drawing.calendarCheck) {
          check(12, 14.7, 3.8);
        } else if (d == _Drawing.calendarLit) {
          final solid = box(3, 8, 21, 21, 3)
            ..addOval(
              Rect.fromCircle(center: const Offset(12, 14.5), radius: 2.5),
            )
            ..fillType = PathFillType.evenOdd;
          fill(solid, ink);
        } else {
          dot(7.9, 13.1);
          dot(7.9, 17);
          if (d == _Drawing.calendar) {
            dot(12.1, 13.1);
            dot(12.1, 17);
            glint(16.6, 14.5, 2.65);
          }
        }
      case _Drawing.heart:
      case _Drawing.heartLit:
      case _Drawing.care:
        if (d == _Drawing.care) {
          c.save();
          c.translate(7, -.2);
          c.scale(.6);
        }
        final heart = p(12, 20.7)
          ..cubicTo(8.4, 18.7, 2.4, 14, 2.4, 9)
          ..cubicTo(2.4, 3.4, 8.6, 1.1, 12, 6.5)
          ..cubicTo(15.7, 1.1, 21.6, 3.6, 21.6, 9)
          ..cubicTo(21.6, 13.9, 15.7, 18.5, 12, 20.7)
          ..close();
        tile(heart, solid: d == _Drawing.heartLit);
        if (d == _Drawing.heart) {
          trace(p(5.7, 9.4)..quadraticBezierTo(5.7, 7.2, 7.4, 7.1), 1.45);
        }
        if (d == _Drawing.care) {
          c.restore();
          tile(
            p(2, 13.2)
              ..lineTo(8, 13.2)
              ..quadraticBezierTo(10, 13.2, 12, 16)
              ..lineTo(16, 16)
              ..lineTo(20, 14.2)
              ..quadraticBezierTo(23, 14.4, 21, 17)
              ..lineTo(14, 21)
              ..quadraticBezierTo(12, 22, 9, 20.3)
              ..lineTo(5, 18.5)
              ..lineTo(2, 18.5)
              ..close(),
          );
          line(9.5, 16, 13, 16);
        }
      case _Drawing.album:
      case _Drawing.albumLit:
      case _Drawing.picture:
      case _Drawing.pictureAdd:
        final stack = d == _Drawing.album || d == _Drawing.albumLit;
        if (stack) {
          trace(
            p(2.4, 6)
              ..lineTo(2.4, 18)
              ..quadraticBezierTo(2.4, 21.8, 6, 21.8)
              ..lineTo(18, 21.8),
          );
          c.save();
          c.translate(3.3, .4);
          c.scale(.87);
        }
        final frame = box(2.5, 3.4, 21.5, 20.6, 3.8);
        final mountain = p(2.8, 16.4)
          ..lineTo(7.4, 11.3)
          ..quadraticBezierTo(8.6, 10, 10, 11.5)
          ..lineTo(12.8, 14.3)
          ..lineTo(15, 12.1)
          ..quadraticBezierTo(16.3, 11, 17.5, 12.3)
          ..lineTo(21.3, 16);
        if (d == _Drawing.pictureAdd) {
          fill(frame);
          trace(
            p(10.5, 3.4)
              ..lineTo(6.4, 3.4)
              ..quadraticBezierTo(2.5, 3.4, 2.5, 7.3)
              ..lineTo(2.5, 16.8)
              ..quadraticBezierTo(2.5, 20.6, 6.5, 20.6)
              ..lineTo(17.5, 20.6)
              ..quadraticBezierTo(21.5, 20.6, 21.5, 16.7)
              ..lineTo(21.5, 11.3),
          );
          plus(18, 5.4, 3.4);
        } else {
          tile(frame);
          dot(15.2, 8, 1.9);
        }
        trace(mountain);
        c.save();
        c.clipPath(frame);
        fill(
          mountain
            ..lineTo(22, 22)
            ..lineTo(2, 22)
            ..close(),
          d == _Drawing.albumLit ? ink : wash,
        );
        c.restore();
        if (stack) c.restore();
      case _Drawing.camera:
      case _Drawing.selfie:
      case _Drawing.cameraAdd:
        tile(
          p(2.2, 9)
            ..quadraticBezierTo(2.2, 6, 5.6, 6)
            ..lineTo(7, 6)
            ..lineTo(8.6, 3.6)
            ..lineTo(15.4, 3.6)
            ..lineTo(17, 6)
            ..lineTo(18.4, 6)
            ..quadraticBezierTo(21.8, 6, 21.8, 9)
            ..lineTo(21.8, 17)
            ..quadraticBezierTo(21.8, 20.6, 18, 20.6)
            ..lineTo(6, 20.6)
            ..quadraticBezierTo(2.2, 20.6, 2.2, 17)
            ..close(),
        );
        dot(18.5, 9, 1);
        if (d == _Drawing.selfie) {
          trace(oval(12, 10.8, 2.3));
          trace(p(7.5, 17)..cubicTo(8.3, 13, 15.7, 13, 16.5, 17));
        } else if (d == _Drawing.cameraAdd) {
          plus(12, 12.6, 3.7);
        } else {
          trace(oval(12, 12.8, 4.2));
          glint(11, 11.8, 1.7);
        }
      case _Drawing.book:
        tile(
          p(2.3, 5.2)
            ..quadraticBezierTo(7, 2.8, 12, 6.2)
            ..quadraticBezierTo(17, 2.8, 21.7, 5.2)
            ..lineTo(21.7, 18.4)
            ..quadraticBezierTo(17, 16.7, 12, 20.1)
            ..quadraticBezierTo(7, 16.7, 2.3, 18.4)
            ..close(),
        );
        line(12, 6.2, 12, 20.1);
        glint(7.1, 10.3, 3.5);
        line(15, 10, 18.7, 9);
        line(15, 13.6, 18.7, 12.6);
      case _Drawing.note:
      case _Drawing.noteAdd:
      case _Drawing.noteEdit:
        tile(
          p(4, 6.6)
            ..quadraticBezierTo(4, 3, 7.6, 3)
            ..lineTo(16.4, 3)
            ..quadraticBezierTo(20, 3, 20, 6.6)
            ..lineTo(20, 15)
            ..lineTo(14, 21)
            ..lineTo(7.6, 21)
            ..quadraticBezierTo(4, 21, 4, 17.4)
            ..close(),
        );
        trace(
          p(14, 21)
            ..lineTo(14, 17)
            ..quadraticBezierTo(14, 15, 16, 15)
            ..lineTo(20, 15),
        );
        if (d == _Drawing.noteAdd) {
          plus(11.5, 9.7, 3.4);
        } else if (d == _Drawing.noteEdit) {
          trace(
            p(8, 15)
              ..lineTo(8.7, 12)
              ..lineTo(14, 6.8)
              ..lineTo(16, 8.8)
              ..lineTo(10.8, 14.2)
              ..close(),
          );
        } else {
          line(8, 8, 16, 8);
          line(8, 11.6, 13, 11.6);
        }
      case _Drawing.pen:
        tile(
          p(3, 20.9)
            ..lineTo(4.3, 15.7)
            ..lineTo(16.4, 3.6)
            ..cubicTo(19, 1, 23.1, 5.1, 20.4, 7.8)
            ..lineTo(8.3, 19.7)
            ..close(),
        );
        line(14.2, 5.9, 18.2, 10);
        line(4.8, 15.4, 8.6, 19.1);
        line(13.5, 20.7, 21, 20.7);
      case _Drawing.star:
      case _Drawing.starLit:
        final star = Path();
        for (var i = 0; i < 10; i++) {
          final r = i.isEven ? 10.4 : 5.6;
          final a = math.pi * i / 5;
          final x = 12 + r * math.sin(a), y = 12.3 - r * math.cos(a);
          if (i == 0) {
            star.moveTo(x, y);
          } else {
            star.lineTo(x, y);
          }
        }
        tile(star..close(), solid: d == _Drawing.starLit);
      case _Drawing.magic:
        tile(
          p(10, 3.5)
            ..quadraticBezierTo(11, 11, 18.5, 13)
            ..quadraticBezierTo(11, 14, 10, 22)
            ..quadraticBezierTo(9, 14, 1.8, 13)
            ..quadraticBezierTo(9, 11, 10, 3.5)
            ..close(),
        );
        glint(18.7, 5, 4);
        glint(18.7, 19.6, 2.4);
      case _Drawing.gift:
        tile(box(4, 11, 20, 21, 2.6));
        tile(box(2.3, 7.3, 21.7, 11.5, 1.6));
        trace(
          p(12, 7.3)
            ..cubicTo(6, 7.3, 4, 5, 6.5, 2.9)
            ..quadraticBezierTo(10, 1, 12, 7.3)
            ..quadraticBezierTo(14, 1, 17.5, 2.9)
            ..cubicTo(20, 5, 18, 7.3, 12, 7.3),
        );
        line(12, 7.5, 12, 21);
      case _Drawing.cake:
        tile(box(3.3, 10.3, 20.7, 20.5, 2.8));
        trace(
          p(3.6, 14.6)
            ..quadraticBezierTo(6, 18, 9.2, 14.7)
            ..quadraticBezierTo(12, 18, 14.8, 14.7)
            ..quadraticBezierTo(18, 18, 20.4, 14.6),
        );
        line(8, 7.7, 8, 10);
        line(16, 7.7, 16, 10);
        glint(8, 4.4, 2.8);
        glint(16, 4.4, 2.8);
      case _Drawing.party:
        tile(
          p(3, 21)
            ..lineTo(6.5, 8)
            ..lineTo(16, 17.5)
            ..close(),
        );
        line(5, 14, 10, 19);
        trace(p(12, 10)..quadraticBezierTo(16, 8, 15, 3));
        trace(p(15, 12)..quadraticBezierTo(18, 10, 21.4, 12.5));
        glint(8.5, 4.7, 2.8);
        glint(20, 5.4, 2.7);
        dot(20, 17);
      case _Drawing.flower:
        for (var i = 0; i < 5; i++) {
          rotate(
            math.pi * 2 * i / 5,
            () => tile(
              p(12, 10)
                ..cubicTo(2, 1, 22, 1, 12, 10)
                ..close(),
            ),
          );
        }
        dot(12, 12, 1.65);
      case _Drawing.leaf:
        tile(
          p(5, 18)
            ..cubicTo(-2, 5, 14, 6, 20, 2.7)
            ..cubicTo(23, 14, 17, 23, 5, 18)
            ..close(),
        );
        trace(p(3, 21)..quadraticBezierTo(7, 14, 15.7, 9.5));
        line(10.2, 13.1, 10.5, 10);
      case _Drawing.day:
        tile(oval(12, 12, 5.5));
        for (var i = 0; i < 8; i++) {
          rotate(i * math.pi / 4, () => line(12, 1.6, 12, 4));
        }
      case _Drawing.night:
        tile(
          p(12, 2.6)
            ..cubicTo(-1, 3.6, .4, 22.2, 13, 21.2)
            ..quadraticBezierTo(19.5, 20.6, 21.4, 14)
            ..cubicTo(13.7, 16.5, 8.1, 10, 12, 2.6)
            ..close(),
        );
        glint(17.8, 6.7, 3.8);
      case _Drawing.alarm:
      case _Drawing.alarmAdd:
      case _Drawing.clock:
      case _Drawing.history:
        final alarm = d == _Drawing.alarm || d == _Drawing.alarmAdd;
        if (alarm) {
          line(2.5, 5.6, 6, 2.6, 2.1);
          line(21.5, 5.6, 18, 2.6, 2.1);
          line(6, 19, 4, 21.4);
          line(18, 19, 20, 21.4);
          c.save();
          c.translate(1.6, 2.2);
          c.scale(.867);
        }
        if (d == _Drawing.history) {
          fill(oval(12, 12, 9));
          trace(
            p(3.4, 9)
              ..cubicTo(6, 1, 16, 1.3, 19.6, 7)
              ..cubicTo(26.6, 18.6, 9.7, 27.6, 3.8, 16),
          );
          trace(
            p(2.3, 4.3)
              ..lineTo(3.2, 9.3)
              ..lineTo(8, 8.5),
          );
        } else {
          tile(oval(12, 12, 9.4));
        }
        if (d == _Drawing.alarmAdd) {
          plus(12, 12, 4.1);
        } else {
          trace(
            p(12, 6.9)
              ..lineTo(12, 12)
              ..lineTo(15.4, 14.8),
          );
        }
        if (alarm) c.restore();
      case _Drawing.timer:
        line(5, 3, 19, 3);
        line(5, 21, 19, 21);
        tile(
          p(6.5, 3)
            ..cubicTo(6, 10, 11, 10, 11, 12)
            ..cubicTo(11, 14, 6, 14, 6.5, 21)
            ..lineTo(17.5, 21)
            ..cubicTo(18, 14, 13, 14, 13, 12)
            ..cubicTo(13, 10, 18, 10, 17.5, 3)
            ..close(),
        );
        fill(
          p(8, 20)
            ..quadraticBezierTo(12, 14, 16, 20)
            ..close(),
          ink,
        );
        line(9, 7, 15, 7);
      case _Drawing.bell:
      case _Drawing.ring:
        tile(
          p(4, 17.5)
            ..quadraticBezierTo(2.5, 17, 4, 15)
            ..quadraticBezierTo(5.5, 13.6, 5.5, 10)
            ..cubicTo(5.5, 1.8, 18.5, 1.8, 18.5, 10)
            ..quadraticBezierTo(18.5, 13.6, 20, 15)
            ..quadraticBezierTo(21.5, 17, 20, 17.5)
            ..close(),
        );
        line(12, 2, 12, 3.4);
        trace(p(9.5, 20)..quadraticBezierTo(12, 22.7, 14.5, 20));
        if (d == _Drawing.ring) {
          line(2, 6, 4, 3.2);
          line(22, 6, 20, 3.2);
        }
      case _Drawing.list:
        for (final y in const [5.5, 12.0, 18.5]) {
          fill(oval(5, y, 3));
          check(5.1, y, 2.4);
          line(11, y, y < 18 ? 21 : 17, y);
        }
      case _Drawing.task:
        fill(oval(11, 13, 8.5));
        trace(
          p(11, 4.5)
            ..cubicTo(0, 4.5, 0, 21, 11, 21)
            ..quadraticBezierTo(18.4, 21, 19.5, 13),
        );
        check(11, 12.6, 3.6);
        plus(18.6, 5.5, 3.2);
      case _Drawing.tick:
        trace(
          p(3.3, 12.4)
            ..lineTo(9.2, 18)
            ..quadraticBezierTo(14, 11.5, 20.8, 5.7),
          2.45,
        );
      case _Drawing.tickRing:
      case _Drawing.tickDone:
        if (d == _Drawing.tickRing) {
          tile(oval(12, 12, 9.4));
          check(12, 12, 4);
        } else {
          fill(
            oval(12, 12, 10)
              ..addPath(
                p(6.4, 12)
                  ..lineTo(8, 10.4)
                  ..lineTo(10.9, 13.5)
                  ..lineTo(16.4, 8)
                  ..lineTo(18, 9.6)
                  ..lineTo(10.9, 16.7)
                  ..close(),
                Offset.zero,
              )
              ..fillType = PathFillType.evenOdd,
            ink,
          );
        }
      case _Drawing.suitcase:
        trace(
          p(9, 6)
            ..lineTo(9, 2.5)
            ..lineTo(15, 2.5)
            ..lineTo(15, 6),
        );
        tile(box(4, 6, 20, 20.2, 3.5));
        line(8, 6, 8, 20.2);
        line(16, 6, 16, 20.2);
        dot(8, 21);
        dot(16, 21);
        line(11.5, 10, 13, 10);
      case _Drawing.flight:
        tile(
          p(10.5, 8)
            ..quadraticBezierTo(10.1, 2, 12, 2)
            ..quadraticBezierTo(13.9, 2, 13.5, 8)
            ..lineTo(21.3, 12.4)
            ..lineTo(21.3, 14.6)
            ..lineTo(13.5, 12.7)
            ..lineTo(13.3, 18)
            ..lineTo(16, 20)
            ..lineTo(16, 21.6)
            ..lineTo(12, 20.7)
            ..lineTo(8, 21.6)
            ..lineTo(8, 20)
            ..lineTo(10.7, 18)
            ..lineTo(10.5, 12.7)
            ..lineTo(2.7, 14.6)
            ..lineTo(2.7, 12.4)
            ..close(),
        );
      case _Drawing.takeoff:
      case _Drawing.landing:
        rotate(
          d == _Drawing.landing ? .31 : -.31,
          () => tile(
            p(2.5, 8.2)
              ..lineTo(5.1, 8.2)
              ..lineTo(7.3, 11)
              ..lineTo(11.2, 11)
              ..lineTo(8, 4.4)
              ..lineTo(10.7, 4.4)
              ..lineTo(16, 11)
              ..lineTo(19.5, 11)
              ..quadraticBezierTo(23, 11.4, 21.3, 14)
              ..lineTo(5, 14)
              ..close(),
          ),
        );
        line(3, 20, 21, 20);
      case _Drawing.ticket:
        rotate(-.2, () {
          tile(
            p(2.5, 5.5)
              ..lineTo(21.5, 5.5)
              ..lineTo(21.5, 9.2)
              ..cubicTo(17.8, 9.2, 17.8, 14.8, 21.5, 14.8)
              ..lineTo(21.5, 18.5)
              ..lineTo(2.5, 18.5)
              ..lineTo(2.5, 14.8)
              ..cubicTo(6.2, 14.8, 6.2, 9.2, 2.5, 9.2)
              ..close(),
          );
          glint(9.5, 12, 3.4);
          line(15, 6, 15, 8);
          line(15, 11, 15, 13);
          line(15, 16, 15, 18);
        });
      case _Drawing.map:
        tile(
          p(2.3, 5.6)
            ..lineTo(8.7, 3)
            ..lineTo(15.4, 5.6)
            ..lineTo(21.7, 3)
            ..lineTo(21.7, 18.4)
            ..lineTo(15.4, 21)
            ..lineTo(8.7, 18.4)
            ..lineTo(2.3, 21)
            ..close(),
        );
        line(8.7, 3, 8.7, 18.4);
        line(15.4, 5.6, 15.4, 21);
        trace(
          p(2.5, 13.7)
            ..lineTo(8.7, 10)
            ..lineTo(15.4, 14)
            ..lineTo(21.5, 10),
        );
      case _Drawing.compass:
        tile(oval(12, 12, 9.6));
        trace(
          p(7.2, 16.8)
            ..lineTo(10, 10)
            ..lineTo(16.8, 7.2)
            ..lineTo(14, 14)
            ..close(),
        );
        fill(
          p(10, 10)
            ..lineTo(16.8, 7.2)
            ..lineTo(14, 14)
            ..close(),
          ink,
        );
      case _Drawing.place:
        tile(
          p(12, 21.6)
            ..cubicTo(9, 19, 4.1, 14.6, 4.1, 10)
            ..cubicTo(4.1, 0, 19.9, 0, 19.9, 10)
            ..cubicTo(19.9, 14.6, 15, 19, 12, 21.6)
            ..close(),
        );
        trace(oval(12, 10, 3.1));
      case _Drawing.route:
        tile(oval(5, 18, 2.8));
        tile(oval(19, 6, 2.8));
        trace(
          p(8, 18)
            ..lineTo(16, 18)
            ..cubicTo(20, 18, 20, 12, 16, 12)
            ..lineTo(8, 12)
            ..cubicTo(4, 12, 4, 6, 8, 6)
            ..lineTo(16, 6),
        );
      case _Drawing.globe:
      case _Drawing.research:
        if (d == _Drawing.research) {
          c.save();
          c.translate(.4, .4);
          c.scale(.84);
        }
        tile(oval(12, 12, 9.5));
        trace(
          p(12, 2.5)
            ..cubicTo(6.5, 5.6, 6.5, 18.4, 12, 21.5)
            ..cubicTo(17.5, 18.4, 17.5, 5.6, 12, 2.5),
        );
        line(2.5, 12, 21.5, 12);
        if (d == _Drawing.research) {
          c.restore();
          line(16.4, 16.4, 21.2, 21.2, 2.4);
        }
      case _Drawing.coffee:
        tile(
          p(3, 8)
            ..lineTo(17.5, 8)
            ..lineTo(17, 13)
            ..cubicTo(16, 20, 4.4, 20, 3.5, 13)
            ..close(),
        );
        trace(p(18, 9)..cubicTo(23.5, 8, 23.4, 14.5, 17, 14));
        line(3, 21, 19, 21);
        trace(p(8, 5)..quadraticBezierTo(6.4, 3.8, 8, 2.4));
        trace(p(12.6, 5)..quadraticBezierTo(11, 3.8, 12.6, 2.4));
      case _Drawing.food:
        trace(
          p(3, 3)
            ..lineTo(3, 8)
            ..cubicTo(3, 13, 10, 13, 10, 8)
            ..lineTo(10, 3),
        );
        line(6.5, 3, 6.5, 8);
        line(6.5, 12, 6.5, 21);
        tile(
          p(19.5, 3)
            ..quadraticBezierTo(14, 5.5, 14.5, 14)
            ..lineTo(19.5, 14)
            ..close(),
        );
        line(19.5, 14, 19.5, 21);
      case _Drawing.card:
        tile(box(2.3, 4, 21.7, 20, 3.4));
        trace(oval(8.3, 10.3, 2.1));
        trace(p(5, 16)..cubicTo(5.4, 12.9, 11.2, 12.9, 11.6, 16));
        line(14.4, 10, 19, 10);
        line(14.4, 13.6, 17.5, 13.6);
      case _Drawing.person:
      case _Drawing.people:
      case _Drawing.personAdd:
      case _Drawing.personRemove:
        final x = d == _Drawing.person ? 12.0 : 8.5;
        tile(oval(x, 7.4, 4));
        tile(
          p(x - 6.7, 19)
            ..cubicTo(x - 6.4, 12.1, x + 6.4, 12.1, x + 6.7, 19)
            ..quadraticBezierTo(x + 7, 21, x + 4, 21)
            ..lineTo(x - 4, 21)
            ..quadraticBezierTo(x - 7, 21, x - 6.7, 19)
            ..close(),
        );
        if (d == _Drawing.people) {
          trace(p(15.3, 4.4)..cubicTo(20.8, 4.3, 20.8, 11.2, 15.3, 11.1));
          trace(
            p(16.8, 14.4)
              ..quadraticBezierTo(21.5, 14.6, 21.6, 19)
              ..lineTo(18.6, 19),
          );
        } else if (d == _Drawing.personAdd) {
          plus(18.8, 10.5, 3.1);
        } else if (d == _Drawing.personRemove) {
          line(15.7, 10.5, 21.9, 10.5);
        }
      case _Drawing.face:
        tile(oval(12, 12, 9.6));
        dot(8.3, 10);
        dot(15.7, 10);
        trace(p(7.8, 14.2)..quadraticBezierTo(12, 19.1, 16.2, 14.2));
      case _Drawing.mail:
      case _Drawing.mailRead:
      case _Drawing.mailNew:
        final frame = box(2.2, 4.9, 21.8, 19.1, 3.4);
        if (d == _Drawing.mailRead) {
          fill(frame);
          trace(
            p(11.5, 19.1)
              ..lineTo(6, 19.1)
              ..quadraticBezierTo(2.2, 19.1, 2.2, 15.6)
              ..lineTo(2.2, 8.5)
              ..quadraticBezierTo(2.2, 4.9, 6, 4.9)
              ..lineTo(18, 4.9)
              ..quadraticBezierTo(21.8, 4.9, 21.8, 8.5)
              ..lineTo(21.8, 11),
          );
          check(18, 17.8, 3.9);
        } else if (d == _Drawing.mailNew) {
          fill(frame);
          dot(19.8, 5, 2.8);
          trace(
            p(14, 4.9)
              ..lineTo(6, 4.9)
              ..quadraticBezierTo(2.2, 4.9, 2.2, 8.5)
              ..lineTo(2.2, 15.6)
              ..quadraticBezierTo(2.2, 19.1, 6, 19.1)
              ..lineTo(18, 19.1)
              ..quadraticBezierTo(21.8, 19.1, 21.8, 15.6)
              ..lineTo(21.8, 10.4),
          );
        } else {
          tile(frame);
        }
        trace(
          p(3, 6.8)
            ..lineTo(10.3, 12.2)
            ..quadraticBezierTo(12, 13.6, 13.7, 12.2)
            ..lineTo(
              d == _Drawing.mailNew ? 16.6 : 21,
              d == _Drawing.mailNew ? 10 : 6.8,
            ),
        );
        if (d == _Drawing.mail) dot(12, 13.1, 1.75);
      case _Drawing.chat:
      case _Drawing.forum:
        if (d == _Drawing.forum) {
          trace(
            p(11.4, 18.7)
              ..lineTo(16.3, 18.7)
              ..lineTo(21, 21.2)
              ..lineTo(21, 11.6)
              ..quadraticBezierTo(21, 8.6, 18.8, 8.4),
          );
          c.save();
          c.translate(.7, .5);
          c.scale(.81);
        }
        tile(
          p(3.4, 20.8)
            ..lineTo(4.3, 15.9)
            ..quadraticBezierTo(2.3, 14.1, 2.3, 11)
            ..cubicTo(2.3, .5, 21.7, .5, 21.7, 11)
            ..quadraticBezierTo(21.7, 20.1, 8.3, 18.4)
            ..close(),
        );
        dot(8, 11);
        dot(12, 11);
        dot(16, 11);
        if (d == _Drawing.forum) c.restore();
      case _Drawing.send:
        tile(
          p(2, 10)
            ..lineTo(21.6, 2.5)
            ..lineTo(14.5, 21.8)
            ..lineTo(10.7, 13.5)
            ..close(),
        );
        line(10.7, 13.5, 21, 3);
      case _Drawing.movie:
        tile(box(2.4, 4.3, 21.6, 19.7, 3.3));
        for (final x in const [5.5, 18.5]) {
          dot(x, 8, 1);
          dot(x, 12, 1);
          dot(x, 16, 1);
        }
        fill(
          p(10, 8.2)
            ..lineTo(15.9, 12)
            ..lineTo(10, 15.8)
            ..close(),
          ink,
        );
      case _Drawing.phone:
        tile(
          p(5.2, 2.8)
            ..lineTo(8.7, 2.8)
            ..lineTo(10.3, 8.5)
            ..lineTo(7.9, 10.8)
            ..quadraticBezierTo(9.8, 14.4, 13.7, 16.2)
            ..lineTo(16, 13.8)
            ..lineTo(21.3, 15.6)
            ..lineTo(21.3, 19.3)
            ..quadraticBezierTo(20.6, 22.2, 16.6, 21.2)
            ..cubicTo(7.5, 19, 2.1, 10, 2.8, 5.2)
            ..quadraticBezierTo(3.1, 3.1, 5.2, 2.8)
            ..close(),
        );
        trace(p(15, 3)..quadraticBezierTo(20.5, 3.7, 21, 9));
      case _Drawing.mic:
        tile(box(8.4, 2.3, 15.6, 14.1, 3.6));
        trace(p(4.8, 10.4)..cubicTo(4.8, 20.1, 19.2, 20.1, 19.2, 10.4));
        line(12, 18, 12, 21);
        line(8.8, 21, 15.2, 21);
      case _Drawing.lock:
      case _Drawing.lockClosed:
        trace(
          p(7, 9)
            ..lineTo(7, 7.3)
            ..cubicTo(7, .6, 17, .6, 17, 7.3)
            ..lineTo(17, 9),
        );
        final body = box(4.2, 9, 19.8, 21.2, 3.4);
        if (d == _Drawing.lock) {
          tile(body);
          dot(12, 14.3, 1.5);
          line(12, 14.8, 12, 17.2);
        } else {
          fill(
            body
              ..addPath(box(10.7, 12.7, 13.3, 17.8, 1.3), Offset.zero)
              ..fillType = PathFillType.evenOdd,
            ink,
          );
        }
      case _Drawing.shield:
        tile(
          p(12, 2.2)
            ..lineTo(20.4, 5.6)
            ..lineTo(20.4, 10)
            ..quadraticBezierTo(20, 17.5, 12, 21.8)
            ..quadraticBezierTo(4, 17.5, 3.6, 10)
            ..lineTo(3.6, 5.6)
            ..close(),
        );
        check(12, 11.9, 3.4);
      case _Drawing.eye:
      case _Drawing.hidden:
        tile(
          p(1.7, 12)
            ..cubicTo(6, 2.4, 18, 2.4, 22.3, 12)
            ..cubicTo(18, 21.6, 6, 21.6, 1.7, 12)
            ..close(),
        );
        if (d == _Drawing.hidden) {
          line(3.2, 3.3, 20.8, 20.7, 2.3);
        } else {
          trace(oval(12, 12, 3.1));
        }
      case _Drawing.pin:
        rotate(.55, () {
          tile(
            p(7, 3)
              ..lineTo(17, 3)
              ..lineTo(16, 10)
              ..quadraticBezierTo(19, 11.5, 19.2, 14)
              ..lineTo(4.8, 14)
              ..quadraticBezierTo(5, 11.5, 8, 10)
              ..close(),
          );
          line(12, 14, 12, 22);
        });
      case _Drawing.flag:
        line(4, 3, 4, 21.5);
        tile(
          p(4, 4.4)
            ..cubicTo(11, .5, 15, 8.1, 20.6, 3.7)
            ..lineTo(20.6, 14.3)
            ..cubicTo(15, 18.5, 11, 10.9, 4, 14.8)
            ..close(),
        );
      case _Drawing.tag:
        tile(
          p(3, 4.5)
            ..quadraticBezierTo(3, 3, 4.5, 3)
            ..lineTo(11.8, 3)
            ..lineTo(21, 12.2)
            ..quadraticBezierTo(22.2, 13.4, 20.8, 15)
            ..lineTo(15, 20.8)
            ..quadraticBezierTo(13.4, 22.2, 12.2, 21)
            ..lineTo(3, 11.8)
            ..close(),
        );
        trace(oval(8.2, 8.2, 1.55));
      case _Drawing.bookmark:
      case _Drawing.bookmarkLit:
      case _Drawing.bookmarkAdd:
        tile(
          p(5.1, 21)
            ..lineTo(5.1, 6)
            ..quadraticBezierTo(5.1, 3, 8.1, 3)
            ..lineTo(15.9, 3)
            ..quadraticBezierTo(18.9, 3, 18.9, 6)
            ..lineTo(18.9, 21)
            ..lineTo(12, 16.4)
            ..close(),
          solid: d == _Drawing.bookmarkLit,
        );
        if (d == _Drawing.bookmarkAdd) plus(12, 9.8, 3);
      case _Drawing.inbox:
        tile(
          p(2.4, 13)
            ..lineTo(5.4, 4.4)
            ..lineTo(18.6, 4.4)
            ..lineTo(21.6, 13)
            ..lineTo(21.6, 18)
            ..quadraticBezierTo(21.6, 20, 19.6, 20)
            ..lineTo(4.4, 20)
            ..quadraticBezierTo(2.4, 20, 2.4, 18)
            ..close(),
        );
        trace(
          p(2.4, 13)
            ..lineTo(8.5, 13)
            ..quadraticBezierTo(12, 19, 15.5, 13)
            ..lineTo(21.6, 13),
        );
      case _Drawing.archive:
        tile(box(2.6, 3, 21.4, 8, 1.6));
        tile(box(4.1, 8, 19.9, 21, 2.5));
        line(9.4, 12.5, 14.6, 12.5, 2.4);
      case _Drawing.bag:
        tile(
          p(5, 7)
            ..lineTo(19, 7)
            ..lineTo(20.5, 18)
            ..quadraticBezierTo(20.6, 21, 17.6, 21)
            ..lineTo(6.4, 21)
            ..quadraticBezierTo(3.4, 21, 3.5, 18)
            ..close(),
        );
        trace(
          p(8, 10.1)
            ..lineTo(8, 6.4)
            ..cubicTo(8, 1.3, 16, 1.3, 16, 6.4)
            ..lineTo(16, 10.1),
        );
      case _Drawing.cash:
        tile(box(2.4, 4.4, 21.6, 17.1, 2.8));
        trace(oval(12, 10.7, 3.3));
        dot(5.8, 10.7, 1);
        dot(18.2, 10.7, 1);
        line(5, 20.3, 19, 20.3);
      case _Drawing.job:
        trace(
          p(8.7, 6.5)
            ..lineTo(8.7, 3.3)
            ..lineTo(15.3, 3.3)
            ..lineTo(15.3, 6.5),
        );
        tile(box(2.6, 6.5, 21.4, 20.5, 3.1));
        trace(p(2.6, 11)..quadraticBezierTo(12, 16, 21.4, 11));
        line(12, 12, 12, 15.5, 2.2);
      case _Drawing.idea:
        tile(
          p(9, 17.5)
            ..cubicTo(9, 14, 5.2, 14, 5.2, 9.2)
            ..cubicTo(5.2, .4, 18.8, .4, 18.8, 9.2)
            ..cubicTo(18.8, 14, 15, 14, 15, 17.5)
            ..close(),
        );
        line(9.7, 21, 14.3, 21);
        glint(12, 9.3, 3.8);
      case _Drawing.color:
        tile(
          p(12, 2.7)
            ..cubicTo(-1, 2.7, -.6, 21.4, 12.2, 21.4)
            ..cubicTo(17.6, 21.4, 10.4, 14.6, 17.2, 14.6)
            ..cubicTo(24.4, 14.6, 22.8, 2.7, 12, 2.7)
            ..close(),
        );
        dot(6.9, 13.4, 1.55);
        dot(8.2, 8.3, 1.55);
        dot(13, 6.8, 1.55);
        dot(17.4, 9.4, 1.55);
      case _Drawing.settings:
        for (var i = 0; i < 3; i++) {
          final x = i == 1 ? 8.3 : 15.7, y = 5.3 + i * 6.7;
          line(3, y, x - 2.55, y);
          line(x + 2.55, y, 21, y);
          tile(oval(x, y, 2.55));
        }
      case _Drawing.delete:
        tile(
          p(5.2, 6)
            ..lineTo(18.8, 6)
            ..lineTo(17.9, 18.6)
            ..quadraticBezierTo(17.7, 21.4, 15, 21.4)
            ..lineTo(9, 21.4)
            ..quadraticBezierTo(6.3, 21.4, 6.1, 18.6)
            ..close(),
        );
        line(3.2, 6, 20.8, 6);
        line(9, 2.9, 15, 2.9);
        line(10, 10, 10, 17);
        line(14, 10, 14, 17);
      case _Drawing.search:
        tile(oval(10.3, 10.3, 7.5));
        line(16, 16, 21.3, 21.3, 2.5);
        trace(p(6.4, 10.4)..quadraticBezierTo(6.6, 7, 10, 6.5), 1.4);
      case _Drawing.open:
        fill(box(3, 4, 20, 21, 3));
        trace(
          p(10, 4)
            ..lineTo(6, 4)
            ..quadraticBezierTo(3, 4, 3, 7)
            ..lineTo(3, 18)
            ..quadraticBezierTo(3, 21, 6, 21)
            ..lineTo(17, 21)
            ..quadraticBezierTo(20, 21, 20, 18)
            ..lineTo(20, 14),
        );
        trace(
          p(14, 3)
            ..lineTo(21, 3)
            ..lineTo(21, 10),
        );
        line(21, 3, 10, 14);
      case _Drawing.link:
      case _Drawing.linkAdd:
      case _Drawing.linkOff:
        rotate(-.65, () {
          tile(
            p(10, 16.3)
              ..lineTo(6.7, 16.3)
              ..cubicTo(1, 16.3, 1, 7.7, 6.7, 7.7)
              ..lineTo(10, 7.7),
          );
          tile(
            p(14, 16.3)
              ..lineTo(17.3, 16.3)
              ..cubicTo(23, 16.3, 23, 7.7, 17.3, 7.7)
              ..lineTo(14, 7.7),
          );
          if (d != _Drawing.linkOff) line(7.8, 12, 16.2, 12);
        });
        if (d == _Drawing.linkOff) line(3, 3, 21, 21, 2);
        if (d == _Drawing.linkAdd) plus(18.5, 18.5, 3.1);
      case _Drawing.share:
        tile(oval(5.4, 12, 3));
        tile(oval(18.2, 5.4, 3));
        tile(oval(18.2, 18.6, 3));
        line(8.3, 10.6, 15.5, 6.9);
        line(8.3, 13.4, 15.5, 17.1);
      case _Drawing.copy:
        trace(
          p(4.1, 16)
            ..quadraticBezierTo(2.6, 15.3, 2.6, 13)
            ..lineTo(2.6, 5.3)
            ..quadraticBezierTo(2.6, 2.6, 5.3, 2.6)
            ..lineTo(13, 2.6)
            ..quadraticBezierTo(15.3, 2.6, 16, 4.1),
        );
        tile(box(7.4, 7.4, 21.4, 21.4, 3.3));
        line(11.3, 12.7, 17.6, 12.7);
        line(11.3, 16.4, 15, 16.4);
      case _Drawing.reload:
        fill(oval(12, 12, 8.8));
        trace(
          p(20.7, 13.8)
            ..cubicTo(17.7, 25.6, 1.2, 21.6, 3.4, 10.7)
            ..cubicTo(5.1, 2.1, 15, 1, 19.8, 7.9),
        );
        trace(
          p(20, 3)
            ..lineTo(20, 8.4)
            ..lineTo(14.6, 8.4),
        );
      case _Drawing.add:
        line(12, 3.8, 12, 20.2, 2.35);
        line(3.8, 12, 20.2, 12, 2.35);
      case _Drawing.subtract:
        line(4, 12, 20, 12, 2.35);
      case _Drawing.addRing:
      case _Drawing.minusRing:
        tile(oval(12, 12, 9.4));
        line(8, 12, 16, 12);
        if (d == _Drawing.addRing) line(12, 8, 12, 16);
      case _Drawing.close:
        line(5.5, 5.5, 18.5, 18.5, 2.2);
        line(18.5, 5.5, 5.5, 18.5, 2.2);
      case _Drawing.next:
      case _Drawing.previous:
      case _Drawing.down:
      case _Drawing.up:
        final angle = switch (d) {
          _Drawing.previous => math.pi,
          _Drawing.down => math.pi / 2,
          _Drawing.up => -math.pi / 2,
          _ => 0.0,
        };
        rotate(
          angle,
          () => trace(
            p(9.1, 5.4)
              ..lineTo(15.2, 11.1)
              ..quadraticBezierTo(16.1, 12, 15.2, 12.9)
              ..lineTo(9.1, 18.6),
            2.1,
          ),
        );
      case _Drawing.forward:
      case _Drawing.back:
        rotate(d == _Drawing.forward ? 0 : math.pi, () {
          line(3.3, 12, 20, 12, 2);
          trace(
            p(13.4, 5.4)
              ..lineTo(20.5, 12)
              ..lineTo(13.4, 18.6),
            2,
          );
        });
      case _Drawing.info:
      case _Drawing.help:
      case _Drawing.warning:
        tile(oval(12, 12, 9.5));
        if (d == _Drawing.info) {
          dot(12, 7.8);
          line(12, 11.3, 12, 16.5, 2.1);
        } else if (d == _Drawing.warning) {
          dot(12, 16.5);
          line(12, 7.3, 12, 12.8, 2.1);
        } else {
          trace(
            p(9.1, 9)
              ..cubicTo(9.4, 5.4, 15, 5.6, 15, 9.2)
              ..cubicTo(15, 11.7, 12, 11, 12, 13.4),
          );
          dot(12, 16.9);
        }
      case _Drawing.more:
      case _Drawing.moreVertical:
        rotate(d == _Drawing.more ? 0 : math.pi / 2, () {
          dot(5.1, 12, 1.75);
          dot(12, 12, 1.75);
          dot(18.9, 12, 1.75);
        });
    }
  }
}
