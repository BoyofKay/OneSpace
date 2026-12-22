import '../../core/onespace_brand.dart';

/// OneSpace invitation codes are 64 hexadecimal characters.
///
/// The matcher also accepts a pasted email, SMS, link or WhatsApp message.
String? normalizedInvitationCode(String input) {
  final code = input.trim().toLowerCase();
  if (RegExp(r'^[0-9a-f]{64}$').hasMatch(code)) return code;
  final found = RegExp(r'(?<![0-9a-f])[0-9a-f]{64}(?![0-9a-f])')
      .firstMatch(code);
  return found?.group(0);
}

/// Use a first-party HTTPS link so a recipient has a browser fallback.
/// A verified App/Universal Link can open the installed application directly.
Uri invitationWebLink(String code, {bool qa = false}) => Uri.https(
  'onespace.live',
  qa ? '/qa-invite/' : '/app-invite/',
  {'code': code},
);

/// Used only when the person explicitly chooses "Open in OneSpace" on web.
/// QA and Production must not consume each other's invitations.
Uri invitationAppLink(String code, {bool qa = false}) => Uri(
  scheme: qa ? 'onespace-preview' : 'onespace',
  host: 'invite',
  queryParameters: {'code': code},
);

/// Reject unrelated links, wrong environments and malformed codes.
String? invitationCodeFromUri(Uri uri, {bool qa = false}) {
  final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
  final isWebsite =
      uri.scheme == 'https' &&
      uri.host == 'onespace.live' &&
      (qa
          ? (path == '/qa-invite/' ||
                (path == '/app-invite/' && uri.queryParameters['env'] == 'qa'))
          : (path == '/app-invite/' && uri.queryParameters['env'] != 'qa'));
  final isApp =
      uri.scheme == (qa ? 'onespace-preview' : 'onespace') &&
      uri.host == 'invite';
  if (!isWebsite && !isApp) return null;
  final code = uri.queryParameters['code'];
  if (code == null) return null;
  // The query parameter must contain ONLY a code, never arbitrary text.
  return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(code)
      ? code.toLowerCase()
      : null;
}

/// Resending never creates another code or extends the original expiry.
/// For security, invitations should be shared only with the intended partner.
String invitationMessage(
  String code, {
  bool qa = false,
  bool email = false,
  bool arabic = false,
}) {
  final link = invitationWebLink(code, qa: qa);
  if (arabic) {
    if (email) {
      return 'أودّ أن تكون لنا مساحة مشتركة على OneSpace.\n\n'
          'اضغط على الرابط للانضمام إليّ\n$link\n\n'
          'إذا لم يفتح الرابط التطبيق، اختر «فتح في OneSpace» من الصفحة '
          'أو أدخل رمز الدعوة يدويًا\n$code\n\n'
          'ستجد معلومات توفر التطبيق على Google Play وApp Store في صفحة الدعوة.\n\n'
          '${OneSpaceBrand.taglineAr}\nhttps://onespace.live/ar/';
    }
    return 'انضم إليّ على OneSpace! 💙\n\n'
        'افتح دعوتك\n$link\n\n'
        'إذا لم يكن التطبيق مثبّتًا، اتبع التعليمات في صفحة الدعوة.\n'
        'رمز الدعوة لإدخاله يدويًا عند الحاجة\n$code\n\n'
        '${OneSpaceBrand.taglineAr}';
  }
  if (email) {
    return 'I would love for us to have a space of our own on OneSpace.\n\n'
        'Tap the link below to join me:\n$link\n\n'
        'If the link doesn’t open OneSpace, choose Open in OneSpace on that page, '
        'or enter this code manually:\n$code\n\n'
        'Google Play and App Store availability is shown on the invitation page.\n\n'
        '${OneSpaceBrand.tagline}\nhttps://onespace.live';
  }
  return 'Join me on OneSpace! 💙\n\n'
      'Open your invitation:\n$link\n\n'
      'If the app is not installed, use the instructions on that page.\n'
      'Manual invitation code (if needed):\n$code\n\n'
      '${OneSpaceBrand.tagline}';
}

/// RFC 6068 mailto is NOT HTML form encoding. Gmail may show `+` literally.
/// Encode query components with %20 and %0A, not Uri.queryParameters.
Uri invitationEmailDraftUri(
  String code, {
  bool qa = false,
  bool arabic = false,
}) {
  final subject = arabic
      ? 'دعوة إلى مساحة مشتركة على OneSpace'
      : 'A little space for us — OneSpace invitation';
  final message = invitationMessage(code, qa: qa, email: true, arabic: arabic);
  return Uri(
    scheme: 'mailto',
    query:
        'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(message)}',
  );
}
