import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/form_kit.dart' show SpacePeople;
import '../../core/preferred_currency.dart';
import 'fin_budget.dart';
import 'fin_cards.dart';
import 'fin_fx.dart';
import 'fin_together.dart' show openShares;
import 'fin_money.dart';
import 'fin_plan.dart';

/// OneSpace Finances (28 Nov 2026): reading and writing the owner's finance
/// records (tables fin_*, database 0325–0327). All money crosses the wire as
/// text (`amount::text`), never as a floating-point number.
///
/// Every record belongs to its creator and lives in their personal storage
/// (private_space_id = the person's id, A3/A5). Nothing is shared in
/// iteration 1, so this file only ever reads the signed-in person's own rows.

/// Starter categories, shown in the app language. Saved as fin_categories
/// rows (built_in_key) the first time one is used. Owner feedback (28 Nov
/// 2026, D140): bills and installment plans offer their own lists.
const finBillCategories = <String, String>{
  'housing': 'Housing and rent',
  'utilities': 'Utilities',
  'phone_internet': 'Phone and internet',
  'insurance': 'Insurance',
  'transport': 'Car and transport',
  'subscriptions': 'Subscriptions',
  'education': 'Education',
  'health': 'Health',
  'family': 'Family and support',
  'other': 'Other',
};

const finInstallmentCategories = <String, String>{
  'car_loan': 'Car',
  'phone_device': 'Phone and electronics',
  'furniture_home': 'Furniture and home',
  'personal_loan': 'Personal loan',
  'mortgage': 'Mortgage and property',
  'education_loan': 'Studies',
  'medical_plan': 'Medical',
  'travel_plan': 'Travel',
  'other_plan': 'Other plan',
};

/// Every starter category (for names of saved ones); 'loans' was offered in
/// iteration 1 and stays readable.
const finBuiltInCategories = <String, String>{
  ...finBillCategories,
  ...finInstallmentCategories,
  'loans': 'Loans and financing',
};

/// The kinds of income (D140), stored in fin_items.income_type (0335).
const finIncomeTypes = <String, String>{
  'salary': 'Salary',
  'freelance': 'Freelance or self-employed',
  'business': 'Business',
  'rental': 'Rent from a property',
  'pension': 'Pension',
  'benefits': 'Benefits or allowance',
  'support': 'Support from family',
  'investment': 'Investments',
  'other': 'Other income',
};

class FinCategory {
  const FinCategory(this.id, this.name, this.builtInKey);
  final String id, name;
  final String? builtInKey;
  /// English name to pass to tt(): built-in ones are translated, custom ones stay as typed.
  String get label => builtInKey != null ? (finBuiltInCategories[builtInKey] ?? name) : name;
}

class FinProvider {
  const FinProvider(this.id, this.name);
  final String id, name;
}

/// One bill or installment plan as stored, with its calculation model.
class FinItem {
  FinItem(this.row) : plan = obligationFromRow(row);
  final Map<String, dynamic> row;
  final Obligation plan;
  String get id => plan.id;
  String get title => plan.title;
  bool get isBill => plan.kind == ObligationKind.bill;
  bool get isIncome => plan.kind == ObligationKind.income;
  bool get isInstallment => plan.kind == ObligationKind.installment;
  String? get providerId => row['provider_id']?.toString();
  String? get categoryId => row['category_id']?.toString();
  String get notes => (row['notes'] ?? '').toString();
  String? get paymentLink => row['payment_link']?.toString();
  bool get remindersOn => row['reminders_on'] != false;
  int get reminderDaysBefore => (row['reminder_days_before'] as num?)?.toInt() ?? 2;
  bool get archived => row['archived_at'] != null;
  bool get paused => plan.pausedOn != null;

  /// A14: support to someone else, planned like a recurring bill.
  String? get supportTo => row['support_to']?.toString();
  bool get supportPartner => row['support_partner'] == true;

  /// Income that is support from the partner (the couple view counts it once).
  bool get fromPartnerSupport => row['from_partner_support'] == true;

  /// Income details (D140): the kind of income, who pays it, the account it lands in.
  String? get incomeType => row['income_type']?.toString();
  String? get payer => row['payer']?.toString();
  String? get intoAccountId => row['into_account_id']?.toString();
}

/// An optional account or wallet (A16).
class FinAccount {
  const FinAccount(this.id, this.name, this.currency, this.kind, {this.balance, this.balanceOn});
  final String id, name, currency, kind;

  /// The balance as last checked by the owner (gap 6), with its date.
  final Amount? balance;
  final Day? balanceOn;
}

/// A savings goal I can see: mine, or my partner's shared with me (A6).
class FinGoal {
  FinGoal(this.row);
  final Map<String, dynamic> row;
  String get id => row['id'].toString();
  String get title => row['title'].toString();
  String get currency => row['currency'].toString();
  String get ownerId => row['created_by'].toString();
  Amount get target => Amount.fromDb(row['target_amount']) ?? Amount.zero;
  Day? get targetOn => Day.tryParse(row['target_on']);
  bool get shared => row['shared_with_partner'] == true;
  bool get archived => row['archived_at'] != null;
}

/// A card's details (stored on its fin_items row).
extension FinCardItem on FinItem {
  bool get isCard => plan.kind == ObligationKind.card;
  Amount? get creditLimit => Amount.fromDb(row['credit_limit']);
  int? get statementDay => (row['statement_day'] as num?)?.toInt();
  Amount? get minPercent => Amount.fromDb(row['min_percent']);
  Amount? get minAmount => Amount.fromDb(row['min_amount']);
}

/// A recorded transfer (A14). Insert-only; a reversal cancels one.
class FinTransfer {
  FinTransfer(this.row);
  final Map<String, dynamic> row;
  String get id => row['id'].toString();
  TransferKind get kind => row['kind'] == 'support' ? TransferKind.support : TransferKind.own;
  Day get on => Day.parse(row['on_date'].toString());
  String get fromCurrency => row['from_currency'].toString();
  Amount get fromAmount => Amount.fromDb(row['from_amount']) ?? Amount.zero;
  String? get toCurrency => row['to_currency']?.toString();
  Amount? get toAmount => Amount.fromDb(row['to_amount']);
  String? get feeCurrency => row['fee_currency']?.toString();
  Amount? get fee => Amount.fromDb(row['fee_amount']);
  String? get recipient => row['recipient']?.toString();
  String? get fromAccountId => row['from_account_id']?.toString();
  String? get toAccountId => row['to_account_id']?.toString();
  String? get reversesId => row['reverses_id']?.toString();
  String get note => (row['note'] ?? '').toString();
}

/// One of my items shared with my partner (owner side).
class MyShare {
  MyShare(this.row);
  final Map<String, dynamic> row;
  String get id => row['id'].toString();
  String get itemId => row['item_id'].toString();
  String get granteeId => row['grantee_id'].toString();
  bool get accepted => row['accepted_at'] != null;
  bool get pending => row['accepted_at'] == null && row['revoked_at'] == null;
  ShareRule get rule => ShareRule(role: shareRoleFromKey(row['share_role']?.toString()),
    amount: Amount.fromDb(row['share_amount']), percent: Amount.fromDb(row['share_percent']));
}

/// An item my partner shared with me (partner side, from fin_shared_with_me()).
class SharedWithMe {
  SharedWithMe(Map<String, dynamic> j)
      : permission = (j['permission'] as Map).cast<String, dynamic>(),
        item = j['item'] is Map ? FinItem((j['item'] as Map).cast<String, dynamic>()) : null,
        ownerRecords = [
          for (final p in (j['payments'] as List? ?? const []).cast<Map>())
            Confirmation(id: 'owner-${p['occurrence_no']}-${p['status']}', number: (p['occurrence_no'] as num).toInt(),
              due: Day.parse(p['due_on'].toString()), expected: Amount.fromDb(p['expected_amount']) ?? Amount.zero,
              kind: confirmKindFromKey(p['status']?.toString()), actual: Amount.fromDb(p['actual_amount'])),
        ];
  final Map<String, dynamic> permission;

  /// Null while pending, after it ended, or once we are no longer partners.
  final FinItem? item;
  final List<Confirmation> ownerRecords;
  String get id => permission['id'].toString();
  String get title => (permission['title_snapshot'] ?? item?.title ?? '').toString();
  String get currency => (permission['currency_snapshot'] ?? item?.plan.currency ?? 'USD').toString();
  bool get accepted => permission['accepted_at'] != null;
  bool get revoked => permission['revoked_at'] != null;
  bool get pending => !accepted && !revoked;
  bool get active => accepted && !revoked && item != null;
  Day get sharedFrom => Day.fromDateTime(DateTime.parse(permission['created_at'].toString()).toLocal());
  ShareRule get rule => ShareRule(role: shareRoleFromKey(permission['share_role']?.toString()),
    amount: Amount.fromDb(permission['share_amount']), percent: Amount.fromDb(permission['share_percent']));
}

Obligation obligationFromRow(Map<String, dynamic> r) => Obligation(
      id: r['id'].toString(),
      kind: switch (r['kind']) { 'installment' => ObligationKind.installment, 'income' => ObligationKind.income, 'card' => ObligationKind.card, _ => ObligationKind.bill },
      title: (r['title'] ?? '').toString(),
      currency: (r['currency'] ?? 'USD').toString(),
      amount: Amount.fromDb(r['amount']) ?? Amount.zero,
      firstDue: Day.parse(r['first_due_on'].toString()),
      frequency: frequencyFromKey(r['frequency']?.toString()),
      intervalMonths: (r['interval_months'] as num?)?.toInt() ?? 1,
      dueDay: (r['due_day'] as num?)?.toInt(),
      secondDueDay: (r['second_due_day'] as num?)?.toInt(),
      amountKind: amountKindFromKey(r['amount_kind']?.toString()),
      changeKind: changeKindFromKey(r['change_kind']?.toString()),
      changeAmount: Amount.fromDb(r['change_amount']),
      changePercent: Percent.fromDb(r['change_percent']),
      changeEveryMonths: (r['change_every_months'] as num?)?.toInt() ?? 12,
      balloon: Amount.fromDb(r['balloon_amount']),
      endKind: endKindFromKey(r['end_kind']?.toString()),
      endOn: Day.tryParse(r['end_on']),
      paymentCount: (r['payment_count'] as num?)?.toInt(),
      paidBeforeCount: (r['paid_before_count'] as num?)?.toInt() ?? 0,
      autoPaid: r['auto_paid'] == true,
      pausedOn: Day.tryParse(r['paused_on']),
      providerId: r['provider_id']?.toString(),
      category: r['category_id']?.toString(),
    );

/// Everything the Finances tab shows, loaded at once.
class FinSnapshot {
  FinSnapshot({required this.items, required this.records, required this.providers,
    required this.categories, required this.today, this.budgets = const [], this.alerts = const {},
    this.spendingTotals = const [], this.reserves = const [], this.monthEndPrompt = false,
    this.fx, this.home = 'USD', this.partnerId, this.partnerName, this.partnerCurrency, this.accounts = const {},
    this.transfers = const [], this.myShares = const [], this.sharedWithMe = const [], this.shareRecords = const {},
    this.showAmounts = false, this.biometricLock = false,
    this.statements = const {}, this.cardPayments = const {}, this.goals = const [], this.contributions = const [],
    this.partnerShareRecords = const {}, this.history, this.me});
  final List<FinItem> items;
  final Map<String, List<Confirmation>> records;
  final Map<String, FinProvider> providers;
  final Map<String, FinCategory> categories;
  final Day today;
  final List<Budget> budgets;

  /// Alert levels already sent, by budget key and month ('key|2026-03-01').
  final Map<String, Set<int>> alerts;
  final List<SpendingTotal> spendingTotals;
  final List<Reserve> reserves;
  final bool monthEndPrompt;

  /// Iteration 3: the latest daily rates (null until the first day is stored).
  final FxRates? fx;

  /// My own currency (Settings › Language and currency): shown largest (A13).
  final String home;
  final String? partnerId, partnerName, partnerCurrency;
  final Map<String, FinAccount> accounts;
  final List<FinTransfer> transfers;

  /// My items shared with my partner (open ones only).
  final List<MyShare> myShares;
  final List<SharedWithMe> sharedWithMe;

  /// My own share payments, by permission id.
  final Map<String, List<Confirmation>> shareRecords;
  final bool showAmounts, biometricLock;

  /// Iteration 4: card statements and card payments, by card item id.
  final Map<String, List<CardStatement>> statements;
  final Map<String, List<CardPayment>> cardPayments;
  final List<FinGoal> goals;

  /// Every contribution I can see: mine (also to goals I no longer see) and
  /// my partner's to goals shared between us.
  final List<GoalContribution> contributions;

  /// Gap 2: my partner's own share payments on my shared items, by permission.
  final Map<String, List<Confirmation>> partnerShareRecords;

  /// Gap 4: rates of past days (and the latest as fallback).
  final FxHistory? history;
  final String? me;

  List<FinItem> get cards => active.where((i) => i.plan.kind == ObligationKind.card).toList();

  List<StatementState> statementsOf(String cardId) =>
      statementStates(statements[cardId] ?? const [], cardPayments[cardId] ?? const [], today);

  /// The newest statement still waiting for at least the minimum.
  StatementState? openStatementOf(String cardId) => statementsOf(cardId)
      .where((s) => s.status == CardStatus.belowMinimum || s.status == CardStatus.overdue)
      .firstOrNull;

  /// The active split or joint share of one of my items: accepted, not
  /// revoked, and with my current partner. After a separation there is none,
  /// so my forecast goes back to the whole amount (A5).
  MyShare? activeShareOf(String itemId) => myShares
      .where((m) => m.itemId == itemId && m.accepted && m.granteeId == partnerId)
      .firstOrNull;
  MyShare? openShareOf(String itemId) => myShares.where((m) => m.itemId == itemId).firstOrNull;
  ShareRule? activeRuleOf(String itemId) {
    final r = activeShareOf(itemId)?.rule;
    return r != null && r.paysPart ? r : null;
  }

  /// Transfers that were not cancelled by a reversal.
  List<FinTransfer> get liveTransfers {
    final reversed = {for (final t in transfers) if (t.reversesId != null) t.reversesId};
    return [for (final t in transfers) if (t.reversesId == null && !reversed.contains(t.id)) t];
  }

  List<Confirmation> recordsOf(String itemId) => records[itemId] ?? const [];
  List<FinItem> get active => items.where((i) => !i.archived).toList();
  List<FinItem> get bills => active.where((i) => i.isBill).toList();
  List<FinItem> get installments => active.where((i) => i.isInstallment).toList();
  List<FinItem> get incomes => active.where((i) => i.isIncome).toList();

  /// Bills and installment plans: everything that is paid out.
  List<FinItem> get payables => active.where((i) => !i.isIncome && i.plan.kind != ObligationKind.card).toList();

  List<(Obligation, List<Confirmation>)> pairs(List<FinItem> list) => [for (final i in list) (i.plan, recordsOf(i.id))];
  List<FinItem> get archived => items.where((i) => i.archived).toList();

  void _remember() => FinRepo._showAmounts = showAmounts;
  FinItem? item(String id) => items.where((i) => i.id == id).firstOrNull;
}

class FinRepo {
  FinRepo._();
  static SupabaseClient get _db => Supabase.instance.client;
  static String? get me => _db.auth.currentUser?.id;

  static const itemColumns = 'id,kind,title,notes,category_id,provider_id,currency,amount::text,'
      'support_to,support_partner,from_partner_support,income_type,payer,into_account_id,credit_limit::text,statement_day,min_percent::text,min_amount::text,'
      'amount_kind,first_due_on,frequency,interval_months,due_day,second_due_day,change_kind,'
      'change_amount::text,change_percent::text,change_every_months,balloon_amount::text,end_kind,'
      'end_on,payment_count,paid_before_count,auto_paid,reminder_days_before,reminders_on,'
      'payment_link,paused_on,archived_at,created_at';
  static const paymentColumns = 'id,item_id,occurrence_no,due_on,currency,expected_amount::text,'
      'status,actual_amount::text,paid_on,combined_id,note,created_at';

  static Day today() => Day.fromDateTime(DateTime.now());

  static const _page = 1000;

  /// Goal names as kept on my contributions (for goals I can no longer see).
  static final Map<String, String> _goalTitles = {};
  static String goalTitle(String goalId) => _goalTitles[goalId] ?? '';

  /// A19: the owner's choice to show amounts in notifications (off by default),
  /// remembered from the last load for reminder texts.
  static bool _showAmounts = false;

  /// Every row of a query, [_page] rows at a time.
  static Future<List<Map<String, dynamic>>> _all(Future<List<Map<String, dynamic>>> Function(int from, int to) page) async {
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += _page) {
      final rows = await page(from, from + _page - 1);
      out.addAll(rows);
      if (rows.length < _page) return out;
    }
  }

  /// D148 (speed): the last snapshot, kept for a minute so tab switches,
  /// coming back from a screen, the Today tile and opening an item do not each
  /// download all of Finances again (each download is a round trip to Seoul).
  /// Every save still loads fresh data, and so does pull-to-refresh.
  static FinSnapshot? _last;
  static DateTime? _lastAt;
  static String? _lastUser;

  /// The last snapshot if it is at most [maxAge] old and belongs to this account.
  static FinSnapshot? get cached {
    final at = _lastAt;
    if (_last == null || at == null || _lastUser != me) return null;
    return _last;
  }

  /// [cached] when it is recent enough, otherwise a fresh [load].
  static Future<FinSnapshot> recent({Duration maxAge = const Duration(seconds: 60)}) async {
    final at = _lastAt;
    final c = cached;
    if (c != null && at != null && DateTime.now().difference(at) <= maxAge) return c;
    return load();
  }

  /// Forget the kept snapshot (sign-out).
  static void forget() { _last = null; _lastAt = null; _lastUser = null; }

  static Future<FinSnapshot> load() async {
    final snapshot = await _loadFresh();
    _last = snapshot; _lastAt = DateTime.now(); _lastUser = snapshot.me;
    return snapshot;
  }

  static Future<FinSnapshot> _loadFresh() async {
    final uid = me;
    if (uid == null) throw StateError('Not signed in');
    // D145 (speed): everything comes in one call (fin_snapshot, 0339) instead of
    // 23 requests (about 0.45 s each from Riyadh to the QA server). A backend
    // without that function yet gets the separate requests below.
    Map<String, dynamic>? snap;
    List<dynamic>? results;
    try {
      final r = await Future.wait<dynamic>([_db.rpc('fin_snapshot'), PreferredCurrency.load()]);
      snap = (r[0] as Map).cast<String, dynamic>();
      // D148: the partner comes with the snapshot (0343), saving the member and
      // profile look-ups; an older server without partner_name still uses them.
      final SpacePeople? people = snap.containsKey('partner_name')
          ? SpacePeople(me: uid, partnerId: snap['partner_id']?.toString(),
              partnerName: (snap['partner_name']?.toString().trim().isNotEmpty ?? false)
                  ? snap['partner_name'].toString().trim() : 'Partner')
          : await SpacePeople.load();
      List<dynamic> list(String k) => (snap![k] as List?) ?? const [];
      results = [
        list('items'), list('payments'), list('corrections'), list('providers'), list('categories'), list('budgets'),
        list('alerts'), list('totals'), list('reserves'), list('settings'), list('fx'), list('accounts'),
        list('transfers'), list('my_shares'), snap['shared_with_me'] ?? const [], list('share_payments'),
        r[1], people, list('statements'), list('card_payments'), list('goals'), list('contributions'),
        list('share_corrections'),
      ];
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202' && e.code != '42883') rethrow; // only "function not found" falls back
      snap = null;
    }
    results ??= await Future.wait<dynamic>([
      _db.from('fin_items').select(itemColumns).eq('created_by', uid).order('created_at'),
      // Hardening: the server returns at most 1,000 rows per request, so the
      // tables that grow with every payment are read page by page.
      _all((a, b) => _db.from('fin_payments').select(paymentColumns).eq('created_by', uid)
          .order('created_at').order('id').range(a, b)),
      _all((a, b) => _db.from('fin_payment_corrections').select('id,payment_id,status,actual_amount::text,reason,created_at')
          .eq('created_by', uid).order('created_at').order('id').range(a, b)),
      _db.from('fin_providers').select('id,name').eq('created_by', uid).filter('archived_at', 'is', null).order('name'),
      _db.from('fin_categories').select('id,name,built_in_key').eq('created_by', uid).filter('archived_at', 'is', null),
      _db.from('fin_budgets').select('id,scope,category_id,item_id,currency,amount::text')
          .eq('created_by', uid).filter('archived_at', 'is', null),
      _db.from('fin_budget_alerts').select('budget_key,month,level').eq('created_by', uid),
      _all((a, b) => _db.from('fin_spending_totals').select('category_id,month,currency,amount::text,created_at')
          .eq('created_by', uid).order('created_at').order('id').range(a, b)),
      _db.from('fin_reserves').select('id,title,currency,target_amount::text,per_pay_amount::text,start_on,needed_on,'
          'source_item_id,for_item_id').eq('created_by', uid).filter('archived_at', 'is', null).order('created_at'),
      _db.from('fin_settings').select('month_end_prompt,amounts_on_lock_screen,biometric_lock').eq('owner_id', uid),
      _db.from('fin_fx_rates').select('day,rates').order('day', ascending: false).limit(1),
      _db.from('fin_accounts').select('id,name,currency,kind,balance::text,balance_on').eq('created_by', uid).filter('archived_at', 'is', null).order('name'),
      _all((a, b) => _db.from('fin_transfers').select('id,kind,on_date,from_account_id,to_account_id,from_currency,'
          'from_amount::text,to_currency,to_amount::text,fee_currency,fee_amount::text,recipient,support_item_id,reverses_id,note,created_at')
          .eq('created_by', uid).order('on_date', ascending: false).order('id').range(a, b)),
      _db.from('fin_item_permissions').select('id,item_id,grantee_id,share_role,share_amount::text,share_percent::text,'
          'accepted_at,revoked_at,created_at').eq('owner_id', uid).filter('revoked_at', 'is', null),
      _db.rpc('fin_shared_with_me'),
      _all((a, b) => _db.from('fin_share_payments').select('id,permission_id,occurrence_no,due_on,expected_amount::text,'
          'status,actual_amount::text').eq('created_by', uid).order('created_at').order('id').range(a, b)),
      PreferredCurrency.load(),
      SpacePeople.load(),
      _all((a, b) => _db.from('fin_card_statements').select('id,item_id,statement_on,due_on,balance::text,minimum_due::text,'
          'charges::text,reverses_id').eq('created_by', uid).order('statement_on').order('id').range(a, b)),
      _all((a, b) => _db.from('fin_card_payments').select('id,statement_id,item_id,paid_on,amount::text,to_charges::text,reverses_id')
          .eq('created_by', uid).order('paid_on').order('id').range(a, b)),
      _db.from('fin_goals').select('id,created_by,title,currency,target_amount::text,target_on,shared_with_partner,archived_at')
          .order('created_at'),
      _all((a, b) => _db.from('fin_goal_contributions').select('id,goal_id,created_by,goal_title_snapshot,currency,amount::text,on_date,reverses_id')
          .order('created_at').order('id').range(a, b)),
      _all((a, b) => _db.from('fin_share_corrections').select('share_payment_id,created_by,status,actual_amount::text,reason,created_at')
          .order('created_at').order('id').range(a, b)),
    ]);
    final alerts = <String, Set<int>>{};
    for (final r in (results[6] as List).cast<Map<String, dynamic>>()) {
      alerts.putIfAbsent('${r['budget_key']}|${r['month']}', () => <int>{}).add((r['level'] as num).toInt());
    }
    final settings = (results[9] as List).cast<Map<String, dynamic>>();
    final fxRows = (results[10] as List).cast<Map<String, dynamic>>();
    final people = results[17] as SpacePeople?;
    final partnerId = people?.partnerId;
    String? partnerCurrency = snap?['partner_currency']?.toString();
    if (snap == null && partnerId != null) {
      try {
        final p = await _db.from('profiles').select('preferred_currency').eq('id', partnerId).maybeSingle();
        final c = p?['preferred_currency']?.toString();
        if (c != null && RegExp(r'^[A-Z]{3}$').hasMatch(c)) partnerCurrency = c;
      } catch (_) {}
    }
    // Gap 1: corrections of share payments (mine, and my partner's on my items).
    final shareCorrections = <String, List<Correction>>{};
    for (final c in (results[22] as List).cast<Map<String, dynamic>>()) {
      shareCorrections.putIfAbsent(c['share_payment_id'].toString(), () => []).add(Correction(
        kind: confirmKindFromKey(c['status']?.toString()), actual: Amount.fromDb(c['actual_amount']), reason: c['reason']?.toString()));
    }
    Confirmation shareRow(Map<String, dynamic> p) => Confirmation(
        id: p['id'].toString(), number: (p['occurrence_no'] as num).toInt(), due: Day.parse(p['due_on'].toString()),
        expected: Amount.fromDb(p['expected_amount']) ?? Amount.zero, kind: confirmKindFromKey(p['status']?.toString()),
        actual: Amount.fromDb(p['actual_amount']), corrections: shareCorrections[p['id'].toString()] ?? const []);
    final shareRecords = <String, List<Confirmation>>{};
    for (final p in (results[15] as List).cast<Map<String, dynamic>>()) {
      shareRecords.putIfAbsent(p['permission_id'].toString(), () => []).add(shareRow(p));
    }
    // Gap 2: my partner's share payments on my shared items (readable while sharing is on).
    final myPermIds = [for (final r in (results[13] as List).cast<Map<String, dynamic>>()) r['id'].toString()];
    final partnerShareRecords = <String, List<Confirmation>>{};
    if (snap != null) {
      for (final p in ((snap['partner_share_payments'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
        partnerShareRecords.putIfAbsent(p['permission_id'].toString(), () => []).add(shareRow(p));
      }
    } else if (myPermIds.isNotEmpty) {
      try {
        final rows = await _db.from('fin_share_payments').select('id,permission_id,occurrence_no,due_on,expected_amount::text,'
            'status,actual_amount::text').inFilter('permission_id', myPermIds).neq('created_by', uid);
        for (final p in (rows as List).cast<Map<String, dynamic>>()) {
          partnerShareRecords.putIfAbsent(p['permission_id'].toString(), () => []).add(shareRow(p));
        }
      } catch (_) {}
    }
    final statements = <String, List<CardStatement>>{};
    for (final r in (results[18] as List).cast<Map<String, dynamic>>()) {
      statements.putIfAbsent(r['item_id'].toString(), () => []).add(CardStatement(
        id: r['id'].toString(), statementOn: Day.parse(r['statement_on'].toString()), dueOn: Day.parse(r['due_on'].toString()),
        balance: Amount.fromDb(r['balance']) ?? Amount.zero, minimum: Amount.fromDb(r['minimum_due']) ?? Amount.zero,
        charges: Amount.fromDb(r['charges']), reversesId: r['reverses_id']?.toString()));
    }
    final cardPayments = <String, List<CardPayment>>{};
    for (final r in (results[19] as List).cast<Map<String, dynamic>>()) {
      cardPayments.putIfAbsent(r['item_id'].toString(), () => []).add(CardPayment(
        id: r['id'].toString(), statementId: r['statement_id'].toString(), paidOn: Day.parse(r['paid_on'].toString()),
        amount: Amount.fromDb(r['amount']) ?? Amount.zero, toCharges: Amount.fromDb(r['to_charges']),
        reversesId: r['reverses_id']?.toString()));
    }
    final contributions = [
      for (final r in (results[21] as List).cast<Map<String, dynamic>>()) GoalContribution(
        id: r['id'].toString(), goalId: r['goal_id'].toString(), by: r['created_by'].toString(), currency: r['currency'].toString(),
        amount: Amount.fromDb(r['amount']) ?? Amount.zero, on: Day.parse(r['on_date'].toString()), reversesId: r['reverses_id']?.toString()),
    ];
    _goalTitles
      ..clear()
      ..addAll({for (final r in (results[21] as List).cast<Map<String, dynamic>>()) r['goal_id'].toString(): r['goal_title_snapshot'].toString()});
    // Gap 4: rates of the days that need converting (spending and contributions, last 400 days).
    final latestFx = FxRates.fromDb(fxRows.isEmpty ? null : fxRows.first);
    final since = today().addDays(-400);
    final days = <String>{
      for (final r in (results[1] as List).cast<Map<String, dynamic>>())
        if (!Day.parse(r['due_on'].toString()).isBefore(since)) r['due_on'].toString().substring(0, 10),
      for (final c in contributions) if (!c.on.isBefore(since)) c.on.toDb(),
    }.toList()..sort();
    final byDay = <Day, FxRates>{};
    final snapRates = snap?['rates_on'];
    if (snapRates is Map && latestFx != null) {
      snapRates.forEach((k, v) {
        final r = FxRates.fromDb({'day': k, 'rates': v});
        if (r != null) byDay[r.day] = r;
      });
    } else if (days.isNotEmpty && latestFx != null) {
      try {
        final j = await _db.rpc('fin_rates_on', params: {'p_days': days.length > 400 ? days.sublist(days.length - 400) : days});
        if (j is Map) {
          j.forEach((k, v) {
            final r = FxRates.fromDb({'day': k, 'rates': v});
            if (r != null) byDay[r.day] = r;
          });
        }
      } catch (_) {}
    }
    final shared = results[14];
    final corrections = <String, List<Correction>>{};
    for (final c in (results[2] as List).cast<Map<String, dynamic>>()) {
      corrections.putIfAbsent(c['payment_id'].toString(), () => []).add(Correction(
        kind: confirmKindFromKey(c['status']?.toString()),
        actual: Amount.fromDb(c['actual_amount']),
        reason: c['reason']?.toString()));
    }
    final records = <String, List<Confirmation>>{};
    for (final p in (results[1] as List).cast<Map<String, dynamic>>()) {
      records.putIfAbsent(p['item_id'].toString(), () => []).add(confirmationFromRow(p, corrections[p['id'].toString()] ?? const []));
    }
    return FinSnapshot(
      items: [for (final r in (results[0] as List).cast<Map<String, dynamic>>()) FinItem(r)],
      records: records,
      providers: {for (final r in (results[3] as List).cast<Map<String, dynamic>>())
        r['id'].toString(): FinProvider(r['id'].toString(), r['name'].toString())},
      categories: {for (final r in (results[4] as List).cast<Map<String, dynamic>>())
        r['id'].toString(): FinCategory(r['id'].toString(), r['name'].toString(), r['built_in_key']?.toString())},
      today: today(),
      budgets: [for (final r in (results[5] as List).cast<Map<String, dynamic>>()) Budget(
        id: r['id'].toString(), scope: budgetScopeFromKey(r['scope']?.toString()), currency: r['currency'].toString(),
        amount: Amount.fromDb(r['amount']) ?? Amount.zero,
        categoryId: r['category_id']?.toString(), itemId: r['item_id']?.toString())],
      alerts: alerts,
      spendingTotals: [for (final r in (results[7] as List).cast<Map<String, dynamic>>()) SpendingTotal(
        r['category_id'].toString(), Day.parse(r['month'].toString()), r['currency'].toString(),
        Amount.fromDb(r['amount']) ?? Amount.zero, DateTime.parse(r['created_at'].toString()))],
      reserves: [for (final r in (results[8] as List).cast<Map<String, dynamic>>()) Reserve(
        id: r['id'].toString(), title: r['title'].toString(), currency: r['currency'].toString(),
        target: Amount.fromDb(r['target_amount']) ?? Amount.zero, perPay: Amount.fromDb(r['per_pay_amount']) ?? Amount.zero,
        startOn: Day.parse(r['start_on'].toString()), neededOn: Day.tryParse(r['needed_on']),
        sourceId: r['source_item_id']?.toString(), itemId: r['for_item_id']?.toString())],
      monthEndPrompt: settings.isNotEmpty && settings.first['month_end_prompt'] == true,
      showAmounts: settings.isNotEmpty && settings.first['amounts_on_lock_screen'] == true,
      biometricLock: settings.isNotEmpty && settings.first['biometric_lock'] == true,
      fx: FxRates.fromDb(fxRows.isEmpty ? null : fxRows.first),
      home: results[16] as String,
      partnerId: partnerId,
      partnerName: people?.partnerName,
      partnerCurrency: partnerCurrency,
      accounts: {for (final r in (results[11] as List).cast<Map<String, dynamic>>())
        r['id'].toString(): FinAccount(r['id'].toString(), r['name'].toString(), r['currency'].toString(), r['kind'].toString(),
          balance: Amount.fromDb(r['balance']), balanceOn: Day.tryParse(r['balance_on']))},
      transfers: [for (final r in (results[12] as List).cast<Map<String, dynamic>>()) FinTransfer(r)],
      myShares: [for (final r in (results[13] as List).cast<Map<String, dynamic>>()) MyShare(r)],
      sharedWithMe: [for (final j in (shared is List ? shared : const []).cast<Map>()) SharedWithMe(j.cast<String, dynamic>())],
      shareRecords: shareRecords,
      statements: statements,
      cardPayments: cardPayments,
      goals: [for (final r in (results[20] as List).cast<Map<String, dynamic>>()) FinGoal(r)],
      contributions: contributions,
      partnerShareRecords: partnerShareRecords,
      history: latestFx == null ? null : FxHistory(byDay, latestFx),
      me: uid,
    ).._remember();
  }

  static Confirmation confirmationFromRow(Map<String, dynamic> p, List<Correction> corrections) => Confirmation(
        id: p['id'].toString(),
        number: (p['occurrence_no'] as num).toInt(),
        due: Day.parse(p['due_on'].toString()),
        expected: Amount.fromDb(p['expected_amount']) ?? Amount.zero,
        kind: confirmKindFromKey(p['status']?.toString()),
        actual: Amount.fromDb(p['actual_amount']),
        combinedId: p['combined_id']?.toString(),
        corrections: corrections,
      );

  /// Saves a new or changed item and returns its id. [values] uses the
  /// column names of fin_items; amounts are passed as text.
  static Future<String> saveItem(Map<String, dynamic> values, {String? id}) async {
    final uid = me!;
    if (id == null) {
      final row = await _db.from('fin_items')
          .insert({...values, 'private_space_id': uid, 'created_by': uid}).select('id').single();
      return row['id'].toString();
    }
    await _db.from('fin_items').update(values).eq('id', id);
    return id;
  }

  /// A confirmation (A8). Never edited afterwards (A9).
  static Future<void> confirm(FinItem item, PaymentState state, ConfirmKind kind,
      {Amount? actual, Day? paidOn, String note = ''}) async {
    final uid = me!;
    await _db.from('fin_payments').insert({
      'item_id': item.id,
      'private_space_id': uid,
      'created_by': uid,
      'occurrence_no': state.occurrence.number,
      'due_on': state.occurrence.due.toDb(),
      'currency': item.plan.currency,
      'expected_amount': state.expected.toDb(),
      'status': confirmKindKey(kind),
      'actual_amount': kind == ConfirmKind.notDone ? null : actual?.toDb(),
      'paid_on': kind == ConfirmKind.notDone ? null : (paidOn ?? today()).toDb(),
      'note': note,
    });
  }

  /// A correction is a new entry that replaces one record's status and amount (A9).
  static Future<void> correct(Confirmation record, ConfirmKind kind, {Amount? actual, String reason = ''}) async {
    final uid = me!;
    await _db.from('fin_payment_corrections').insert({
      'payment_id': record.id,
      'private_space_id': uid,
      'created_by': uid,
      'status': confirmKindKey(kind),
      'actual_amount': kind == ConfirmKind.notDone ? null : actual?.toDb(),
      'reason': reason,
    });
  }

  /// One payment split across plans by the owner (A17); saved all together.
  static Future<void> recordCombined({required String currency, required Amount total, required Day paidOn,
      required List<(FinItem, PaymentState, Amount)> parts, String? providerId, String note = ''}) async {
    await _db.rpc('fin_record_combined_payment', params: {
      'p_currency': currency,
      'p_total': total.toDb(),
      'p_paid_on': paidOn.toDb(),
      'p_provider': providerId,
      'p_note': note,
      'p_parts': [
        for (final (item, state, amount) in parts) {
          'item_id': item.id,
          'occurrence_no': state.occurrence.number,
          'due_on': state.occurrence.due.toDb(),
          'expected_amount': state.expected.toDb(),
          'remaining': state.remaining.toDb(),
          'amount': amount.toDb(),
        },
      ],
    });
  }

  static Future<void> setArchived(String id, bool archived) =>
      _db.from('fin_items').update({'archived_at': archived ? DateTime.now().toUtc().toIso8601String() : null}).eq('id', id);

  static Future<void> pause(String id) =>
      _db.from('fin_items').update({'paused_on': today().toDb()}).eq('id', id);

  /// Resume a paused item: the payments that fell inside the pause are
  /// recorded as skipped (never overdue, never counted as spending), then the
  /// pause is lifted.
  static Future<void> resume(FinItem item, List<Confirmation> records) async {
    final uid = me!;
    final pausedOn = item.plan.pausedOn;
    if (pausedOn != null) {
      final open = obligationFromRow({...item.row, 'paused_on': null});
      for (final occ in skippedDuringPause(open, records, pausedOn, today())) {
        try {
          await _db.from('fin_payments').insert({
            'item_id': item.id, 'private_space_id': uid, 'created_by': uid,
            'occurrence_no': occ.number, 'due_on': occ.due.toDb(), 'currency': item.plan.currency,
            'expected_amount': occ.expected.toDb(), 'status': 'skipped',
          });
        } catch (_) {
          // Already recorded (for example from another phone): keep going.
        }
      }
    }
    await _db.from('fin_items').update({'paused_on': null}).eq('id', item.id);
  }

  /// Only possible while nothing was confirmed (the database refuses otherwise).
  static Future<bool> delete(String id) async {
    final rows = await _db.from('fin_items').delete().eq('id', id).select('id');
    return (rows as List).isNotEmpty;
  }

  static Future<FinProvider> addProvider(String name) async {
    final uid = me!;
    final r = await _db.from('fin_providers')
        .insert({'name': name.trim(), 'private_space_id': uid, 'created_by': uid}).select('id,name').single();
    return FinProvider(r['id'].toString(), r['name'].toString());
  }

  /// The row id of a starter category, created the first time it is used.
  static Future<String> ensureBuiltInCategory(String key, Map<String, FinCategory> known) async {
    for (final c in known.values) {
      if (c.builtInKey == key) return c.id;
    }
    final uid = me!;
    final existing = await _db.from('fin_categories').select('id')
        .eq('created_by', uid).eq('built_in_key', key).maybeSingle();
    if (existing != null) return existing['id'].toString();
    final r = await _db.from('fin_categories').insert({
      'name': finBuiltInCategories[key] ?? key, 'built_in_key': key,
      'private_space_id': uid, 'created_by': uid}).select('id').single();
    return r['id'].toString();
  }

  static Future<String> addCategory(String name) async {
    final uid = me!;
    final r = await _db.from('fin_categories')
        .insert({'name': name.trim(), 'private_space_id': uid, 'created_by': uid}).select('id').single();
    return r['id'].toString();
  }

  // ------------------------------------------------------------ iteration 2

  static Future<void> saveBudget({required BudgetScope scope, required String currency, required Amount amount,
      String? categoryId, String? itemId, String? replaceId}) async {
    final uid = me!;
    // A budget is never edited in place: a changed one archives the old row (A10, no rollover).
    if (replaceId != null && !replaceId.startsWith('bill:')) await archiveBudget(replaceId);
    await _db.from('fin_budgets').insert({
      'private_space_id': uid, 'created_by': uid, 'scope': budgetScopeKey(scope), 'currency': currency,
      'amount': amount.toDb(), 'category_id': categoryId, 'item_id': itemId,
    });
  }

  static Future<void> archiveBudget(String id) =>
      _db.from('fin_budgets').update({'archived_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  /// "Spent so far this month" for a category (A12). Insert-only; the latest counts.
  static Future<void> addSpendingTotal(String categoryId, Day month, String currency, Amount amount) async {
    final uid = me!;
    await _db.from('fin_spending_totals').insert({
      'private_space_id': uid, 'created_by': uid, 'category_id': categoryId,
      'month': monthStart(month).toDb(), 'currency': currency, 'amount': amount.toDb(),
    });
  }

  static Future<void> saveReserve(Map<String, dynamic> values, {String? id}) async {
    final uid = me!;
    if (id == null) {
      await _db.from('fin_reserves').insert({...values, 'private_space_id': uid, 'created_by': uid});
    } else {
      await _db.from('fin_reserves').update(values).eq('id', id);
    }
  }

  static Future<void> archiveReserve(String id) =>
      _db.from('fin_reserves').update({'archived_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  static Future<void> setMonthEndPrompt(bool on, {String Function(String)? translate}) async {
    final uid = me!;
    await _db.from('fin_settings').upsert({'owner_id': uid, 'month_end_prompt': on}, onConflict: 'owner_id');
    await syncMonthEndReminder(on, translate: translate);
  }

  /// The optional month-end prompt (A12): one personal reminder on the last
  /// day of the month at 18:00, moved on to the next month once it has passed.
  static Future<void> syncMonthEndReminder(bool on, {String Function(String)? translate}) async {
    final uid = me;
    if (uid == null) return;
    final t = translate ?? (String s) => s;
    // Found again by its title, in either app language.
    const titles = ['Month end: enter what you spent', 'نهاية الشهر: أدخل ما صرفته'];
    try {
      final existing = await _db.from('reminders').select('id,due_at').eq('created_by', uid)
          .filter('source_kind', 'is', null).filter('archived_at', 'is', null).inFilter('title', titles);
      final rows = (existing as List).cast<Map<String, dynamic>>();
      if (!on) {
        if (rows.isNotEmpty) {
          await _db.from('reminders').update({'archived_at': DateTime.now().toUtc().toIso8601String()})
              .inFilter('id', [for (final r in rows) r['id'].toString()]);
        }
        return;
      }
      final now = DateTime.now();
      var end = monthEnd(today());
      if (DateTime(end.year, end.month, end.day, 18).isBefore(now)) end = monthEnd(end.addDays(1));
      final at = DateTime(end.year, end.month, end.day, 18).toUtc().toIso8601String();
      final values = {
        'title': t('Month end: enter what you spent'),
        'details': t('Open Finances → Budgets and enter this month’s totals per category.'),
        'due_at': at,
      };
      if (rows.isEmpty) {
        await _db.from('reminders').insert({...values, 'private_space_id': uid, 'created_by': uid,
          'visibility': 'private', 'audience': 'me'});
      } else {
        await _db.from('reminders').update(values).eq('id', rows.first['id'].toString());
      }
    } catch (_) {}
  }

  /// Sends each budget alert once per level and month (A10): records the level
  /// and, only if it was new, adds a personal reminder for now. The text names
  /// the budget and the percentage, never an amount (A19).
  static Future<void> sendBudgetAlert(String budgetKey, Day month, int level, String name,
      {String Function(String)? translate}) async {
    final uid = me;
    if (uid == null) return;
    final t = translate ?? (String s) => s;
    try {
      await _db.from('fin_budget_alerts').insert({
        'private_space_id': uid, 'created_by': uid, 'budget_key': budgetKey,
        'month': monthStart(month).toDb(), 'level': level,
      });
    } catch (_) {
      return; // already sent (unique per budget, month and level) or offline
    }
    try {
      final title = (level > 100 ? t('Budget exceeded: {}') : t('Budget {}% used: {}').replaceFirst('{}', '$level'))
          .replaceFirst('{}', name);
      await _db.from('reminders').insert({
        'title': title.length > 160 ? title.substring(0, 160) : title,
        'details': t('Open Finances → Budgets to see the details.'),
        'due_at': DateTime.now().toUtc().add(const Duration(minutes: 1)).toIso8601String(),
        'private_space_id': uid, 'created_by': uid, 'visibility': 'private', 'audience': 'me',
      });
    } catch (_) {}
  }

  /// Keeps the one personal reminder of an item on its next open payment:
  /// [Obligation]'s reminder rule in fin_plan.dart decides the day. The text
  /// names the item, never an amount (A19). Never throws: a reminder problem
  /// must not undo a saved payment.
  // ------------------------------------------------------------ iteration 3

  /// Shares one of my items with my current partner (A4). Replaces an open share.
  static Future<void> shareItem(String itemId, ShareRule rule) => _db.rpc('fin_share_item', params: {
        'p_item': itemId,
        'p_role': rule.role.name,
        'p_share_amount': rule.amount?.toDb(),
        'p_share_percent': rule.percent?.toDb(),
      });

  static Future<void> stopSharing(String permissionId) => _db.from('fin_item_permissions')
      .update({'revoked_at': DateTime.now().toUtc().toIso8601String()}).eq('id', permissionId);

  /// The partner accepts or declines (A4: it counts in their plan only once accepted).
  static Future<void> answerShare(String permissionId, bool accept) =>
      _db.rpc('fin_answer_permission', params: {'p_permission': permissionId, 'p_accept': accept});

  /// The partner pays their own share of one payment (A3: their record, their storage).
  static Future<void> confirmShare(SharedWithMe share, PaymentState state, ConfirmKind kind, {Amount? actual, Day? paidOn}) async {
    final uid = me!;
    await _db.from('fin_share_payments').insert({
      'permission_id': share.id, 'private_space_id': uid, 'created_by': uid,
      'occurrence_no': state.occurrence.number, 'due_on': state.occurrence.due.toDb(), 'currency': share.currency,
      'expected_amount': state.expected.toDb(), 'status': confirmKindKey(kind),
      'actual_amount': kind == ConfirmKind.notDone ? null : actual?.toDb(),
      'paid_on': kind == ConfirmKind.notDone ? null : (paidOn ?? today()).toDb(),
    });
  }

  static Future<FinAccount> addAccount(String name, String currency, String kind) async {
    final uid = me!;
    final r = await _db.from('fin_accounts').insert({'name': name.trim(), 'currency': currency, 'kind': kind,
      'private_space_id': uid, 'created_by': uid}).select('id,name,currency,kind').single();
    return FinAccount(r['id'].toString(), r['name'].toString(), r['currency'].toString(), r['kind'].toString());
  }

  static Future<void> addTransfer(Map<String, dynamic> values) async {
    final uid = me!;
    await _db.from('fin_transfers').insert({...values, 'private_space_id': uid, 'created_by': uid});
  }

  /// Transfers are never edited (A9): a reversal entry cancels one.
  static Future<void> reverseTransfer(FinTransfer t) => addTransfer({
        'kind': t.row['kind'], 'on_date': today().toDb(), 'from_currency': t.fromCurrency,
        'from_amount': t.fromAmount.toDb(), 'recipient': t.recipient, 'reverses_id': t.id,
        'support_item_id': t.row['support_item_id'],
        'note': 'Reversal',
      });

  static Future<void> saveSettings({bool? showAmounts, bool? biometricLock}) async {
    final uid = me!;
    await _db.from('fin_settings').upsert({
      'owner_id': uid,
      'amounts_on_lock_screen': ?showAmounts,
      'biometric_lock': ?biometricLock,
    }, onConflict: 'owner_id');
    if (showAmounts != null) _showAmounts = showAmounts;
  }

  /// What the reminder of [item] should say and when (null = no reminder).
  static Map<String, dynamic>? desiredReminder(FinItem item, List<Confirmation> records, String Function(String) t,
      {DateTime? now, StatementState? openStatement}) {
    if (item.plan.kind == ObligationKind.card) {
      // A card reminds before the due day of its open statement only.
      final st = openStatement;
      if (item.archived || !item.remindersOn || st == null) return null;
      var on = st.statement.dueOn.addDays(-item.reminderDaysBefore.clamp(0, 60));
      if (on.isBefore(today())) on = today();
      final title = t('Card payment due soon: {}').replaceFirst('{}', item.title);
      final shown = _showAmounts
          ? '$title · ${t('minimum')} ${st.leftToMinimum.format(item.plan.decimals)} ${item.plan.currency}'
          : title;
      return {
        'title': shown.length > 160 ? shown.substring(0, 160) : shown,
        'details': t('Open Finances to record the payment.'),
        'due_at': reminderMoment(on, now ?? DateTime.now()).toUtc().toIso8601String(),
      };
    }
    final plan = item.archived || item.paused || !item.remindersOn
        ? null
        : reminderFor(item.plan, records, today(), daysBefore: item.reminderDaysBefore);
    if (plan == null) return null;
    final title = (item.isIncome
            ? t('Did {} arrive?')
            : plan.afterDue
                ? t('Did {} get paid?')
                : t('Payment due soon: {}'))
        .replaceFirst('{}', item.title);
    // A19: amounts stay off the lock screen unless the owner switched them on.
    final shown = _showAmounts && !item.isIncome
        ? '$title · ${plan.occurrence.expected.format(item.plan.decimals)} ${item.plan.currency}'
        : title;
    return {
      'title': shown.length > 160 ? shown.substring(0, 160) : shown,
      'details': t(item.isIncome
          ? 'Open Finances to mark it received, partly received or not received.'
          : 'Open Finances to mark it done, not done or partly paid.'),
      'due_at': reminderMoment(plan.on, now ?? DateTime.now()).toUtc().toIso8601String(),
    };
  }

  static Future<void> syncReminder(FinItem item, List<Confirmation> records, {String Function(String)? translate}) async {
    final uid = me;
    if (uid == null) return;
    final t = translate ?? (String s) => s;
    try {
      final existing = await _db.from('reminders').select('id')
          .eq('created_by', uid).eq('source_kind', 'finance').eq('source_id', item.id)
          .filter('archived_at', 'is', null);
      final ids = [for (final r in (existing as List)) r['id'].toString()];
      await _applyReminder(item, ids, desiredReminder(item, records, t));
    } catch (_) {
      // Reminders are a convenience; the payment record is what matters.
    }
  }

  static Future<void> _applyReminder(FinItem item, List<String> ids, Map<String, dynamic>? values) async {
    final uid = me!;
    final stamp = DateTime.now().toUtc().toIso8601String();
    if (values == null) {
      if (ids.isNotEmpty) await _db.from('reminders').update({'archived_at': stamp}).inFilter('id', ids);
      return;
    }
    if (ids.isEmpty) {
      await _db.from('reminders').insert({
        ...values, 'private_space_id': uid, 'created_by': uid, 'visibility': 'private', 'audience': 'me',
        'source_kind': 'finance', 'source_id': item.id,
      });
      return;
    }
    await _db.from('reminders').update(values).eq('id', ids.first);
    if (ids.length > 1) await _db.from('reminders').update({'archived_at': stamp}).inFilter('id', ids.sublist(1));
  }

  /// Hardening: keeps every finance reminder in step with its item with one
  /// read (items added on another phone, payments that became overdue while
  /// the app was closed, a changed language). Only differences are written.
  static DateTime? _healedAt;
  static String? _healedUser;

  /// Keeps every payment reminder in step. D148: at most every 10 minutes
  /// (each check reads all finance reminders); saves sync their own reminder.
  static Future<void> healReminders(FinSnapshot d, {String Function(String)? translate, bool force = false}) async {
    final uid = me;
    if (uid == null) return;
    final now0 = DateTime.now();
    if (!force && _healedUser == uid && _healedAt != null &&
        now0.difference(_healedAt!) < const Duration(minutes: 10)) {
      return;
    }
    _healedAt = now0; _healedUser = uid;
    final t = translate ?? (String s) => s;
    try {
      final rows = (await _db.from('reminders').select('id,source_id,title,due_at')
          .eq('created_by', uid).eq('source_kind', 'finance').filter('archived_at', 'is', null) as List)
          .cast<Map<String, dynamic>>();
      final byItem = <String, List<Map<String, dynamic>>>{};
      for (final r in rows) {
        byItem.putIfAbsent(r['source_id'].toString(), () => []).add(r);
      }
      final now = DateTime.now();
      for (final item in d.items) {
        final have = byItem.remove(item.id) ?? const [];
        final want = desiredReminder(item, d.recordsOf(item.id), t, now: now, openStatement: d.openStatementOf(item.id));
        if (want == null && have.isEmpty) continue;
        if (want != null && have.length == 1 && have.first['title'] == want['title'] &&
            _sameMinute(have.first['due_at'], want['due_at'], now)) {
          continue;
        }
        await _applyReminder(item, [for (final r in have) r['id'].toString()], want);
      }
      // Reminders whose item no longer exists.
      final orphans = [for (final list in byItem.values) for (final r in list) r['id'].toString()];
      if (orphans.isNotEmpty) {
        await _db.from('reminders').update({'archived_at': now.toUtc().toIso8601String()}).inFilter('id', orphans);
      }
    } catch (_) {}
    await _healShareReminders(d, t);
  }

  /// Gap 3: a reminder for my part of each bill my partner shares with me
  /// (accepted split or joint), two days before it is due. Personal, pointing
  /// at the share; retired by the database when the share ends.
  static Future<void> _healShareReminders(FinSnapshot d, String Function(String) t) async {
    final uid = me;
    if (uid == null) return;
    try {
      final rows = (await _db.from('reminders').select('id,source_id,title,due_at')
          .eq('created_by', uid).eq('source_kind', 'finance_share').filter('archived_at', 'is', null) as List)
          .cast<Map<String, dynamic>>();
      final have = <String, List<Map<String, dynamic>>>{};
      for (final r in rows) {
        have.putIfAbsent(r['source_id'].toString(), () => []).add(r);
      }
      final now = DateTime.now();
      final next = <String, (SharedWithMe, PaymentState)>{};
      for (final (sh, st) in openShares(d, until: d.today.addMonths(3))) {
        next.putIfAbsent(sh.id, () => (sh, st));
      }
      final stamp = now.toUtc().toIso8601String();
      for (final (sh, st) in next.values) {
        final mine = have.remove(sh.id) ?? const [];
        var on = st.occurrence.due.addDays(-2);
        if (on.isBefore(today())) on = today();
        final title0 = t('Your part due soon: {}').replaceFirst('{}', sh.title);
        final title = _showAmounts ? '$title0 · ${st.remaining.format(currencyDecimals(sh.currency))} ${sh.currency}' : title0;
        final values = {
          'title': title.length > 160 ? title.substring(0, 160) : title,
          'details': t('Open Finances → Together to mark your part.'),
          'due_at': reminderMoment(on, now).toUtc().toIso8601String(),
        };
        if (mine.length == 1 && mine.first['title'] == values['title'] && _sameMinute(mine.first['due_at'], values['due_at'], now)) {
          continue;
        }
        if (mine.isEmpty) {
          await _db.from('reminders').insert({...values, 'private_space_id': uid, 'created_by': uid, 'visibility': 'private',
            'audience': 'me', 'source_kind': 'finance_share', 'source_id': sh.id});
        } else {
          await _db.from('reminders').update(values).eq('id', mine.first['id'].toString());
          if (mine.length > 1) {
            await _db.from('reminders').update({'archived_at': stamp}).inFilter('id', [for (final r in mine.skip(1)) r['id'].toString()]);
          }
        }
      }
      final stale = [for (final list in have.values) for (final r in list) r['id'].toString()];
      if (stale.isNotEmpty) await _db.from('reminders').update({'archived_at': stamp}).inFilter('id', stale);
    } catch (_) {}
  }

  // ------------------------------------------------------------ iteration 4

  static Future<String> addStatement(FinItem card, {required Day statementOn, required Day dueOn, required Amount balance,
      required Amount minimum, Amount? charges}) async {
    final uid = me!;
    final r = await _db.from('fin_card_statements').insert({
      'item_id': card.id, 'private_space_id': uid, 'created_by': uid, 'statement_on': statementOn.toDb(), 'due_on': dueOn.toDb(),
      'balance': balance.toDb(), 'minimum_due': minimum.toDb(), 'charges': (charges ?? Amount.zero).toDb(),
    }).select('id').single();
    return r['id'].toString();
  }

  static Future<void> addCardPayment(FinItem card, String statementId, {required Day paidOn, required Amount amount,
      Amount? toCharges}) async {
    final uid = me!;
    await _db.from('fin_card_payments').insert({
      'statement_id': statementId, 'item_id': card.id, 'private_space_id': uid, 'created_by': uid,
      'paid_on': paidOn.toDb(), 'amount': amount.toDb(), 'to_charges': toCharges?.toDb(),
    });
  }

  /// Card entries are never edited (A9): a reversal cancels one.
  static Future<void> reverseCardPayment(FinItem card, CardPayment p) async {
    final uid = me!;
    await _db.from('fin_card_payments').insert({
      'statement_id': p.statementId, 'item_id': card.id, 'private_space_id': uid, 'created_by': uid,
      'paid_on': today().toDb(), 'amount': p.amount.toDb(), 'reverses_id': p.id,
    });
  }

  static Future<void> reverseStatement(FinItem card, CardStatement s) async {
    final uid = me!;
    await _db.from('fin_card_statements').insert({
      'item_id': card.id, 'private_space_id': uid, 'created_by': uid, 'statement_on': s.statementOn.toDb(),
      'due_on': s.dueOn.toDb(), 'balance': s.balance.toDb(), 'minimum_due': s.minimum.toDb(), 'reverses_id': s.id,
    });
  }

  static Future<void> saveGoal(Map<String, dynamic> values, {String? id}) async {
    final uid = me!;
    if (id == null) {
      await _db.from('fin_goals').insert({...values, 'private_space_id': uid, 'created_by': uid});
    } else {
      await _db.from('fin_goals').update(values).eq('id', id);
    }
  }

  static Future<void> archiveGoal(String id) =>
      _db.from('fin_goals').update({'archived_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  /// My own portion toward a goal (A6), in my own storage.
  static Future<void> contribute(FinGoal goal, {required Amount amount, required String currency, required Day on}) async {
    final uid = me!;
    await _db.from('fin_goal_contributions').insert({
      'goal_id': goal.id, 'private_space_id': uid, 'created_by': uid, 'goal_title_snapshot': goal.title,
      'currency': currency, 'amount': amount.toDb(), 'on_date': on.toDb(),
    });
  }

  static Future<void> reverseContribution(GoalContribution c) async {
    final uid = me!;
    await _db.from('fin_goal_contributions').insert({
      'goal_id': c.goalId, 'private_space_id': uid, 'created_by': uid,
      'goal_title_snapshot': goalTitle(c.goalId).isEmpty ? 'Goal' : goalTitle(c.goalId),
      'currency': c.currency, 'amount': c.amount.toDb(), 'on_date': today().toDb(), 'reverses_id': c.id,
    });
  }

  /// Gap 1: my partner-side correction of my own share payment (A9).
  static Future<void> correctShare(Confirmation record, ConfirmKind kind, {Amount? actual, String reason = ''}) async {
    final uid = me!;
    await _db.from('fin_share_corrections').insert({
      'share_payment_id': record.id, 'private_space_id': uid, 'created_by': uid, 'status': confirmKindKey(kind),
      'actual_amount': kind == ConfirmKind.notDone ? null : actual?.toDb(), 'reason': reason,
    });
  }

  /// Gap 6: rename, update the balance as checked, or archive an account.
  static Future<void> updateAccount(String id, {String? name, Amount? balance, bool archive = false}) =>
      _db.from('fin_accounts').update({
        'name': ?name?.trim(),
        if (balance != null) 'balance': balance.toDb(),
        if (balance != null) 'balance_on': today().toDb(),
        if (archive) 'archived_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);

  /// Gap 7: rename or archive a custom category or a provider.
  static Future<void> renameCategory(String id, String name) =>
      _db.from('fin_categories').update({'name': name.trim()}).eq('id', id);
  static Future<void> archiveCategory(String id) =>
      _db.from('fin_categories').update({'archived_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
  static Future<void> renameProvider(String id, String name) =>
      _db.from('fin_providers').update({'name': name.trim()}).eq('id', id);
  static Future<void> archiveProvider(String id) =>
      _db.from('fin_providers').update({'archived_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  /// Gap 10: my partner's support bill, shared with me, becomes my income
  /// marked "support from my partner" (same amount, currency and schedule),
  /// so the couple view counts it once.
  static Future<String> addIncomeFromSupport(SharedWithMe share) async {
    final it = share.item!;
    final o = it.plan;
    return saveItem({
      'kind': 'income', 'title': t0(share.title), 'currency': o.currency, 'amount': o.amount.toDb(),
      'amount_kind': 'fixed', 'first_due_on': o.firstDue.toDb(), 'frequency': frequencyKey(o.frequency),
      'interval_months': o.intervalMonths, 'due_day': o.dueDay, 'second_due_day': o.secondDueDay,
      'end_kind': endKindKey(o.endKind), 'end_on': o.endOn?.toDb(), 'payment_count': o.paymentCount,
      'paid_before_count': suggestedPaidBefore(o, today()), 'auto_paid': true, 'from_partner_support': true,
    });
  }

  static String t0(String s) => s.length > 120 ? s.substring(0, 120) : s;

  /// Two reminder times match when they are in the same minute, or both are
  /// already due (a past reminder is not moved again and again).
  static bool _sameMinute(Object? a, Object? b, DateTime now) {
    final x = DateTime.tryParse(a?.toString() ?? ''), y = DateTime.tryParse(b?.toString() ?? '');
    if (x == null || y == null) return false;
    if (x.isBefore(now) && !y.isAfter(now.add(const Duration(minutes: 10)))) return true;
    return x.toUtc().difference(y.toUtc()).inMinutes.abs() < 1;
  }
}
