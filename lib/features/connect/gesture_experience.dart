import 'package:onespace/theme/space_design.dart';

import 'connect_surfaces.dart';
import 'gesture_illustrations.dart';

import 'paper_sky.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';

import 'package:onespace/l10n/phrases.dart';

/// Asset fallbacks. Hand-drawn gestures use [GestureIllustration] first.
String gestureArtwork(String? kind) => switch (kind) {
  'hug' => 'hug',
  'kiss' => 'kiss',
  'morning' => 'morning',
  'goodnight' => 'night',
  'proud' => 'medal',
  'get_well' => 'flower',
  'call_me' => 'call',
  'safe_travels' => 'plane',
  'miss_you' => 'apart',
  _ => 'heart',
};

class GestureKindSymbol extends StatelessWidget {
  const GestureKindSymbol({
    super.key,
    required this.kind,
    this.color,
    this.size = 24,
  });
  final String? kind;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final art = GestureIllustration.forKind(kind);
    if (art == null) return SpaceArt(gestureArtwork(kind), width: size);
    return CustomPaint(size: Size(size, size * 104 / 128), painter: art);
  }
}

class GestureNotificationIcon extends StatefulWidget {
  const GestureNotificationIcon({super.key, required this.gestureId});
  final String gestureId;
  @override
  State<GestureNotificationIcon> createState() =>
      _GestureNotificationIconState();
}

class _GestureNotificationIconState extends State<GestureNotificationIcon> {
  static final cache = <String, String>{};
  String? kind;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(GestureNotificationIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gestureId != oldWidget.gestureId) _load();
  }

  Future<void> _load() async {
    final id = widget.gestureId;
    kind = cache[id];
    if (kind != null) return;
    try {
      final row = await Supabase.instance.client
          .from('partner_gestures')
          .select('kind')
          .eq('id', id)
          .single();
      final result = row['kind']?.toString() ?? '';
      cache[id] = result;
      if (mounted && id == widget.gestureId) setState(() => kind = result);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = GestureTheme.forKind(kind);
    return CircleAvatar(
      backgroundColor: theme.color.withValues(alpha: .16),
      child: GestureKindSymbol(kind: kind, color: theme.color),
    );
  }
}

class GestureTheme {
  const GestureTheme(this.icon, this.color, this.title);
  final IconData icon;
  final Color color;
  final String title;
  static GestureTheme forKind(String? kind) {
    switch (kind) {
      case 'hug':
        return const GestureTheme(
          Icons.volunteer_activism_outlined,
          Color(0xFFE77992),
          'A warm hug',
        );
      case 'thinking':
        return const GestureTheme(
          Icons.favorite_border,
          Color(0xFF9977D7),
          'On my mind',
        );
      case 'smile':
        return const GestureTheme(
          Icons.sentiment_satisfied_alt,
          Color(0xFFE5A440),
          'A smile for you',
        );
      case 'morning':
        return const GestureTheme(
          Icons.wb_sunny_outlined,
          Color(0xFFD99242),
          'Good morning',
        );
      case 'goodnight':
        return const GestureTheme(
          Icons.nightlight_round,
          Color(0xFF7382C7),
          'Sweet dreams',
        );
      case 'proud':
        return const GestureTheme(
          Icons.auto_awesome_outlined,
          Color(0xFF409F8B),
          'Proud of you',
        );
      case 'thanks':
        return const GestureTheme(
          Icons.handshake_outlined,
          Color(0xFF218E80),
          'Thank you',
        );
      case 'lucky':
        return const GestureTheme(
          Icons.stars_outlined,
          Color(0xFF9977D7),
          'Lucky to have you',
        );
      case 'miss_you':
        return const GestureTheme(
          Icons.heart_broken_outlined,
          Color(0xFFE56D8A),
          'I miss you',
        );
      case 'support':
        return const GestureTheme(
          Icons.fitness_center_outlined,
          Color(0xFF409F8B),
          'You have got this',
        );
      case 'miss_together':
        return const GestureTheme(
          Icons.people_alt_outlined,
          Color(0xFFDC658A),
          'Missing our togetherness',
        );
      case 'miss_home':
        return const GestureTheme(
          Icons.home_outlined,
          Color(0xFFDC9960),
          'Missing our home',
        );
      case 'miss_kids':
        return const GestureTheme(
          Icons.child_care_outlined,
          Color(0xFF729CC8),
          'Missing our kids',
        );
      case 'miss_pets':
        return const GestureTheme(
          Icons.pets_outlined,
          Color(0xFFBC804D),
          'Missing our furry ones',
        );
      case 'love_you':
        return const GestureTheme(
          Icons.favorite,
          Color(0xFFE0566F),
          'I love you',
        );
      case 'kiss':
        return const GestureTheme(
          Icons.emoji_emotions_outlined,
          Color(0xFFE86FA0),
          'A kiss for you',
        );
      case 'sorry':
        return const GestureTheme(
          Icons.healing_outlined,
          Color(0xFF8E8FB8),
          'An apology',
        );
      case 'celebrate':
        return const GestureTheme(
          Icons.celebration_outlined,
          Color(0xFFE0A33A),
          'Celebrating you',
        );
      case 'get_well':
        return const GestureTheme(
          Icons.local_florist_outlined,
          Color(0xFF5FA88A),
          'Get well soon',
        );
      case 'safe_travels':
        return const GestureTheme(
          Icons.flight_takeoff,
          Color(0xFF4F8FC0),
          'Safe travels',
        );
      case 'call_me':
        return const GestureTheme(
          Icons.call_outlined,
          Color(0xFF3C9C9A),
          'Let us talk',
        );
      case 'date_night':
        return const GestureTheme(
          Icons.wine_bar_outlined,
          Color(0xFFB0577A),
          'Date night',
        );
      default:
        return const GestureTheme(
          Icons.favorite_outline,
          Color(0xFF518FB7),
          'Here for you',
        );
    }
  }
}

class GestureHistoryScreen extends StatefulWidget {
  const GestureHistoryScreen({super.key});
  @override
  State<GestureHistoryScreen> createState() => _GestureHistoryScreenState();
}

class _GestureHistoryScreenState extends State<GestureHistoryScreen> {
  String tab = 'received';
  String? space;
  @override
  void initState() {
    super.initState();
    CurrentSpaceCache.instance.get().then((id) {
      if (mounted) setState(() => space = id);
    });
  }

  String _sentAt(BuildContext context, Object? raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (date == null) return 'Time unavailable';
    final locale = MaterialLocalizations.of(context);
    final time = locale.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${locale.formatMediumDate(date)} · $time';
  }

  @override
  Widget build(BuildContext context) {
    final me = Supabase.instance.client.auth.currentUser?.id;
    return SpacePaper(
      'connect',
      child: Scaffold(
        appBar: connectBar(context, tt('Our gestures'), 'love'),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 14),
              child: ConnectTabs(
                options: {'received': tt('Received'), 'sent': tt('Sent')},
                value: tab,
                onChange: (v) => setState(() => tab = v),
              ),
            ),
            Expanded(
              child: space == null || me == null
                  ? const Center(child: CircularProgressIndicator())
                  : StreamBuilder<List<Map<String, dynamic>>>(
                      stream: Supabase.instance.client
                          .from('partner_gestures')
                          .stream(primaryKey: ['id'])
                          .eq('space_id', space!)
                          .order('created_at', ascending: false)
                          .limit(100),
                      builder: (ctx, s) {
                        if (s.hasError) {
                          return Center(
                            child: Text(tt('Unable to load gesture history')),
                          );
                        }
                        if (!s.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final items = s.data!
                            .where(
                              (item) => tab == 'sent'
                                  ? item['sender_id'] == me
                                  : item['recipient_id'] == me,
                            )
                            .toList();
                        if (items.isEmpty) {
                          return Center(
                            child: Text(
                              tab == 'sent'
                                  ? connectText(
                                      'No sent gestures yet.',
                                      'لا توجد لفتات مرسلة بعد.',
                                    )
                                  : connectText(
                                      'No received gestures yet.',
                                      'لا توجد لفتات مستلمة بعد.',
                                    ),
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (ctx, i) {
                            final item = items[i];
                            final style = GestureTheme.forKind(
                              item['kind']?.toString(),
                            );
                            final d = SpaceDesign.of(ctx);
                            final kind = item['kind']?.toString();
                            // The sender already chose these exact words. Only
                            // localize the surrounding interface.
                            final content = item['message']?.toString() ?? '';
                            final when = _sentAt(ctx, item['created_at']);
                            final origin = tt(
                              item['automated'] == true
                                  ? 'Scheduled automatically'
                                  : 'Sent personally',
                            );
                            return Card(
                              color: d.tint(tab == 'sent' ? 'blue' : 'rose'),
                              elevation: 0,
                              margin: const EdgeInsetsDirectional.fromSTEB(
                                18,
                                0,
                                18,
                                14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                leading: GestureKindSymbol(
                                  kind: kind,
                                  size: 52,
                                ),
                                onTap: () => Navigator.push(
                                  ctx,
                                  MaterialPageRoute<void>(
                                    builder: (context) => SpacePaper(
                                      'connect',
                                      child: Scaffold(
                                        appBar: AppBar(
                                          title: Text(tt('Our gestures')),
                                        ),
                                        body: ListView(
                                          padding: const EdgeInsets.all(18),
                                          children: [
                                            Material(
                                              borderRadius:
                                                  BorderRadius.circular(22),
                                              color: d.soft,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 22,
                                                      vertical: 30,
                                                    ),
                                                child: Column(
                                                  children: [
                                                    GestureKindSymbol(
                                                      kind: kind,
                                                      size: 109,
                                                    ),
                                                    const SizedBox(height: 16),
                                                    Text(
                                                      tt(style.title),
                                                      style: d.title(24),
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                    const SizedBox(height: 10),
                                                    Text(
                                                      when,
                                                      style: TextStyle(
                                                        color: d.sub,
                                                        fontSize: 13,
                                                      ),
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                    const SizedBox(height: 16),
                                                    SelectableText(
                                                      content,
                                                      style: TextStyle(
                                                        color: d.ink,
                                                        fontFamily:
                                                            OneSpacePhrases
                                                                .arabic
                                                            ? null
                                                            : 'Script',
                                                        fontSize:
                                                            OneSpacePhrases
                                                                .arabic
                                                            ? 19
                                                            : 25,
                                                        height: 1.28,
                                                      ),
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                title: Text(
                                  content,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: d.ink,
                                    height: 1.4,
                                  ),
                                ),
                                subtitle: Text('$when\n$origin'),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Theming and message are loaded by ID under the signed-in recipient's RLS.
class GestureNotificationDialog {
  const GestureNotificationDialog._();
  static Future<void> show(BuildContext context, String gestureId) async {
    try {
      final row = await Supabase.instance.client
          .from('partner_gestures')
          .select('kind,message,automated')
          .eq('id', gestureId)
          .single();
      if (!context.mounted) return;
      final theme = GestureTheme.forKind(row['kind']?.toString());
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          icon: CircleAvatar(
            radius: 34,
            backgroundColor: theme.color.withValues(alpha: .16),
            child: GestureKindSymbol(
              kind: row['kind']?.toString(),
              size: 36,
              color: theme.color,
            ),
          ),
          title: Text(tt(theme.title), textAlign: TextAlign.center),
          content: WritingSheet(
            tint: theme.color,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    row['message']?.toString() ?? '',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tt(
                      row['automated'] == true
                          ? 'A scheduled gesture from your love'
                          : 'A personal gesture from your love',
                    ),
                    style: Theme.of(ctx).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tt('Close')),
            ),
          ],
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('This gesture is no longer available.'))),
        );
      }
    }
  }
}
