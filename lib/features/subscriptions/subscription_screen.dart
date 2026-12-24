import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/space_design.dart';
import '../../theme/space_icon.dart';
import '../auth/terms.dart';
import '../profile/account_surfaces.dart';
import '../support/support_screens.dart';
import 'subscription_access.dart';

bool _arabic(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ar';

String _accessName(SubscriptionAccess access, bool ar) {
  if (access.blocked) return ar ? 'يلزم الاشتراك' : 'Subscription required';
  final status = access.status;
  return switch (status?.kind) {
    AccessKind.trial => switch (status?.trialDays) {
      null => ar ? 'الفترة المجانية' : 'Free trial',
      1 => ar ? 'يوم مجاني' : '1-day free trial',
      2 => ar ? 'يومان مجانًا' : '2-day free trial',
      final days =>
        ar
            ? (days <= 10 ? '$days أيام مجانًا' : '$days يومًا مجانًا')
            : '$days-day free trial',
    },
    AccessKind.founder => ar ? 'سنة المؤسسين المجانية' : 'Founder year',
    AccessKind.partner => ar ? 'مشمول مع شريكك' : 'Covered by your partner',
    AccessKind.active =>
      status?.plan == 'annual'
          ? (ar ? 'اشتراك سنوي' : 'Annual subscription')
          : (ar ? 'اشتراك شهري' : 'Monthly subscription'),
    _ => ar ? 'الاشتراك' : 'Subscription',
  };
}

String _endDate(BuildContext context, SubscriptionAccess access) {
  final ar = _arabic(context);
  final status = access.status!;
  final end = status.endsAt?.toLocal();
  if (end == null) return '';
  final intl = MaterialLocalizations.of(context);
  final date = intl.formatShortDate(end);
  final time = intl.formatTimeOfDay(
    TimeOfDay.fromDateTime(end),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final label = access.blocked
      ? (ar ? 'انتهى في' : 'Ended')
      : status.autoRenew && status.kind == AccessKind.active
      ? (ar ? 'يتجدد في' : 'Renews')
      : status.kind == AccessKind.partner
      ? (ar ? 'التغطية حتى' : 'Covered through')
      : (ar ? 'ينتهي في' : 'Ends');
  return '$label $date · $time';
}

class SubscriptionTile extends StatelessWidget {
  const SubscriptionTile({super.key});

  @override
  Widget build(BuildContext context) {
    final access = SubscriptionScope.watch(context);
    if (access == null || !access.enabled) return const SizedBox.shrink();
    final ar = _arabic(context);
    return Column(
      children: [
        ListTile(
          key: const Key('openSubscription'),
          leading: const AccountGlyph(Icons.payments_outlined),
          title: Text(
            ar ? 'الاشتراك' : 'Subscription',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          contentPadding: const EdgeInsetsDirectional.fromSTEB(15, 5, 12, 5),
          subtitle: Text(_accessName(access, ar)),
          trailing: const SpaceIcon(Icons.chevron_right_rounded, size: 21),
          onTap: () => SubscriptionScope.open(context),
        ),
        const Divider(height: 1, indent: 71, endIndent: 18),
      ],
    );
  }
}

/// One small persistent notice while creation is locked or the free period
/// is about to end. It never covers an item, a notification, or the dock.
class SubscriptionNotice extends StatelessWidget {
  const SubscriptionNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final access = SubscriptionScope.watch(context);
    if (access == null || (!access.blocked && !access.endingSoon)) {
      return const SizedBox.shrink();
    }
    final ar = _arabic(context);
    final d = SpaceDesign.of(context);
    final text = access.blocked
        ? (ar ? 'اشترك لإضافة عناصر جديدة' : 'Subscribe to create new items')
        : '${_accessName(access, ar)} · ${_endDate(context, access)}';
    return Material(
      color: Color.alphaBlend(d.tint('amber'), d.nav),
      child: InkWell(
        onTap: () => SubscriptionScope.open(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                SpaceIcon(Icons.event_outlined, color: d.amber, size: 21),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(color: d.ink, fontWeight: FontWeight.w600),
                  ),
                ),
                SpaceIcon(Icons.chevron_right_rounded, color: d.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  String? _feedback;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    final access = SubscriptionScope.read(context)!;
    await access.refresh();
    if (mounted && !access.failed) await access.store?.load();
  }

  Future<void> _act(SubscriptionAccess access, String action) async {
    if (_working || access.busy || !access.enabled) return;
    final previous = access.status!;
    setState(() {
      _working = true;
      _feedback = null;
    });
    try {
      if (access.testing) {
        await access.simulate(action);
        if (!mounted || access.failed) return;
        if (action == 'restore') {
          _feedback = access.status?.kind == AccessKind.active
              ? 'restored'
              : 'none';
        }
      } else {
        final store = access.store;
        if (store == null) return;
        switch (action) {
          case 'restore':
            await store.restore();
          case 'manage':
            await store.manage(previous.store);
          case 'annual':
          case 'monthly':
            if (access.blocked &&
                !access.failed &&
                store.price(action) != null) {
              await store.buy(action);
            }
        }
      }
    } catch (_) {
      _feedback = 'error';
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = SubscriptionScope.watch(context)!;
    final ar = _arabic(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'الاشتراك' : 'Subscription'),
        actions: [
          IconButton(
            onPressed: access.busy || _working ? null : _refresh,
            icon: const SpaceIcon(Icons.refresh),
            tooltip: ar ? 'تحديث الاشتراك' : 'Refresh subscription',
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: !access.enabled
                ? Center(
                    child: Text(
                      ar
                          ? 'الاشتراكات غير متاحة حاليًا.'
                          : 'Subscriptions are currently unavailable.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListenableBuilder(
                    listenable: access.store ?? access,
                    builder: (context, _) => _content(context, access, ar),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, SubscriptionAccess access, bool ar) {
    final d = SpaceDesign.of(context);
    final theme = Theme.of(context);
    final status = access.status;
    if (status == null) return const SizedBox.shrink();
    final store = access.store;
    final busy = access.busy || _working || store?.busy == true;
    final preview = access.testing;
    final active = !access.blocked && status.kind == AccessKind.active;
    final partner = !access.blocked && status.kind == AccessKind.partner;
    final storeName = status.store == 'apple' ? 'App Store' : 'Google Play';
    final period = _endDate(context, access);
    final detail = switch (access.blocked ? AccessKind.expired : status.kind) {
      AccessKind.founder =>
        ar
            ? 'بصفتك عضوًا مؤسسًا، تحصل على سنة كاملة مجانًا تشمل شريكك المرتبط بحسابك. لن تُخصم أي رسوم تلقائيًا.'
            : 'Your Founder membership includes one free year for you and your linked partner. No automatic charge.',
      AccessKind.trial =>
        ar
            ? 'جميع المزايا متاحة لك مجانًا حتى نهاية الفترة. لن تُخصم أي رسوم تلقائيًا.'
            : 'Use every feature free until your trial ends. You won’t be charged automatically.',
      AccessKind.partner =>
        ar
            ? 'يشملك وصول شريكك ما دامت المساحتان مرتبطتين والتغطية سارية. تبقى بياناتك الخاصة لك وحدك.'
            : 'You’re covered while you’re linked and your partner’s access lasts. Your private items stay private.',
      AccessKind.active =>
        status.autoRenew
            ? (ar
                  ? 'التجديد التلقائي مفعّل. يشمل اشتراكك شريكك المرتبط بحسابك.'
                  : 'Auto-renewal is on. Your linked partner is included.')
            : (ar
                  ? 'التجديد التلقائي متوقف. يستمر وصولك حتى نهاية الفترة المدفوعة.'
                  : 'Auto-renewal is off. You have access until the paid period ends.'),
      AccessKind.expired =>
        ar
            ? 'يمكنك الاطلاع على عناصرك الحالية وتعديلها وتصدير بياناتك. اشترك لإضافة عناصر جديدة.'
            : 'You can still view and edit existing items and export your data. Subscribe to create new items.',
      AccessKind.disabled => '',
    };
    String? price(String plan) =>
        preview ? status.previewPrice(plan) : store?.price(plan);
    // During free or partner access nothing can be bought yet. If the store
    // offers no plans, say nothing instead of showing an error about them.
    final covered = !access.blocked && status.kind != AccessKind.active;
    final noPlans =
        covered && price('monthly') == null && price('annual') == null;
    final hideStoreError = covered && store?.error == 'Plans unavailable';
    void show(Widget page) =>
        Navigator.of(context)
            .push<void>(MaterialPageRoute<void>(builder: (_) => page));
    Widget button(String action, String text) => OutlinedButton(
      onPressed: busy ? null : () => _act(access, action),
      child: Text(text, textAlign: TextAlign.center),
    );

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 18, 36),
        children: [
          if (preview)
            AccountNotice(
              ar
                  ? 'اختبار فقط · لا توجد مدفوعات حقيقية'
                  : 'QA only · No real payments',
              icon: Icons.science_outlined,
            ),
          AccountCover(
            title: _accessName(access, ar),
            detail: detail,
            footer: period.isEmpty
                ? null
                : Text(
                    period,
                    style: theme.textTheme.titleSmall?.copyWith(color: d.link),
                  ),
            emblem: AccountGlyph(
              status.kind == AccessKind.founder
                  ? Icons.card_giftcard_outlined
                  : Icons.event_outlined,
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (access.failed)
            AccountNotice(
              ar ? 'تعذّر تحديث حالة الاشتراك. تحقق من الاتصال وأعد المحاولة.' : 'Unable to refresh your subscription. Check your connection and retry.',
              error: true,
            ),
          if ((store?.error != null && !hideStoreError) || _feedback == 'error')
            AccountNotice(
              switch (store?.error) {
                'Purchase pending' =>
                  ar
                      ? 'المعاملة قيد المعالجة. انتظر تأكيد المتجر قبل إعادة المحاولة.'
                      : 'Payment is pending. Wait for the store to confirm it before retrying.',
                'No purchases found' =>
                  ar
                      ? 'لم يعثر المتجر على اشتراكات لاستعادتها.'
                      : 'The store found no subscriptions to restore.',
                'Unable to verify purchase' =>
                  ar
                      ? 'تعذّر التحقق من العملية. استعد مشترياتك من حساب المتجر الأصلي.'
                      : 'Purchase not verified. Restore purchases using the original store account.',
                _ =>
                  ar
                      ? 'تعذّر إكمال طلبك في المتجر. تحقق من حسابك في المتجر وأعد المحاولة.'
                      : 'Couldn’t complete the store request. Check your store account and retry.',
              },
              error:
                  store?.error != 'Purchase pending' &&
                  store?.error != 'No purchases found',
            ),
          if (_feedback == 'none' || _feedback == 'restored')
            AccountNotice(
              _feedback == 'restored'
                  ? (ar
                        ? 'تمت استعادة الاشتراك التجريبي.'
                        : 'Test purchase restored.')
                  : (ar
                        ? 'لا توجد مشتريات سابقة لاستعادتها.'
                        : 'No earlier purchase to restore.'),
            ),
          if (active) ...[
            if (preview && status.autoRenew)
              button(
                'cancel',
                ar ? 'إيقاف التجديد التجريبي' : 'Turn off test renewal',
              ),
            if (!preview)
              button(
                'manage',
                ar ? 'إدارة الاشتراك في $storeName' : 'Manage in $storeName',
              ),
          ] else if (!partner) ...[
            AccountSectionTitle(ar ? 'خطط الاشتراك' : 'Subscription plans'),
            Text(
              ar
                  ? 'وصول كامل لك ولشريكك إن اخترت ربط حسابيكما. تظل عناصر كل منكما الخاصة منفصلة.'
                  : 'Full access for you and a partner if you link accounts. Your private items stay separate.',
            ),
            const SizedBox(height: 14),
            for (final plan
                in noPlans
                    ? const <String>[]
                    : const ['monthly', 'annual']) ...[
              _Plan(
                annual: plan == 'annual',
                price: price(plan),
                preview: preview,
                onSubscribe:
                    access.blocked &&
                        !access.failed &&
                        price(plan) != null &&
                        !busy
                    ? () => _act(access, plan)
                    : null,
                purchasable: access.blocked,
              ),
              const SizedBox(height: 10),
            ],
            Text(
              access.blocked
                  ? (ar
                        ? 'تُدفع الخطة السنوية كاملة عند الشراء. تتجدد الخطة شهريًا أو سنويًا حتى تلغيها من اشتراكات المتجر. تبقى المزايا متاحة حتى نهاية الفترة المدفوعة.'
                        : 'Annual plans are billed in full. Plans renew monthly or yearly until you cancel in your store subscriptions. Access continues until the paid period ends.')
                  : (ar
                        ? 'يمكنك الاشتراك عند انتهاء الفترة المجانية. لن يبدأ أي اشتراك دون موافقتك.'
                        : 'You can subscribe when free access ends. No plan starts without your approval.'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: d.sub,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (!noPlans)
            button('restore', ar ? 'استعادة المشتريات' : 'Restore purchases'),
          if (preview) ...[
            const SizedBox(height: 16),
            AccountPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ar ? 'اختبار حالات الاشتراك' : 'Test subscription states',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ar
                        ? 'تخص هذه المحاكاة حساب الاختبار. أعد ضبطها للرجوع إلى استحقاقك الأصلي.'
                        : 'These scenarios use your QA account. Reset to return to your original access.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final entry in {
                        'trial': ar ? 'فترة مجانية' : 'Trial',
                        'founder': ar ? 'سنة المؤسسين' : 'Founder year',
                        'expire': ar ? 'انتهاء الوصول' : 'Expire access',
                        'monthly': ar ? 'شهري' : 'Monthly',
                        'annual': ar ? 'سنوي' : 'Annual',
                      }.entries)
                        ActionChip(
                          key: ValueKey('qa-${entry.key}'),
                          label: Text(
                            entry.value,
                            style: theme.textTheme.labelLarge,
                          ),
                          onPressed: busy
                              ? null
                              : () => _act(access, entry.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  button(
                    'reset',
                    ar ? 'إعادة ضبط المحاكاة' : 'Reset simulation',
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                onPressed: () => show(const TermsScreen()),
                child: Text(ar ? 'شروط الاستخدام' : 'Terms of use'),
              ),
              TextButton(
                onPressed: () => show(const AboutPrivacyScreen()),
                child: Text(ar ? 'الخصوصية' : 'Privacy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan({
    required this.annual,
    required this.price,
    required this.preview,
    required this.onSubscribe,
    required this.purchasable,
  });
  final bool annual, preview, purchasable;
  final String? price;
  final VoidCallback? onSubscribe;

  @override
  Widget build(BuildContext context) {
    final ar = _arabic(context);
    final theme = Theme.of(context);
    final d = SpaceDesign.of(context);
    final label = annual ? (ar ? 'سنوي' : 'Annual') : (ar ? 'شهري' : 'Monthly');
    final action = preview
        ? (ar ? 'محاكاة الاشتراك' : 'Simulate purchase')
        : (ar ? 'اشتراك' : 'Subscribe');
    final amount = price;
    return AccountPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(label, style: theme.textTheme.titleMedium),
              Text(
                amount ?? (ar ? 'السعر غير متاح' : 'Price unavailable'),
                style: amount == null
                    ? theme.textTheme.bodyMedium
                    : d.title(23),
                textDirection: preview && amount != null
                    ? TextDirection.ltr
                    : null,
              ),
            ],
          ),
          if (purchasable && amount != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              key: Key(annual ? 'subscribeAnnual' : 'subscribeMonthly'),
              onPressed: onSubscribe,
              child: Text('$action · $label', textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }
}
