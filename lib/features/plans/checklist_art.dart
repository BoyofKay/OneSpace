/// Picks a local illustration without storing guesses or sending list titles
/// anywhere. A real trip link wins. Use a plain clipboard for unrecognized titles.
abstract final class ChecklistArt {
  static final _separator = RegExp(r'[^\p{L}]+', unicode: true);
  static final _marks = RegExp(r'[ـً-ٰٟ]');
  static final _alef = RegExp('[إأآ]');

  static const _topics = <String, Set<String>>{
    'market': {
      'groceries',
      'grocery',
      'market',
      'shopping',
      'supermarket',
      'مشتريات',
      'تسوق',
      'بقالة',
      'مقاضي',
      'سوبرماركت',
      'سوق',
      'تموين',
      'طلبات',
      'خضار',
    },
    'trips': {
      'trip',
      'trips',
      'travel',
      'travelling',
      'traveling',
      'flight',
      'packing',
      'vacation',
      'luggage',
      'airport',
      'سفر',
      'رحلة',
      'مطار',
      'طيران',
      'امتعة',
      'رحلات',
      'شنط',
      'حقائب',
    },
    'photo': {
      'photo',
      'photos',
      'photography',
      'album',
      'pictures',
      'صور',
      'تصوير',
      'البوم',
    },
    'book': {
      'books',
      'book',
      'read',
      'reading',
      'study',
      'school',
      'exam',
      'exams',
      'homework',
      'كتب',
      'كتاب',
      'قراءة',
      'دراسة',
      'مدرسة',
      'مذاكرة',
      'امتحانات',
      'اختبارات',
      'واجبات',
    },
    'occasions': {
      'gifts',
      'gift',
      'birthday',
      'wedding',
      'anniversary',
      'party',
      'هدية',
      'هدايا',
      'ميلاد',
      'زفاف',
      'حفلة',
    },
    'dinner': {
      'dinner',
      'lunch',
      'breakfast',
      'recipes',
      'cooking',
      'meals',
      'meal',
      'kitchen',
      'طبخ',
      'وصفات',
      'وجبات',
      'مطبخ',
      'عشاء',
      'غداء',
      'فطور',
      'افطار',
      'اكل',
    },
    'filmnight': {
      'film',
      'films',
      'movie',
      'movies',
      'cinema',
      'فيلم',
      'افلام',
      'سينما',
    },
    'budget': {
      'budget',
      'bills',
      'payments',
      'expenses',
      'finances',
      'ميزانية',
      'فواتير',
      'مصروفات',
      'مدفوعات',
    },
    'documents': {
      'passport',
      'passports',
      'visa',
      'visas',
      'جوازات',
      'تاشيرة',
      'تاشيرات',
    },
    'game': {'games', 'gaming', 'العاب'},
  };

  static String forList(String title, {String? tripId}) {
    if (tripId != null && tripId.trim().isNotEmpty) return 'trips';
    final words = title
        .toLowerCase()
        .replaceAll(_marks, '')
        .replaceAll(_alef, 'ا')
        .split(_separator)
        .where((word) => word.isNotEmpty)
        .toSet();
    for (final word in words.toList()) {
      if (word.startsWith('ال')) words.add(word.substring(2));
      if (word.startsWith('وال') || word.startsWith('بال')) {
        words.add(word.substring(3));
      }
      if (word.startsWith('لل')) words.add(word.substring(2));
    }
    for (final topic in _topics.entries) {
      if (words.any(topic.value.contains)) return topic.key;
    }
    return 'tasks';
  }
}
