import 'package:material_ui/material_ui.dart';

import '../../l10n/phrases.dart';
import '../../l10n/phrases_ar.dart';

/// Purpose starters for a new Activity (spec 2.1). Each fills the details with
/// a short, editable outline so the Activity starts with the right shape.
enum ActivityPurpose {
  buy(
    'buy',
    'Buy something',
    Icons.shopping_bag_outlined,
    'What we need and why.',
    [
      'Agree on a budget',
      'Compare at least two options',
      'Choose where to buy',
    ],
  ),
  findService(
    'find_service',
    'Find a service or provider',
    Icons.manage_search_outlined,
    'What we are looking for, and when.',
    [
      'List places or people to contact',
      'Ask about times and prices',
      'Pick a start date',
    ],
  ),
  planEvent(
    'plan_event',
    'Plan an event',
    Icons.celebration_outlined,
    'What we are celebrating and why.',
    [
      'Set the date and place',
      'Make the guest list',
      'Send invitations',
      'Prepare what we need',
    ],
  ),
  decide(
    'decide',
    'Decide something',
    Icons.balance_outlined,
    'The question we need to answer.',
    [
      'Write down the options',
      'Each of us says what matters most',
      'Agree on a decision date',
    ],
  ),
  note(null, 'Just a note', Icons.notes_outlined, '', []);

  const ActivityPurpose(
    this.templateKey,
    this.label,
    this.icon,
    this.outline,
    this.steps,
  );
  final String? templateKey;

  static ActivityPurpose? fromKey(Object? key) {
    if (key is! String) return null;
    return values.where((p) => p.templateKey == key).firstOrNull;
  }

  /// Old builds only saved localized starter steps. Require two different
  /// original steps from a single template. Never guess from user titles.
  static ActivityPurpose? fromLegacySteps(Set<String> labels) {
    if (labels.length < 2) return null;
    ActivityPurpose? result;
    for (final purpose in values) {
      final matches = purpose.steps
          .where(
            (step) => labels.contains(step) || labels.contains(arPhrases[step]),
          )
          .length;
      if (matches < 2) continue;
      if (result != null) return null;
      result = purpose;
    }
    return result;
  }

  final String label;
  final IconData icon;
  final String outline;

  /// R55: sections pre-added to the new Activity as open steps, so it starts
  /// with the right shape (each can be edited, ticked or removed).
  final List<String> steps;

  List<Map<String, dynamic>> sectionsFor(String activityId) => [
    for (final step in steps)
      {
        'activity_id': activityId,
        'kind': 'step',
        'label': tt(step),
        'payload': {'value': '', 'status': 'open'},
      },
  ];
}
