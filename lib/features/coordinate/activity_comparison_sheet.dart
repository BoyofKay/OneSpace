import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import 'activity_comparison_matrix.dart';

/// One horizontal viewport keeps the title, evidence and Choose link for each
/// option together. The criteria stay at the leading edge while swiping.
class ActivityComparisonSheet extends StatefulWidget {
  const ActivityComparisonSheet({
    super.key,
    required this.matrix,
    required this.onChoose,
    required this.onOpenSource,
    this.shared = true,
  });

  final ActivityComparisonMatrix matrix;
  final void Function(String optionId) onChoose;
  final void Function(String url) onOpenSource;
  final bool shared;

  @override
  State<ActivityComparisonSheet> createState() =>
      _ActivityComparisonSheetState();
}

class _ActivityComparisonSheetState extends State<ActivityComparisonSheet> {
  final _horizontal = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  String _opinion(int? value) => switch (value) {
    1 => '👍',
    -1 => '👎',
    _ => '—',
  };

  Widget _optionHeader(ActivityComparisonColumn option) {
    final hasSource = option.sourceUrl.isNotEmpty;
    final header = Row(
      children: [
        Expanded(
          child: Text(
            option.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        if (hasSource) ...[
          const SizedBox(width: 4),
          const SpaceIcon(Icons.open_in_new, size: 16),
        ],
      ],
    );
    return Semantics(
      header: true,
      child: hasSource
          ? Tooltip(
              message: tt('Open source'),
              child: InkWell(
                onTap: () => widget.onOpenSource(option.sourceUrl),
                child: _cell(header),
              ),
            )
          : _cell(header),
    );
  }

  Widget _cell(Widget child) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Align(alignment: AlignmentDirectional.centerStart, child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = SpaceDesign.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final matrix = widget.matrix;
    final count = matrix.columns.length;
    if (count == 0) {
      return Text(tt('Add two or more options before comparing.'));
    }
    final hasPrice = matrix.rows.any((row) => row.key == 'price');
    final hint = OneSpacePhrases.arabic
        ? 'اسحب أفقيًا لمقارنة الخيارات.'
        : 'Swipe sideways to compare options.';
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .84,
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final labelWidth = math.min(
              scaler.scale(14) * 7.2,
              bounds.maxWidth * .34,
            );
            final available = bounds.maxWidth - labelWidth;
            // Leave the next option in view. Even a two-option comparison can
            // pan, and the last option always fits beside the pinned labels.
            final minWidth = scaler.scale(14) * 13.5;
            final optionWidth = count == 1
                ? available
                : math
                      .max(minWidth, available / (count - .3))
                      .clamp(0.0, available);
            final headerColor = Color.alphaBlend(d.tint('blue'), d.nav);

            TableRow row(
              String? label,
              List<Widget> values, {
              bool header = false,
            }) {
              return TableRow(
                decoration: header ? BoxDecoration(color: headerColor) : null,
                children: [
                  Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Row(
                        children: [
                          for (final value in values)
                            SizedBox(width: optionWidth, child: value),
                        ],
                      ),
                      for (int i = 1; i < count; i++)
                        PositionedDirectional(
                          start: i * optionWidth,
                          top: 0,
                          bottom: 0,
                          width: 1,
                          child: IgnorePointer(
                            child: ColoredBox(color: d.line),
                          ),
                        ),
                    ],
                  ),
                  AnimatedBuilder(
                    animation: _horizontal,
                    builder: (context, child) {
                      final offset = _horizontal.hasClients
                          ? _horizontal.offset
                          : 0.0;
                      return Transform.translate(
                        offset: Offset(d.rtl ? -offset : offset, 0),
                        child: child,
                      );
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: header ? headerColor : d.paper,
                        border: BorderDirectional(
                          end: BorderSide(color: d.line),
                        ),
                      ),
                      child: label == null
                          ? const SizedBox.shrink()
                          : _cell(
                              Text(
                                tt(label),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: d.sub,
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              );
            }

            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      14,
                      4,
                      14,
                      12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${tt('Compare')} ${MaterialLocalizations.of(context).formatDecimal(count)} ${tt('options')}',
                          style: d.title(21),
                        ),
                        if (count > 1 || hasPrice) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (count > 1) hint,
                              if (hasPrice)
                                tt('Prices are manually recorded, not live.'),
                            ].join(' '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Scrollbar(
                    controller: _horizontal,
                    thumbVisibility: count > 1,
                    child: SingleChildScrollView(
                      controller: _horizontal,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Table(
                        // Paint the leading label last so it masks the content
                        // passing underneath. Each option row keeps its own RTL
                        // direction and the original option order.
                        textDirection: d.rtl
                            ? TextDirection.ltr
                            : TextDirection.rtl,
                        columnWidths: {1: FixedColumnWidth(labelWidth)},
                        defaultColumnWidth: FixedColumnWidth(
                          optionWidth * count,
                        ),
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.intrinsicHeight,
                        border: TableBorder(
                          horizontalInside: BorderSide(color: d.line),
                        ),
                        children: [
                          row('Compare by', [
                            for (final option in matrix.columns)
                              _optionHeader(option),
                          ], header: true),
                          for (final criterion in matrix.rows)
                            row(
                              criterion.key == 'price'
                                  ? 'Price (observed)'
                                  : criterion.label,
                              [
                                for (final option in matrix.columns)
                                  _cell(
                                    Text(
                                      matrix.value(criterion.key, option),
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                              ],
                            ),
                          row('Opinions', [
                            for (final option in matrix.columns)
                              _cell(
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${tt('You')} ${_opinion(option.myOpinion)}',
                                    ),
                                    if (widget.shared)
                                      Text(
                                        '${tt('Partner')} ${_opinion(option.partnerOpinion)}',
                                      ),
                                  ],
                                ),
                              ),
                          ]),
                          row(null, [
                            for (final option in matrix.columns)
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: d.link,
                                    minimumSize: const Size(48, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    widget.onChoose(option.id);
                                  },
                                  child: Text(
                                    tt('Choose'),
                                    semanticsLabel:
                                        '${tt('Choose')} ${option.title}',
                                  ),
                                ),
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
