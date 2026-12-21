import '../calendar/calendar_rules.dart';

enum JourneySection { itinerary, documents, plans, bookings, places }

/// Same date-only contract as the trip card. Local midnight, not elapsed
/// 24-hour periods, determines whether a flight is today.
enum JourneyPhase {
  preparing,
  departure,
  away,
  returning,
  sameDay,
  past;

  static JourneyPhase forTrip(Map<String, dynamic> trip, DateTime now) {
    if (trip['archived_at'] != null || trip['status'] == 'cancelled') {
      return past;
    }
    final start = DateTime.tryParse(trip['start_on']?.toString() ?? '');
    if (start == null) return preparing;
    final today = CalendarRules.day(now);
    if (today.isBefore(start)) return preparing;
    final end = trip['trip_type'] == 'one_way'
        ? null
        : DateTime.tryParse(trip['end_on']?.toString() ?? '');
    if (start == today) return end == start ? sameDay : departure;
    if (end == null || today.isAfter(end)) return past;
    return today == end ? returning : away;
  }

  /// Keep the itinerary, documents and plans next to one another. The
  /// surrounding tools move with the travel day, never the user's selection.
  List<JourneySection> get sections {
    const main = [
      JourneySection.itinerary,
      JourneySection.documents,
      JourneySection.plans,
    ];
    const bookings = JourneySection.bookings;
    const places = JourneySection.places;
    return switch (this) {
      preparing || past => const [...main, bookings, places],
      departure || sameDay => const [bookings, ...main, places],
      away => const [places, ...main, bookings],
      returning => const [...main, places, bookings],
    };
  }

  JourneySection get initialSection => switch (this) {
    departure || returning || sameDay => JourneySection.documents,
    _ => JourneySection.itinerary,
  };
}

/// On a travel day, put documents attached to that day's stops first.
/// Preserve the supplied order inside each group. A removed document or
/// one attached to a removed stop must never be promoted to today's list.
List<Map<String, dynamic>> journeyDocuments({
  required Iterable<Map<String, dynamic>> documents,
  required Iterable<Map<String, dynamic>> stops,
  required DateTime now,
  required bool showRemoved,
}) {
  final today = CalendarRules.sqlDate(now);
  final ids = {
    for (final stop in stops)
      if (stop['archived_at'] == null &&
          stop['id'] != null &&
          (stop['local_date'] == today || stop['end_date'] == today))
        stop['id'],
  };
  final current = <Map<String, dynamic>>[];
  final remaining = <Map<String, dynamic>>[];
  final removed = <Map<String, dynamic>>[];
  for (final doc in documents) {
    if (doc['archived_at'] != null) {
      if (showRemoved) removed.add(doc);
    } else if (ids.contains(doc['item_id'])) {
      current.add(doc);
    } else {
      remaining.add(doc);
    }
  }
  return [...current, ...remaining, ...removed];
}

/// A booking is an explicit reservation or has a confirmation number.
/// A plan, route or research URL alone is not evidence of a reservation.
bool journeyHasReservation(Map<String, dynamic> entry) =>
    entry['archived_at'] == null &&
    (entry['kind'] == 'booking' ||
        (entry['booking_reference']?.toString().trim().isNotEmpty ?? false));
