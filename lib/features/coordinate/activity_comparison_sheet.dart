import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';
import 'package:onespace/theme/space_design.dart';
import 'package:onespace/theme/space_icon.dart';

import 'activity_comparison_matrix.dart';

/// Each choice keeps its title, evidence and action in one column. Narrow
/// screens and larger font settings can scroll the table in both directions.
class ActivityComparisonSheet extends StatelessWidget {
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
                onTap: () => onOpenSource(option.sourceUrl),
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
    final labelWidth = (scaler.scale(14) * 7).clamp(90.0, 145.0);
    final minimumWidth = (scaler.scale(14) * 8).clamp(112.0, 212.0);
    final count = matrix.columns.length;
    if (count == 0) {
      return Text(tt('Add two or more options before comparing.'));
    }
    Widget label(String text) => _cell(
      Text(
        tt(text),
        style: theme.textTheme.labelMedium?.copyWith(color: d.sub),
      ),
    );
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .84,
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final optionWidth = ((bounds.maxWidth - labelWidth) / count).clamp(
              minimumWidth,
              double.infinity,
            );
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
                        if (labelWidth + minimumWidth * count >
                                bounds.maxWidth ||
                            matrix.rows.any((row) => row.key == 'price')) ...[
                          const SizedBox(height: 4),
                          Text(
                            tt(
                              labelWidth + minimumWidth * count >
                                      bounds.maxWidth
                                  ? 'Swipe sideways to see every candidate. Prices are manually recorded, not live.'
                                  : 'Prices are manually recorded, not live.',
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Table(
                      columnWidths: {0: FixedColumnWidth(labelWidth)},
                      defaultColumnWidth: FixedColumnWidth(optionWidth),
                      defaultVerticalAlignment:
                          TableCellVerticalAlignment.middle,
                      border: TableBorder(
                        horizontalInside: BorderSide(color: d.line),
                      ),
                      children: [
                        TableRow(
                          decoration: BoxDecoration(color: d.tint('blue')),
                          children: [
                            label('Compare by'),
                            for (final option in matrix.columns)
                              _optionHeader(option),
                          ],
                        ),
                        for (final row in matrix.rows)
                          TableRow(
                            children: [
                              label(
                                row.key == 'price'
                                    ? 'Price (observed)'
                                    : row.label,
                              ),
                              for (final option in matrix.columns)
                                _cell(
                                  Text(
                                    matrix.value(row.key, option),
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                            ],
                          ),
                        TableRow(
                          children: [
                            label('Opinions'),
                            for (final option in matrix.columns)
                              _cell(
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${tt('You')} ${_opinion(option.myOpinion)}',
                                    ),
                                    if (shared)
                                      Text(
                                        '${tt('Partner')} ${_opinion(option.partnerOpinion)}',
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        TableRow(
                          children: [
                            const SizedBox.shrink(),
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
                                    onChoose(option.id);
                                  },
                                  child: Text(
                                    tt('Choose'),
                                    semanticsLabel:
                                        '${tt('Choose')} ${option.title}',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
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
