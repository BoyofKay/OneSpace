import 'package:onespace/theme/space_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

import 'airports.dart';

/// R67: picks an airport and stores its 3-letter code (as Google Flights does).
class AirportField extends StatefulWidget {
  const AirportField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon = Icons.flight_takeoff_outlined,
  });
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final IconData icon;
  @override
  State<AirportField> createState() => _AirportFieldState();
}

class _AirportFieldState extends State<AirportField> {
  @override
  void initState() {
    super.initState();
    Airports.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> pick() async {
    final all = await Airports.load();
    if (!mounted) return;
    final code = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _AirportSheet(all: all, title: widget.label),
    );
    if (mounted && code != null) widget.onChanged(code);
  }

  @override
  Widget build(BuildContext context) {
    final v = (widget.value ?? '').trim();
    final known = Airports.byCode(v);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: pick,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: widget.label,
            prefixIcon: SpaceIcon(widget.icon),
            suffixIcon: v.isEmpty
                ? const SpaceIcon(Icons.search)
                : IconButton(
                    tooltip: tt('Clear'),
                    icon: const SpaceIcon(Icons.close),
                    onPressed: () => widget.onChanged(null),
                  ),
          ),
          child: v.isEmpty
              ? Text(
                  tt('Choose an airport'),
                  style: TextStyle(color: Theme.of(context).hintColor),
                )
              : Text(
                  known?.short ?? v,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
        ),
      ),
    );
  }
}

class _AirportSheet extends StatefulWidget {
  const _AirportSheet({required this.all, required this.title});
  final List<Airport> all;
  final String title;
  @override
  State<_AirportSheet> createState() => _AirportSheetState();
}

class _AirportSheetState extends State<_AirportSheet> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final hits = Airports.search(widget.all, query, limit: 30);
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              TextField(
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  labelText: widget.title,
                  prefixIcon: const SpaceIcon(Icons.search),
                  hintText: OneSpacePhrases.arabic
                      ? 'المدينة أو المطار أو الرمز'
                      : 'City, airport or code',
                ),
              ),
              const SizedBox(height: 12),
              if (query.trim().isEmpty)
                Text(tt('Type a city, an airport or its 3-letter code.'))
              else if (hits.isEmpty)
                Text(tt('No airport found.'))
              else
                for (final a in hits)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text(
                      a.code,
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    title: Text(a.city.isEmpty ? a.name : a.city),
                    subtitle: Text(
                      [
                        if (a.city.isNotEmpty && a.name != a.city) a.name,
                        a.country,
                      ].join(' · '),
                    ),
                    onTap: () => Navigator.pop(context, a.code),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// R67: a small number with − and + (passengers, bags).
class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 9,
    this.icon,
    this.help,
  });
  final String label;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  final IconData? icon;
  final String? help;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final labelBlock = Row(
      children: [
        if (icon != null) ...[
          SpaceIcon(icon, size: 21, color: c.primary),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tt(label), style: theme.textTheme.titleMedium),
              if (help != null)
                Text(tt(help!), style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
    final controls = DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tt('Less'),
            icon: const SpaceIcon(Icons.remove, size: 18),
            onPressed: value > min ? () => onChanged(value - 1) : null,
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 30),
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              child: Text(
                MaterialLocalizations.of(context).formatDecimal(value),
                key: ValueKey(value),
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: tt('More'),
            icon: const SpaceIcon(Icons.add, size: 18),
            onPressed: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, box) =>
            box.maxWidth < 290 ||
                MediaQuery.textScalerOf(context).scale(16) > 22
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [labelBlock, const SizedBox(height: 6), controls],
              )
            : Row(
                children: [
                  Expanded(child: labelBlock),
                  controls,
                ],
              ),
      ),
    );
  }
}
