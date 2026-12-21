import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import 'paper_sky.dart';

import 'package:onespace/features/connect/connect_surfaces.dart';

import '../../core/form_kit.dart';
import '../../core/editor_scaffold.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/current_space_cache.dart';
import '../../core/app_env.dart';
import 'gesture_experience.dart';
import 'gesture_pool_rules.dart';
import 'love_prompt_rules.dart';

import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/core/space_members_cache.dart';

/// Intentionally sent gestures. Messages are explicitly identified as presets;
/// there is no automated impersonation or push-notification claim here.
class PartnerGesturesScreen extends StatefulWidget {
  const PartnerGesturesScreen({super.key, this.manageOnly = false, this.type});
  final String? type;
  final bool manageOnly;
  @override
  State<PartnerGesturesScreen> createState() => _PartnerGesturesScreenState();
}

class _GestureOption {
  const _GestureOption(this.id, this.title, this.icon, this.messages);
  final String id, title;
  final IconData icon;
  final List<String> messages;
}

const _options = [
  // R75: in a logical order — everyday love, the day's rhythm, care and support,
  // plans and moments, then missing each other (only when you live apart).
  _GestureOption('love_you', 'I love you', Icons.favorite, [
    "I love you. Simply, completely, always.",
    "Just a reminder: I love you more today than yesterday.",
    "I love you — in every language and every time zone.",
    "You are my favorite person. I love you.",
  ]),
  _GestureOption('hug', 'Send a hug', Icons.volunteer_activism_outlined, [
    'Sending you a big, warm hug.',
    'A hug is on its way to you, my love.',
    'Wrapping you in a little extra love today.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Here is a hug that lasts all day.",
    "Hold on — a long, tight hug is coming your way.",
  ]),
  _GestureOption('kiss', 'Send a kiss', Icons.emoji_emotions_outlined, [
    "Sending you a kiss.",
    "A little kiss, delivered right to your heart.",
    "Close your eyes — that was a kiss from me.",
    "Kisses across the miles, just for you.",
  ]),
  _GestureOption('thinking', 'Thinking of you', Icons.favorite_outline, [
    'Just wanted you to know I am thinking about you.',
    'You crossed my mind, and I smiled.',
    'No matter the distance, you are in my thoughts.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "You are on my mind, as always.",
    "A quiet moment, and of course I thought of you.",
  ]),
  _GestureOption(
    'smile',
    'You made me smile',
    Icons.sentiment_satisfied_alt_outlined,
    [
      'Thinking about you just made me smile.',
      'You are the brightest part of my day.',
      'A little smile, just because of you.',
      // R64: more messages (appended, so edited/hidden ones keep their place).
      "Remembering your laugh made my whole day.",
      "You have a way of making everything lighter.",
    ],
  ),
  _GestureOption('lucky', 'Lucky to have you', Icons.stars_outlined, [
    'I feel so lucky to have you in my life.',
    'Of all the people in the world, I get to love you.',
    'Being yours is one of my favorite things.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Out of everyone, I got you. Lucky me.",
    "Loving you is the best thing that ever happened to me.",
  ]),
  // The day's rhythm.
  _GestureOption('morning', 'Good morning', Icons.wb_sunny_outlined, [
    'Good morning, my love. I hope your day is kind to you.',
    'Wishing you a gentle and beautiful morning.',
    'A morning kiss and a whole lot of love for you.',
    // The ten original automatic-ritual messages, editable in this pool.
    "Good morning, my love. Wishing you a gentle day.",
    "A warm morning thought for someone very special.",
    "May today bring you a hundred little smiles.",
    "Good morning! Love is cheering you on from afar.",
    "I hope your morning starts with something beautiful.",
    "The day begins with you in my heart.",
    "Sending you sunshine and a little extra courage.",
    "Morning hugs, delivered across the distance.",
    "I hope today brings you peace and happy surprises.",
    "Another day, another reminder that you are loved.",
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Good morning! Do not forget your breakfast.",
    "Rise and shine, my love. Today is yours.",
  ]),
  _GestureOption('goodnight', 'Sweet dreams', Icons.nightlight_round, [
    'Sweet dreams. I am holding you in my heart.',
    'Goodnight, my love. Rest well.',
    'The day is ending, but my love for you never does.',
    // The ten original automatic-ritual messages, editable in this pool.
    "Sweet dreams. You are loved more than words.",
    "Before sleep, a little reminder you are in my heart.",
    "May tonight bring you rest and beautiful dreams.",
    "Goodnight, my love. Rest your busy mind.",
    "Sending peaceful thoughts as bedtime approaches.",
    "A goodnight hug from miles away.",
    "I hope you fall asleep with a smile.",
    "Rest easy. Tomorrow holds another little beginning.",
    "Wishing you a calm and comforting night.",
    "Goodnight. Thinking of you with so much affection.",
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Goodnight. I will meet you in our dreams.",
    "Sleep well. I am right here in your heart.",
  ]),
  // Care and support.
  _GestureOption('thanks', 'Thank you', Icons.handshake_outlined, [
    'Thank you for being there for me.',
    'I notice all the little things you do. Thank you, love.',
    'Thank you for making my life warmer.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Thank you for loving me the way you do.",
    "Thank you for every little thing, every day.",
  ]),
  _GestureOption('proud', 'Proud of you', Icons.auto_awesome_outlined, [
    'I am so proud of you.',
    'I see everything you do, and I appreciate you.',
    'You are amazing. I hope you know that.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Look how far you have come. I am proud of you.",
    "You inspire me every single day.",
  ]),
  _GestureOption(
    'support',
    'You have got this',
    Icons.fitness_center_outlined,
    [
      'I am here for you, even from far away.',
      'You do not have to carry today alone.',
      'You have got this. I believe in you.',
      // The ten original automatic-ritual messages, editable in this pool.
      "Work is behind you. Sending a well-earned hug.",
      "I hope you can enjoy some rest now.",
      "You did enough today. Be gentle with yourself.",
      "I hope the rest of your evening feels peaceful.",
      "Your effort never goes unnoticed. Proud of you.",
      "May your evening be softer than your workday.",
      "Take a moment for yourself. You deserve it.",
      "Thinking of you as your workday winds down.",
      "Here is a little encouragement for the evening.",
      "Sending care and comfort after a busy day.",
      // R64: more messages (appended, so edited/hidden ones keep their place).
      "Whatever today brings, we face it together.",
      "Breathe. You are stronger than you think.",
    ],
  ),
  _GestureOption('get_well', 'Feel better soon', Icons.local_florist_outlined, [
    "Feel better soon. Rest, drink water, and let me spoil you.",
    "Sending healing hugs and a warm blanket of love.",
    "I wish I could take care of you right now. Get well soon.",
    "Take it easy today. Your only job is to rest.",
  ]),
  _GestureOption('sorry', 'I am sorry', Icons.healing_outlined, [
    "I am sorry. You matter more to me than being right.",
    "I did not handle that well. I am sorry, my love.",
    "Can we start again? I am sorry.",
    "I hear you, and I am sorry I hurt you.",
  ]),
  // Plans and moments.
  _GestureOption('celebrate', 'Congratulations!', Icons.celebration_outlined, [
    "Congratulations! I knew you could do it.",
    "So proud of this moment — let us celebrate!",
    "You did it! Cheering for you so loudly.",
    "Today is your day. Congratulations, my love.",
  ]),
  _GestureOption(
    'date_night',
    'Cannot wait for our date',
    Icons.wine_bar_outlined,
    [
      "I cannot wait for our date.",
      "Counting the hours until our date night.",
      "Save your best smile for tonight — it is a date.",
      "Our date is the best part of my week.",
    ],
  ),
  _GestureOption('call_me', 'Call me when you can', Icons.call_outlined, [
    "Call me when you can — I miss your voice.",
    "No rush. Whenever you are free, I would love to talk.",
    "I have something to tell you. Call me when you can?",
    "Your voice would make my day. Call me later?",
  ]),
  _GestureOption('safe_travels', 'Safe travels', Icons.flight_takeoff, [
    "Safe travels, my love. Text me when you land.",
    "Every mile brings you closer. Travel safe.",
    "Wishing you smooth skies and an easy journey.",
    "Have a safe trip. My heart is traveling with you.",
  ]),
  // Missing each other.
  _GestureOption('miss_you', 'I miss you', Icons.heart_broken_outlined, [
    'I miss you more than words can say.',
    'Wish you were here with me right now.',
    'Across the distance, I am missing you.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Everything reminds me of you today.",
    "Counting down until I can see you again.",
  ]),
  _GestureOption(
    'miss_together',
    'I miss us together',
    Icons.people_alt_outlined,
    [
      'I miss the simple moments when we are side by side.',
      'I miss our laughter and the ordinary magic of us together.',
      'I cannot wait for our next moment together.',
      // R64: more messages (appended, so edited/hidden ones keep their place).
      "Our next hug is going to be a long one.",
      "I miss sharing ordinary days with you.",
    ],
  ),
  _GestureOption('miss_home', 'I miss our home', Icons.home_outlined, [
    'I miss the feeling of being home with you.',
    'Home is wherever we get to be together.',
    'Missing our little routines and our place.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "I miss our coffee mornings at home.",
    "Our place is not the same without both of us.",
  ]),
  _GestureOption('miss_kids', 'I miss our kids', Icons.child_care_outlined, [
    'I am missing our kids and all their little moments.',
    'Sending extra love to the little ones today.',
    'I wish I could share this moment with our family.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Give the little ones a big hug from me.",
    "Tell the kids I love them to the moon and back.",
  ]),
  _GestureOption('miss_pets', 'I miss our furry ones', Icons.pets_outlined, [
    'Please give our furry ones an extra cuddle from me.',
    'I miss their little paws and all the chaos they bring.',
    'Thinking of our furry family today.',
    // R64: more messages (appended, so edited/hidden ones keep their place).
    "Tell our furry ones I will be home soon.",
    "A scratch behind the ears from me, please.",
  ]),
];

class _PartnerGesturesScreenState extends State<PartnerGesturesScreen> {
  final db = Supabase.instance.client;
  String? spaceId, recipientId, recipientName, sendToLabel;
  String? busyKind, error;
  String? lastSent, lastSentAt;
  bool loading = true;
  List<Map<String, dynamic>> custom = [];
  List<Map<String, dynamic>> overrides = [];

  /// R75: living together — no "from miles away" messages, no missing-home types.
  bool together = false;
  String query = '';
  Future<void> _library([String? type]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartnerGesturesScreen(manageOnly: true, type: type),
      ),
    );
    if (mounted) await _load();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// D149 (owner: "why can't we save the gestures on the phone?"): the screen
  /// keeps a copy of what it loaded (your own gestures, edited preset texts,
  /// partner, last sent) in the phone's encrypted storage and shows it at once;
  /// the server is still asked in the background for any change.
  static const _store = FlutterSecureStorage();
  String _copyKey(String me) => 'onespace_gestures_v1_$me';
  Future<void> _showSavedCopy(String me) async {
    try {
      final raw = await _store.read(key: _copyKey(me));
      if (raw == null || !mounted || spaceId != null) return;
      final c = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        spaceId = c['space'] as String?;
        recipientId = c['recipient'] as String?;
        recipientName = c['recipient_name'] as String?;
        sendToLabel = c['label'] as String?;
        lastSentAt = c['last_sent_at'] as String?;
        together = c['together'] == true;
        custom = List<Map<String, dynamic>>.from(
          (c['custom'] as List?) ?? const [],
        );
        overrides = List<Map<String, dynamic>>.from(
          (c['overrides'] as List?) ?? const [],
        );
        loading = false;
      });
    } catch (_) {
      /* A damaged copy is ignored. */
    }
  }

  void _saveCopy(String me) {
    _store
        .write(
          key: _copyKey(me),
          value: jsonEncode({
            'space': spaceId,
            'recipient': recipientId,
            'recipient_name': recipientName,
            'label': sendToLabel,
            'last_sent_at': lastSentAt,
            'together': together,
            'custom': custom,
            'overrides': overrides,
          }),
        )
        .catchError((Object _) {});
  }

  Future<void> _load() async {
    final me0 = db.auth.currentUser?.id;
    if (me0 != null) await _showSavedCopy(me0);
    try {
      final space = await CurrentSpaceCache.instance.get();
      final me = db.auth.currentUser?.id;
      if (space == null || me == null) {
        if (mounted) {
          setState(() => loading = false);
        }
        return;
      }
      // D149 (speed): one round of requests instead of six in a row
      // (each ~0.3 s to the QA server).
      final presetQuery = OneSpaceEnv.usesLegacyBackend
          ? db
                .from('gesture_message_overrides')
                .select('kind,message_index,message,disabled')
                .eq('space_id', space)
          : db
                .from('gesture_message_overrides')
                .select('kind,message_index,message,disabled');
      Future<T?> soft<T>(Future<T> f) =>
          f.then<T?>((v) => v).catchError((Object _) => null);
      final got = await Future.wait<dynamic>([
        SpaceMembersCache.of(db, space),
        db
            .from('spaces')
            .select('relationship_mode')
            .eq('id', space)
            .maybeSingle(),
        db
            .from('gesture_templates')
            .select('id,title,message,kind')
            .eq('space_id', space)
            .eq('creator_id', me)
            .order('created_at', ascending: false),
        presetQuery.eq('owner_id', me),
        // Sending gestures remains available even if history is offline.
        soft(
          db
              .from('partner_gestures')
              .select('created_at')
              .eq('space_id', space)
              .eq('sender_id', me)
              .order('created_at', ascending: false)
              .limit(1),
        ),
        soft(
          db
              .from('profiles')
              .select('partner_label,partner_labels')
              .eq('id', me)
              .maybeSingle(),
        ),
      ]);
      final members = got[0] as List<Map<String, dynamic>>;
      final mode = got[1] as Map<String, dynamic>?;
      final livingTogether = mode?['relationship_mode'] == 'living_together';
      final partner = members.where((m) => m['user_id'] != me).firstOrNull;
      if (!mounted) {
        return;
      }
      final other = partner?['user_id']?.toString();
      final names = CurrentSpaceCache.instance.memberNamesFor(space);
      final templates = List<Map<String, dynamic>>.from(got[2] as List);
      final updated = List<Map<String, dynamic>>.from(got[3] as List);
      String? latest;
      final recent = got[4] as List?;
      if (recent != null && recent.isNotEmpty) {
        latest = (recent.first as Map)['created_at']?.toString();
      }
      String? label;
      final mine = got[5] as Map<String, dynamic>?;
      try {
        final pet =
            (mine?['partner_labels'] as List?)
                ?.map((x) => x.toString().trim())
                .where((x) => x.isNotEmpty)
                .toList() ??
            const <String>[];
        final plain = mine?['partner_label']?.toString().trim() ?? '';
        // "your love" for an endearment, the name itself for a plain label.
        label = pet.isNotEmpty
            ? 'your ' +
                  pet.first.replaceFirst(
                    RegExp(r'^(my|your)\s+', caseSensitive: false),
                    '',
                  )
            : plain.isNotEmpty
            ? plain
            : null;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        sendToLabel = label;
        lastSentAt = latest;
        spaceId = space;
        recipientId = other;
        recipientName = other == null
            ? null
            : (names?[other] ?? 'your partner');
        custom = templates;
        overrides = updated;
        together = livingTogether;
        loading = false;
      });
      _saveCopy(me);
    } catch (_) {
      // With a saved copy on screen, stay quiet; gestures still send or say why.
      if (mounted) {
        setState(() {
          if (spaceId == null) error = 'Could not load your shared space.';
          loading = false;
        });
      }
    }
  }

  Color _tint(String kind) => switch (kind) {
    'hug' ||
    'goodnight' ||
    'miss_home' ||
    'miss_kids' ||
    'proud' ||
    'safe_travels' ||
    'date_night' => SpaceDesign.blue,
    'morning' ||
    'lucky' ||
    'kiss' ||
    'thanks' ||
    'call_me' => SpaceDesign.orange,
    'thinking' || 'support' || 'miss_pets' || 'get_well' => SpaceDesign.jade,
    _ => SpaceDesign.rose,
  };

  List<String> pool(_GestureOption option) => GesturePoolRules.activeMessages(
    kind: option.id,
    builtIn: option.messages,
    overrides: overrides,
    custom: custom,
    together: together,
  );
  List<_GestureOption> get sendable => together
      ? _options
            .where((o) => !GesturePoolRules.apartOnly.contains(o.id))
            .toList()
      : _options;
  Future<void> editPreset(_GestureOption option, int index) async {
    final old = overrides
        .where((o) => o['kind'] == option.id && o['message_index'] == index)
        .firstOrNull;
    final message = TextEditingController(
      text: old?['message']?.toString() ?? option.messages[index],
    );
    var disabled = old?['disabled'] == true;
    try {
      final accepted = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          fullscreenDialog: true,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => EditorPage(
              illustration: Icons.favorite_border_rounded,
              title: Text(tt('Edit ') + option.title),
              content: WritingSheet(
                tint: _tint(option.id),
                children: [
                  TextField(
                    controller: message,
                    style: Theme.of(ctx).textTheme.bodyLarge
                        ?.copyWith(height: 1.5),
                    maxLength: 240,
                    minLines: 3,
                    maxLines: 6,
                    decoration: InputDecoration(
                      labelText: tt('Message'),
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OptionChip(
                      label: tt('Don’t pick this one at random'),
                      icon: Icons.visibility_off_outlined,
                      value: disabled,
                      onChanged: (v) => update(() => disabled = v),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(tt('Cancel')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(tt('Save')),
                ),
              ],
            ),
          ),
        ),
      );
      if (accepted != true || spaceId == null) return;
      final me = db.auth.currentUser!.id;
      await db.from('gesture_message_overrides').upsert({
        if (!OneSpaceEnv.usesLegacyBackend)
          'private_space_id': me
        else
          'space_id': spaceId,
        'owner_id': me,
        'kind': option.id,
        'message_index': index,
        'message': message.text.trim(),
        'disabled': disabled,
      }, onConflict: 'owner_id,kind,message_index');
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Unable to update gesture message.'))),
        );
      }
    } finally {
      message.dispose();
    }
  }

  Widget gestureLibrary() {
    final d = SpaceDesign.of(context);
    final options = sendable.where((option) {
      if (query.isEmpty) return true;
      return [
        tt(option.title),
        ...pool(option).map((x) => tt(x)),
      ].any((x) => x.toLowerCase().contains(query));
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.type == null) ...[
          TextField(
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              prefixIcon: const SpaceIcon(Icons.search),
              hintText: connectText('Find a message', 'البحث عن رسالة'),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            connectText(
              'Each gesture sends one of your active messages at random.',
              'تُرسل رسالة عشوائية من رسائلك النشطة مع كل لفتة.',
            ),
            style: TextStyle(fontSize: 13, color: d.sub),
          ),
          const SizedBox(height: 10),
          for (final option in options)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SpaceArt(gestureArtwork(option.id), width: 44),
              title: Text(
                tt(option.title),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                tt(pool(option).length.toString() + ' active messages'),
              ),
              trailing: const SpaceIcon(Icons.chevron_right, size: 18),
              onTap: () => _library(option.id),
            ),
          if (options.isEmpty)
            Text(connectText('No matching messages', 'لا توجد رسائل مطابقة')),
        ] else
          for (final option in _options.where((o) => o.id == widget.type)) ...[
            for (var index = 0; index < option.messages.length; index++)
              ListTile(
                dense: true,
                title: Text(
                  tt(
                    overrides
                            .where(
                              (o) =>
                                  o['kind'] == option.id &&
                                  o['message_index'] == index,
                            )
                            .firstOrNull?['message']
                            ?.toString() ??
                        option.messages[index],
                  ),
                ),
                subtitle: Text(
                  tt(
                    overrides.any(
                          (o) =>
                              o['kind'] == option.id &&
                              o['message_index'] == index &&
                              o['disabled'] == true,
                        )
                        ? 'Hidden from pool'
                        : 'Built-in · editable',
                  ),
                ),
                trailing: IconButton(
                  tooltip: tt('Edit this message'),
                  icon: const SpaceIcon(Icons.edit_outlined),
                  onPressed: () => editPreset(option, index),
                ),
              ),
            for (final item in custom.where((row) => row['kind'] == option.id))
              ListTile(
                dense: true,
                title: Text(tt(item['message']?.toString() ?? '')),
                subtitle: Text(tt('My message')),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: tt('Edit'),
                      icon: const SpaceIcon(Icons.edit_outlined),
                      onPressed: () => _createCustom(item),
                    ),
                    IconButton(
                      tooltip: tt('Remove'),
                      icon: const SpaceIcon(Icons.delete_outline),
                      onPressed: () => _deleteCustom(item['id'].toString()),
                    ),
                  ],
                ),
              ),
          ],
      ],
    );
  }

  Future<void> _createCustom([Map<String, dynamic>? original]) async {
    try {
      // R55: a page with Cancel/Save at the bottom, not a pop-up.
      final data = await Navigator.of(context).push<Map<String, String?>>(
        MaterialPageRoute(
          builder: (_) => GestureEditorPage(
            original: original,
            options: {
              if (widget.type != null)
                for (final o in _options.where((x) => x.id == widget.type))
                  o.id: o.title,
              for (final o in sendable) o.id: o.title,
            },
          ),
        ),
      );
      if (data == null || spaceId == null || recipientId == null) return;
      if (original == null) {
        await db.from('gesture_templates').insert({
          'space_id': spaceId,
          'recipient_id': recipientId,
          'title': data['title'],
          'message': data['message'],
          'kind': data['kind'],
          'scheduled_moment': null,
        });
      } else {
        await db
            .from('gesture_templates')
            .update({
              'title': data['title'],
              'message': data['message'],
              'kind': data['kind'],
              'scheduled_moment': null,
            })
            .eq('id', original['id'].toString())
            .eq('creator_id', db.auth.currentUser!.id);
      }
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not save this gesture.'))),
        );
      }
    }
  }

  Future<void> _deleteCustom(String id) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(tt('Remove personal gesture?')),
        content: Text(
          tt(
            'Sent messages remain in gesture history. '
            'This only removes your reusable template.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tt('Keep')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tt('Remove')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await db.from('gesture_templates').delete().eq('id', id);
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tt('Could not delete gesture.'))),
        );
      }
    }
  }

  Future<void> _chooseGesture() async {
    if (busyKind != null || recipientId == null) return;
    final choices = sendable;
    var kind = together ? 'thinking' : 'miss_you';
    final chosen = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (route) => StatefulBuilder(
          builder: (ctx, update) => EditorScaffold(
            title: tt('A little love'),
            illustration: Icons.favorite_border_rounded,
            saveLabel: tt('Send'),
            isNew: true,
            isChanged: () => false,
            isComplete: () => true,
            onSave: () => Navigator.pop(route, kind),
            body: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                ChoicePickerField<String>(
                  label: connectText('Gesture', 'اللفتة'),
                  icon: Icons.favorite_border,
                  options: {
                    for (final choice in choices) choice.id: choice.title,
                  },
                  selected: kind,
                  onSelected: (v) {
                    if (v != null) update(() => kind = v);
                  },
                ),
                const SizedBox(height: 15),
                ConnectCover(
                  title:
                      tt('Send to ') +
                      (sendToLabel ?? recipientName ?? tt('Your partner')),
                  icon: Icons.shuffle,
                  accent: rose,
                  caption: connectText(
                    'One of your active messages will be chosen at random.',
                    'سيتم اختيار رسالة عشوائية من رسائلك النشطة.',
                  ),
                ),
                ListTile(
                  leading: const SpaceArt('love', width: 46),
                  title: Text(tt('Create my own gesture')),
                  trailing: const SpaceIcon(Icons.chevron_right),
                  onTap: () => _createCustom(),
                ),
                ListTile(
                  leading: SpaceArt(gestureArtwork(kind), width: 46),
                  title: Text(connectText('Edit messages', 'تعديل الرسائل')),
                  trailing: const SpaceIcon(Icons.chevron_right),
                  onTap: () => _library(kind),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || chosen == null) return;
    final option = sendable.where((o) => o.id == chosen).firstOrNull;
    if (option != null) await _send(option);
  }

  Future<void> _send(_GestureOption option) async {
    if (busyKind != null || spaceId == null || recipientId == null) {
      return;
    }
    final messages = pool(option);
    if (messages.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tt('No active messages in this gesture type.')),
          ),
        );
      }
      return;
    }
    final random = Random();
    var i = random.nextInt(messages.length);
    if (messages.length > 1 && messages[i] == lastSent) {
      i = (i + 1) % messages.length;
    }
    final message = messages[i];
    setState(() {
      busyKind = option.id;
      error = null;
    });
    try {
      await db.from('partner_gestures').insert({
        'space_id': spaceId,
        'recipient_id': recipientId,
        'kind': option.id,
        'message': message,
      });
      if (mounted) {
        setState(() {
          lastSent = message;
          lastSentAt = DateTime.now().toUtc().toIso8601String();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tt('Sent to ') + (recipientName ?? 'your partner')),
          ),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not send this gesture. Please retry.');
      }
    } finally {
      if (mounted) {
        setState(() => busyKind = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = SpaceDesign.of(context);
    final type = _options.where((o) => o.id == widget.type).firstOrNull;
    final to = sendToLabel ?? recipientName ?? tt('Your partner');
    final last = LovePromptRules.lastSentSummary(lastSentAt, DateTime.now());
    final options = sendable;
    final groups = [
      (0, 6, connectText('Everyday love', 'حب كل يوم')),
      (6, 8, connectText('Morning & night', 'الصباح والمساء')),
      (8, 13, connectText('Care & support', 'الاهتمام والدعم')),
      (13, 17, connectText('Plans & moments', 'خطط ولحظات')),
      (17, 22, connectText('Missing you', 'الاشتياق')),
    ];
    return SpacePaper(
      'connect',
      child: Scaffold(
        appBar: connectBar(
          context,
          type != null
              ? tt(type.title)
              : widget.manageOnly
              ? connectText('Gesture messages', 'رسائل اللفتات')
              : tt('A little love'),
          type != null
              ? gestureArtwork(type.id)
              : widget.manageOnly
              ? 'gestures'
              : 'love',
          sub: widget.manageOnly
              ? tt('My gesture library')
              : recipientId != null
              ? tt('Send to ') + to
              : null,
        ),
        floatingActionButton: recipientId == null
            ? null
            : !widget.manageOnly
            ? AddFabMenu(
                label: tt('A little love'),
                options: [
                  AddFabOption(
                    connectText('Choose a gesture', 'اختر لفتة حب'),
                    Icons.favorite_border,
                    _chooseGesture,
                    art: 'gestures',
                  ),
                  AddFabOption(
                    tt('Create my own gesture'),
                    Icons.edit_outlined,
                    () => _createCustom(),
                    art: 'love',
                  ),
                ],
              )
            : AddFab(
                label: 'Create my own gesture',
                onPressed: () => _createCustom(),
              ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 100),
            children: [
              if (!widget.manageOnly)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const GestureHistoryScreen(),
                        ),
                      ),
                      icon: const SpaceIcon(Icons.history, size: 18),
                      label: Text(tt('Our gestures')),
                    ),
                    if (recipientId != null)
                      TextButton.icon(
                        onPressed: () => _library(),
                        icon: const SpaceIcon(Icons.tune, size: 18),
                        label: Text(connectText('Messages', 'الرسائل')),
                      ),
                  ],
                ),
              if (!widget.manageOnly && last != null)
                Text(tt(last), style: TextStyle(color: d.sub, fontSize: 12)),
              if (loading) const Center(child: CircularProgressIndicator()),
              if (!loading && recipientId == null)
                Text(tt('Connect your partner to send a gesture.')),
              if (error != null)
                Text(tt(error!), style: TextStyle(color: d.danger)),
              if (recipientId != null)
                if (widget.manageOnly)
                  gestureLibrary()
                else
                  for (final group in groups)
                    if (group.$1 < options.length) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 12),
                        child: Text(group.$3, style: d.title(21)),
                      ),
                      ConnectShelf(
                        children: [
                          for (final option
                              in options
                                  .skip(group.$1)
                                  .take(group.$2 - group.$1))
                            ConnectTile(
                              title: tt(option.title),
                              accent: _tint(option.id),
                              busy: busyKind == option.id,
                              onTap: busyKind == null
                                  ? () => _send(option)
                                  : null,
                              symbol: SpaceArt(
                                gestureArtwork(option.id),
                                width: 63,
                              ),
                            ),
                        ],
                      ),
                    ],
            ],
          ),
        ),
      ),
    );
  }
}

/// R55: create or edit my own gesture on its own page.
class GestureEditorPage extends StatefulWidget {
  const GestureEditorPage({super.key, this.original, required this.options});
  final Map<String, dynamic>? original;
  final Map<String, String> options;
  @override
  State<GestureEditorPage> createState() => _GestureEditorPageState();
}

class _GestureEditorPageState extends State<GestureEditorPage>
    with FormChangeTracker<GestureEditorPage> {
  late final TextEditingController name = TextEditingController(
    text: widget.original?['title']?.toString() ?? '',
  );
  late final TextEditingController body = TextEditingController(
    text: widget.original?['message']?.toString() ?? '',
  );
  late String kind =
      widget.original?['kind']?.toString() ?? widget.options.keys.first;
  @override
  String get signature => [name.text, body.text, kind].join('|');
  @override
  void dispose() {
    name.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EditorScaffold(
    illustration: Icons.volunteer_activism_outlined,
    title: widget.original == null ? tt('Add new gesture') : tt('Edit gesture'),
    isNew: widget.original == null,
    isChanged: () => changed,
    isComplete: () =>
        name.text.trim().isNotEmpty && body.text.trim().isNotEmpty,
    listenTo: [name, body],
    onSave: () => Navigator.pop(context, <String, String?>{
      'title': name.text.trim(),
      'message': body.text.trim(),
      'kind': kind,
    }),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        WritingSheet(
          tint: GestureTheme.forKind(kind).color,
          children: [
            TextField(
              controller: name,
              style: Theme.of(context).textTheme.titleLarge,
              maxLength: 60,
              autofocus: widget.original == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tt('Gesture name *'),
                hintText: tt('Morning coffee wish'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: body,
              maxLength: 240,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: tt('Your message *'),
                alignLabelWithHint: true,
                hintText: tt('What your partner will read'),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
        widget.options.length <= 6
            ? ChoiceRow<String>(
                label: connectText('Gesture type', 'نوع اللفتة'),
                options: widget.options,
                selected: widget.options.containsKey(kind)
                    ? kind
                    : widget.options.keys.first,
                onSelected: (v) {
                  if (v != null) setState(() => kind = v);
                },
              )
            : ChoicePickerField<String>(
                label: connectText('Gesture type', 'نوع اللفتة'),
                icon: Icons.favorite_border,
                options: widget.options,
                selected: widget.options.containsKey(kind)
                    ? kind
                    : widget.options.keys.first,
                onSelected: (v) {
                  if (v != null) setState(() => kind = v);
                },
              ),
      ],
    ),
  );
}

/// R61: a message for [kind] (used when a gesture is sent by voice).
String? gestureMessageFor(String kind) {
  final o = _options.where((x) => x.id == kind).firstOrNull;
  if (o == null || o.messages.isEmpty) return null;
  return o.messages[Random().nextInt(o.messages.length)];
}

/// R61: the gesture's title ("Send a hug").
String? gestureTitleFor(String kind) =>
    _options.where((x) => x.id == kind).firstOrNull?.title;
