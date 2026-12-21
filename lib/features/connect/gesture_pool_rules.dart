import 'dart:math';

/// Pure gesture-message pool rules shared by the sender and regression tests.
class GesturePoolRules {
  const GesturePoolRules._();

  /// R75 (Ahmed): words that only make sense when you live apart. When the
  /// couple lives together, built-in messages with these words are never
  /// picked (by the Send button or by the automatic morning/evening/night
  /// messages). Mirrors private.gesture_mentions_distance in the database.
  static final distance = RegExp(
    r"\bmiles\b|distance|from afar|far away|time zones?\b|"
    r"see you again|wish you were here|will be home|until I can see",
    caseSensitive: false,
  );
  static bool mentionsDistance(String text) => distance.hasMatch(text);

  /// Gesture types that only make sense apart (hidden from Send when together).
  static const apartOnly = {
    'miss_together',
    'miss_home',
    'miss_kids',
    'miss_pets',
  };

  /// A hide/unhide operation stores the original preset alongside the flag.
  /// Only changed presets and personal templates are user-authored.
  static String preset(
    String original,
    String? edited,
    String Function(String)? localize,
  ) => edited == null || edited == original
      ? localize?.call(original) ?? original
      : edited;

  static List<String> activeMessages({
    required String kind,
    required List<String> builtIn,
    required List<Map<String, dynamic>> overrides,
    required List<Map<String, dynamic>> custom,
    bool together = false,
    String Function(String)? localizePreset,
  }) {
    final result = <String>[];
    for (var i = 0; i < builtIn.length; i++) {
      final matches = overrides.where(
        (o) => o['kind'] == kind && o['message_index'] == i,
      );
      final override = matches.isEmpty ? null : matches.first;
      if (override?['disabled'] == true) continue;
      final text = (override?['message']?.toString() ?? builtIn[i]).trim();
      if (together && mentionsDistance(text)) continue;
      // Filter the original text before localizing. User-authored messages
      // are transmitted verbatim even if a UI phrase happens to match.
      final visible = preset(builtIn[i], text, localizePreset);
      if (visible.isNotEmpty && !result.contains(visible)) result.add(visible);
    }
    for (final row in custom) {
      if (row['kind'] != kind) continue;
      final text = row['message']?.toString().trim() ?? '';
      if (text.isNotEmpty && !result.contains(text)) result.add(text);
    }
    return result;
  }
}

/// Visit every distinct active message before starting another shuffled
/// round. Never repeat the previous choice across rounds if there is a choice.
class GestureMessageDeck {
  GestureMessageDeck(List<String> messages, {String? previous, Random? random})
    : _messages = messages.toSet().toList(),
      _random = random ?? Random() {
    _shuffle(previous);
  }

  final List<String> _messages;
  final Random _random;
  int _index = 0;
  String? get current => _messages.isEmpty ? null : _messages[_index];
  bool get hasAlternatives => _messages.length > 1;

  void next() {
    if (!hasAlternatives) return;
    if (_index + 1 == _messages.length) {
      _shuffle(current);
    } else {
      _index++;
    }
  }

  void _shuffle(String? previous) {
    _index = 0;
    _messages.shuffle(_random);
    if (hasAlternatives && _messages.first == previous) {
      final i = 1 + _random.nextInt(_messages.length - 1);
      _messages[0] = _messages[i];
      _messages[i] = previous!;
    }
  }
}
