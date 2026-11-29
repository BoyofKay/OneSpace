import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'fin_money.dart';
import 'fin_plan.dart';
import 'fin_data.dart' show FinItem;

/// "1,234.50 USD" — the amount in its own currency (conversion comes in
/// iteration 3, A13). Digits stay Western so amounts read the same everywhere.
String money(Amount a, String currency) => '${a.format(currencyDecimals(currency))} ${currency.toUpperCase()}';

String moneyTotals(CurrencyTotals t) =>
    t.isEmpty ? money(Amount.zero, 'USD').replaceAll(' USD', '') : [for (final c in t.currencies) money(t.of(c), c)].join(' · ');

String dayText(BuildContext context, Day d) =>
    MaterialLocalizations.of(context).formatMediumDate(DateTime(d.year, d.month, d.day));

const frequencyLabels = <Frequency, String>{
  Frequency.once: 'One time',
  Frequency.weekly: 'Every week',
  Frequency.biweekly: 'Every two weeks',
  Frequency.semimonthly: 'Twice a month',
  Frequency.monthly: 'Every month',
  Frequency.everyMonths: 'Every few months',
};

String frequencyText(Obligation o) {
  if (o.frequency == Frequency.everyMonths) {
    return o.intervalMonths == 12 ? tt('Every year') : tt('Every {} months').replaceFirst('{}', '${o.intervalMonths}');
  }
  return tt(frequencyLabels[o.frequency]!);
}

String statusLabel(PayStatus s, {bool income = false}) => switch (s) {
      PayStatus.paidBefore => tt(income ? 'Received before tracking' : 'Paid before tracking'),
      PayStatus.paid => tt(income ? 'Received' : 'Paid'),
      PayStatus.partial => tt(income ? 'Partly received' : 'Partly paid'),
      PayStatus.notDone => tt(income ? 'Not received' : 'Not done'),
      PayStatus.awaitingMark when income => tt('Arrived? Mark it received'),
      PayStatus.overdue when income => tt('Not confirmed yet'),
      PayStatus.upcoming => tt('Upcoming'),
      PayStatus.dueToday => tt('Due today'),
      PayStatus.overdue => tt('Overdue'),
      PayStatus.awaitingMark => tt('Paid automatically? Mark it done'),
      PayStatus.skipped => tt('Skipped (paused)'),
      PayStatus.nothingDue => tt('Nothing to pay'),
    };

IconData statusIcon(PayStatus s) => switch (s) {
      PayStatus.paidBefore || PayStatus.paid => Icons.check_circle,
      PayStatus.partial => Icons.timelapse,
      PayStatus.notDone => Icons.cancel_outlined,
      PayStatus.upcoming => Icons.schedule,
      PayStatus.dueToday => Icons.today,
      PayStatus.overdue => Icons.warning_amber_rounded,
      PayStatus.awaitingMark => Icons.task_alt,
      PayStatus.skipped => Icons.pause_circle_outline,
      PayStatus.nothingDue => Icons.remove_circle_outline,
    };

Color statusColor(BuildContext context, PayStatus s) {
  final c = Theme.of(context).colorScheme;
  return switch (s) {
    PayStatus.paidBefore || PayStatus.paid => Colors.green.shade700,
    PayStatus.partial => Colors.orange.shade800,
    PayStatus.notDone || PayStatus.overdue => c.error,
    PayStatus.dueToday || PayStatus.awaitingMark => c.primary,
    PayStatus.upcoming || PayStatus.skipped || PayStatus.nothingDue => c.onSurfaceVariant,
  };
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.income = false});
  final PayStatus status;
  final bool income;
  @override
  Widget build(BuildContext context) {
    final color = statusColor(context, status);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(statusIcon(status), size: 16, color: color),
      const SizedBox(width: 4),
      Flexible(child: Text(statusLabel(status, income: income), overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color))),
    ]);
  }
}

/// A big number with a small caption, for the overview cards.
class FigureTile extends StatelessWidget {
  const FigureTile({super.key, required this.caption, required this.value, this.icon, this.alert = false, this.sub});
  final String caption, value;

  /// A13: the original currencies (and the partner's), in smaller text.
  final String? sub;
  final IconData? icon;
  final bool alert;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = alert ? theme.colorScheme.error : theme.colorScheme.onSurface;
    return Card(margin: EdgeInsets.zero, child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (icon != null) ...[Icon(icon, size: 18, color: theme.colorScheme.primary), const SizedBox(width: 6)],
          Expanded(child: Text(caption, style: theme.textTheme.labelMedium)),
        ]),
        const SizedBox(height: 6),
        Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: color)),
        if (sub != null && sub!.isNotEmpty) Text(sub!, style: theme.textTheme.bodySmall),
      ])));
  }
}

/// Empty states inside the Finances tab.
class FinEmpty extends StatelessWidget {
  const FinEmpty({super.key, required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
    child: Column(children: [
      Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 12),
      Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
    ]));
}

/// Audit (D141): asks before an entry is cancelled. A cancellation is a new
/// entry that cannot itself be undone, so it should never happen on one tap.
Future<bool> confirmFinCancel(BuildContext context, String title) async =>
    await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(scrollable: true,
      title: Text(tt(title)),
      content: Text(tt('This adds a cancelling entry. Both stay in the history, and it cannot be undone.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tt('Keep it'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tt('Cancel it'))),
      ])) == true;

/// Runs a Finances action and tells the person when it did not go through,
/// instead of failing silently.
Future<bool> finTry(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
    return true;
  } catch (_) {
    messenger?.showSnackBar(SnackBar(content: Text(tt('Could not save. Check your connection and try again.'))));
    return false;
  }
}

/// D150 phase 2 (owner: Finances looked "like another ERP"): one calm row for
/// every list — a tinted initial, the name, one line, the amount, and a
/// coloured dot with one word for the status. No chips, no second counts line.
class CalmRow extends StatelessWidget {
  const CalmRow({super.key, required this.title, required this.line, this.amount, this.status, this.statusColor,
    this.tint, this.onTap, this.progress});
  final String title, line;
  final String? amount, status;
  final Color? statusColor, tint;
  final VoidCallback? onTap;

  /// 0..1, a thin bar under the line (plans and goals).
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = tint ?? theme.colorScheme.primary;
    final initial = title.trim().isEmpty ? '·' : title.trim().characters.first.toUpperCase();
    return Card(margin: const EdgeInsets.only(bottom: 8), child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.fromLTRB(12, 12, 14, 12), child: Row(children: [
        Container(width: 40, height: 40, alignment: Alignment.center,
          decoration: BoxDecoration(color: t.withValues(alpha: 0.13), shape: BoxShape.circle),
          child: Text(initial, style: TextStyle(color: t, fontWeight: FontWeight.w700, fontSize: 16))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(line, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(
              value: progress!.clamp(0, 1), minHeight: 5, color: t, backgroundColor: t.withValues(alpha: 0.12))),
          ],
        ])),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          if (amount != null) Text(amount!, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          if (status != null) Padding(padding: const EdgeInsets.only(top: 3), child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: statusColor ?? theme.colorScheme.outline, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(status!, style: theme.textTheme.labelSmall?.copyWith(color: statusColor ?? theme.colorScheme.onSurfaceVariant)),
          ])),
        ]),
      ])),
    ));
  }
}

/// The tint per kind of item (calm rows and tiles share it).
Color kindTint(FinItem item) => item.isIncome ? const Color(0xFF1F6B45)
    : item.isInstallment ? const Color(0xFF9A4A12)
    : item.plan.kind == ObligationKind.card ? const Color(0xFF6B2F80) : const Color(0xFF244C73);
