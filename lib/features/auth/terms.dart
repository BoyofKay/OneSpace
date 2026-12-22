import 'package:onespace/theme/space_icon.dart';

import '../profile/account_surfaces.dart';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:onespace/l10n/phrases.dart';

import '../support/support_screens.dart';

/// R74 (Ahmed): people agree to the terms when they sign up (email only).
/// Bump [termsVersion] when the text changes in substance; everyone is then
/// asked once more. 2026-11-22: solo use, shared editing, separation and
/// account deletion now match ADR-2026-11-20 and the website terms.
/// 2026-11-30 (D144/D153): removed items can be restored for 30 days, then
/// they are deleted for good (privacy summary: Removed items).
/// 2026-12-17 (D166): "Test version" became "Changes to the service" and
/// "end the test or the service" became "end the service" (both stores live);
/// wording only, so the version is NOT bumped and nobody is asked again.
/// 2026-12-22: subscription and access terms require fresh consent.
/// Consent never starts a purchase. Only the store purchase flow does.
const termsVersion = '2026-12-22';

const _termsEn = <(String, String)>[
  (
    'The short version',
    'OneSpace is a private space for you, and for you and your partner if you invite one. Use it kindly and lawfully, keep your password safe, and remember that what you mark "Shared" is seen by your partner.',
  ),
  (
    'Your account',
    'You need to be at least 18. Give a real email address and keep your sign-in private. You are responsible for what happens under your account. You can use OneSpace on your own; a shared space connects exactly two people.',
  ),
  (
    'Your content',
    'What you write and upload stays yours. You give OneSpace only the permission needed to store it, show it to you and your partner, and send you notifications about it. We do not sell it, show ads or use it to profile you. Something you remove can be restored for 30 days; after that it is deleted for good (see Removed items in About and privacy).',
  ),
  (
    'Sharing with your partner',
    'Items marked "Shared" are visible to your partner, who can also edit them, and may notify them. "Only me" items are visible only to you. If either of you leaves the shared space, removes the other or deletes it, everything shared in it is permanently deleted for both of you and cannot be restored; each person keeps their own "Only me" items. If you delete your account, the same happens after a 7-day period in which you can cancel.',
  ),
  (
    'Subscriptions and free access',
    'You get 30 days of free access. Verified Founder Members get one full year instead. Your free period starts when you create your account. If you already had an account when subscriptions became available, it starts on that date.\n\nCheck your end date under Me → Subscription. Changes to offers do not shorten your free period. No card is required and the free period never turns into a paid plan automatically.',
  ),
  (
    'Access with a partner',
    'One paid subscription or Founder year covers you and your linked partner. The standard free period is individual. Your private items stay private. If you unlink, the subscription or Founder year stays with its owner. Each account then uses its own remaining access.',
  ),
  (
    'Price, renewal and cancellation',
    'In the US, a subscription costs \$3.99 per month or \$29.99 per year. The annual plan is paid in full once a year. Google Play or the App Store shows the price in your region, applicable taxes and renewal terms before you confirm. The store’s offer applies.\n\nOnly a purchase you confirm starts a paid subscription. It renews automatically each month or year until you cancel. To stop renewal, open Me → Subscription and manage your plan in the store that billed you. Cancel before the renewal deadline shown there. Access normally continues through the paid period.\n\nDeleting your OneSpace account or uninstalling the app does not cancel a store subscription. Cancel it separately in Google Play or the App Store.\n\nFor refunds, use the store that billed you. Store policies and your rights under applicable law apply.',
  ),
  (
    'When access ends',
    'You can still view, edit, complete and delete existing items wherever you have permission. You need an active plan or free access to create new items or upload new files. Expiry alone deletes nothing. You can still download account data, get help and delete your account. Photos and files are excluded from the download. Normal retention rules still apply.\n\nSign in to the same OneSpace account and the store account used for the purchase. Open Me → Subscription → Restore purchases. If access is still missing, contact support before buying again.',
  ),
  (
    'Acceptable use',
    'Do not use OneSpace to harass, threaten or spy on anyone, to store illegal material, or to break into other accounts or the service. We may suspend accounts that do.',
  ),
  (
    'Changes to the service',
    'We keep improving OneSpace, so features may change. Please keep your own copy of anything important and tell us about problems.',
  ),
  (
    'Ending',
    'You can download your data and delete your account at any time (Me → Your data and account). We may end the service with notice by email.',
  ),
  (
    'Liability',
    'OneSpace is provided "as is". To the extent the law allows, we are not liable for indirect losses or for missed reminders or notifications.',
  ),
  (
    'Privacy',
    'How we handle data is explained in About and privacy. Contact us from the app or the sign-in screen with any question.',
  ),
];

const _termsAr = <(String, String)>[
  (
    'باختصار',
    'OneSpace مساحة خاصة لك، ولك ولشريكك إن دعوته. استخدمه بلطف وبما يوافق القانون، واحفظ كلمة مرورك، وتذكّر أن ما تجعله «مشتركًا» يراه شريكك.',
  ),
  (
    'حسابك',
    'يجب أن يكون عمرك 18 عامًا على الأقل. استخدم بريدًا حقيقيًا وحافظ على سرية تسجيل دخولك. أنت مسؤول عمّا يحدث في حسابك. يمكنك استخدام OneSpace بمفردك؛ والمساحة المشتركة تجمع شخصين فقط.',
  ),
  (
    'محتواك',
    'ما تكتبه وترفعه يبقى ملكك. تمنح OneSpace فقط الإذن اللازم لحفظه وعرضه لك ولشريكك وإرسال إشعارات عنه. لا نبيعه ولا نعرض إعلانات ولا نستخدمه لبناء ملف عنك. ما تحذفه يمكن استعادته خلال 30 يومًا، ثم يُحذف نهائيًا (انظر «العناصر المحذوفة» في «عن التطبيق والخصوصية»).',
  ),
  (
    'المشاركة مع شريكك',
    'العناصر «المشتركة» يراها شريكك ويمكنه تعديلها أيضًا، وقد تصله إشعارات عنها. عناصر «أنا فقط» تراها وحدك. إذا غادر أحدكما المساحة المشتركة أو أزال الآخر أو حذفها، يُحذف كل ما شاركتماه فيها نهائيًا لكليكما ولا يمكن استعادته؛ ويحتفظ كل منكما بعناصره «أنا فقط». وإذا حذفت حسابك، يحدث الأمر نفسه بعد 7 أيام يمكنك الإلغاء خلالها.',
  ),
  (
    'الاشتراكات والاستخدام المجاني',
    'يمكنك استخدام OneSpace مجانًا لمدة 30 يومًا. ويحصل الأعضاء المؤسسون الذين تأكدت عضويتهم على عام كامل بدلًا منها. تبدأ المدة عند إنشاء حسابك. وإذا كان حسابك موجودًا قبل إتاحة الاشتراكات، فتبدأ من تاريخ إتاحتها.\n\nتجد تاريخ الانتهاء في «أنا» ← «الاشتراك». لا تُقصّر تغييرات العروض مدتك المجانية. لا تحتاج إلى بطاقة دفع، ولا تتحول المدة المجانية تلقائيًا إلى اشتراك مدفوع.',
  ),
  (
    'الاستفادة مع شريكك',
    'يشملك الاشتراك المدفوع أو عام العضوية التأسيسية أنت وشريكك المرتبط بحسابك. المدة المجانية العادية فردية. تظل عناصرك الخاصة لك وحدك. إذا ألغيتما الربط، يبقى الاشتراك أو العام المجاني لصاحبه، ويعود كل حساب إلى مدته المتبقية.',
  ),
  (
    'السعر والتجديد والإلغاء',
    'يبلغ سعر الاشتراك في الولايات المتحدة 3.99 دولار شهريًا أو 29.99 دولار سنويًا. تُدفع قيمة الاشتراك السنوي كاملةً مرة واحدة في السنة. يعرض Google Play أو App Store السعر في منطقتك والضرائب المطبقة وشروط التجديد قبل التأكيد. ويسري العرض الظاهر في المتجر.\n\nيبدأ الاشتراك المدفوع عند تأكيد الشراء فقط. ويتجدد تلقائيًا كل شهر أو سنة حتى تلغيه. لإيقاف التجديد، افتح «أنا» ← «الاشتراك» وأدِر اشتراكك في المتجر الذي حصّل الرسوم. ألغِه قبل الموعد المحدد هناك. عادةً يستمر استخدامك حتى نهاية المدة المدفوعة.\n\nحذف حسابك في OneSpace أو إزالة التطبيق لا يلغي اشتراك المتجر. ألغِ الاشتراك بشكل منفصل من Google Play أو App Store.\n\nلطلب استرداد المبلغ، راجع المتجر الذي حصّل الرسوم. تسري سياسة المتجر وحقوقك بموجب القانون المعمول به.',
  ),
  (
    'عند انتهاء المدة',
    'يمكنك الاستمرار في عرض عناصرك الحالية وتعديلها وإكمالها وحذفها وفق صلاحياتك. تحتاج إلى اشتراك أو مدة مجانية سارية لإنشاء عناصر جديدة أو رفع ملفات جديدة. لا يُحذف شيء لمجرد انتهاء المدة. يمكنك أيضًا تنزيل بيانات حسابك وطلب المساعدة وحذف حسابك. لا يشمل التنزيل الصور والملفات. وتظل قواعد الاحتفاظ المعتادة سارية.\n\nسجّل الدخول بحساب OneSpace نفسه وحساب المتجر الذي استخدمته للشراء. افتح «أنا» ← «الاشتراك» ← «استعادة المشتريات». إن لم يُستعد اشتراكك، تواصل مع الدعم قبل الشراء مرة أخرى.',
  ),
  (
    'الاستخدام المقبول',
    'لا تستخدم OneSpace للمضايقة أو التهديد أو التجسس على أحد، أو لحفظ مواد غير قانونية، أو لاختراق حسابات أخرى أو الخدمة. قد نوقف الحسابات المخالفة.',
  ),
  (
    'التغييرات على الخدمة',
    'نطوّر OneSpace باستمرار، لذا قد تتغير الميزات. احتفظ بنسخة من كل ما هو مهم، وأخبرنا بأي مشكلة.',
  ),
  (
    'الإنهاء',
    'يمكنك تنزيل بياناتك وحذف حسابك في أي وقت (أنا ← بياناتك وحسابك). قد ننهي الخدمة بإشعار عبر البريد.',
  ),
  (
    'المسؤولية',
    'يُقدَّم OneSpace «كما هو». وبالقدر الذي يسمح به القانون، لسنا مسؤولين عن الخسائر غير المباشرة أو عن تذكيرات أو إشعارات لم تصل.',
  ),
  (
    'الخصوصية',
    'طريقة تعاملنا مع البيانات موضحة في «عن التطبيق والخصوصية». تواصل معنا من التطبيق أو من شاشة الدخول لأي سؤال.',
  ),
];

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = OneSpacePhrases.arabic ? _termsAr : _termsEn;
    return Scaffold(
      appBar: AppBar(title: Text(tt('Terms of use'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          AccountCover(
            title: tt('Terms of use'),
            detail: tt('Version {}').replaceFirst('{}', termsVersion),
            emblem: const AccountGlyph(Icons.handshake_outlined),
          ),
          for (final (title, body) in items) ...[
            AccountSectionTitle(title),
            Text(
              body,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const SpaceIcon(Icons.privacy_tip_outlined),
            label: Text(tt('About and privacy')),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const AboutPrivacyScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One sentence with two independent links and a single consent control.
class TermsAgreement extends StatefulWidget {
  const TermsAgreement({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<TermsAgreement> createState() => _TermsAgreementState();
}

class _TermsAgreementState extends State<TermsAgreement> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => _open(const TermsScreen());
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => _open(const AboutPrivacyScreen());

  void _open(Widget page) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = OneSpacePhrases.arabic;
    final link = TextStyle(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
      fontWeight: FontWeight.w600,
    );
    final sentence = TextSpan(
      children: [
        TextSpan(
          text: ar
              ? 'عمري 18 عامًا أو أكثر وأوافق على '
              : 'I’m 18 or older and accept the ',
        ),
        TextSpan(
          text: ar ? 'الشروط' : 'Terms',
          style: link,
          recognizer: _terms,
        ),
        TextSpan(text: ar ? ' و' : ' and '),
        TextSpan(
          text: tt('Privacy summary'),
          style: link,
          recognizer: _privacy,
        ),
        const TextSpan(text: '.'),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: widget.value,
          semanticLabel: sentence.toPlainText(),
          onChanged: widget.onChanged == null
              ? null
              : (v) => widget.onChanged!(v ?? false),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text.rich(
              sentence,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shown once after signing in when this account has not accepted the
/// current terms (older accounts, or after the terms change).
class TermsGate extends StatefulWidget {
  const TermsGate({super.key, required this.child});
  final Widget child;
  @override
  State<TermsGate> createState() => _TermsGateState();
}

class _TermsGateState extends State<TermsGate> {
  static String? _acceptedFor;
  bool? accepted;
  bool agree = false;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    if (_acceptedFor == user.id) {
      setState(() => accepted = true);
      return;
    }
    try {
      final row = await db
          .from('profiles')
          .select('terms_version')
          .eq('id', user.id)
          .maybeSingle();
      var ok = row?['terms_version'] == termsVersion;
      // Agreed on the sign-up form before the email was confirmed.
      if (!ok && user.userMetadata?['terms_version'] == termsVersion) {
        await db.rpc('accept_terms', params: {'p_version': termsVersion});
        ok = true;
      }
      if (ok) _acceptedFor = user.id;
      if (mounted) setState(() => accepted = ok);
    } catch (_) {
      // Never lock someone out of their space over a network hiccup.
      if (mounted) setState(() => accepted = true);
    }
  }

  Future<void> _accept() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await Supabase.instance.client.rpc(
        'accept_terms',
        params: {'p_version': termsVersion},
      );
      _acceptedFor = Supabase.instance.client.auth.currentUser?.id;
      if (mounted) setState(() => accepted = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tt(
            'Could not save. Check your connection and try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accepted == true) return widget.child;
    if (accepted == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                AccountCover(
                  title: tt('Before you start'),
                  emblem: const AccountGlyph(
                    Icons.handshake_outlined,
                    inverted: true,
                  ),
                  detail: tt(
                    'Please read and accept the terms of use. They are short and written in plain language.',
                  ),
                ),
                const SizedBox(height: 16),
                TermsAgreement(
                  value: agree,
                  onChanged: saving ? null : (v) => setState(() => agree = v),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: agree && !saving ? _accept : null,
                  child: Text(tt('Accept and continue')),
                ),
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Supabase.instance.client.auth.signOut(),
                  child: Text(tt('Sign out')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
