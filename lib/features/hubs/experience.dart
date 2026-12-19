import 'package:onespace/theme/space_icon.dart';

import 'dart:ui' show DisplayFeatureType;

import 'package:material_ui/material_ui.dart';
import 'package:onespace/l10n/phrases.dart';

/// Visual order is independent of existing IndexedStack slots and event keys.
enum HomeDestination {
  today(0, 'today', 'Today', Icons.home_outlined, Icons.home_rounded),
  plan(
    2,
    'coordinate',
    'Plan',
    Icons.calendar_today_outlined,
    Icons.calendar_today,
  ),
  connect(3, 'connect', 'Connect', Icons.favorite_border, Icons.favorite),
  library(
    1,
    'remember',
    'Library',
    Icons.photo_library_outlined,
    Icons.photo_library,
  );

  const HomeDestination(
    this.slot,
    this.event,
    this.title,
    this.icon,
    this.selectedIcon,
  );
  final int slot;
  final String event;
  final String title;
  final IconData icon;
  final IconData selectedIcon;
}

/// Only the counts and links needed by Connect, taken from the authenticated
/// Today response. Never put letter text, feelings or drafts in a second cache.
typedef ConnectionSummary = ({int unread, String? requestId});

/// The body spans both sides of a book-style fold. The leading pane is
/// measured from the safe start edge, before its 16 dp content inset.
class HomeFold extends InheritedWidget {
  const HomeFold({
    super.key,
    required this.startWidth,
    required this.gap,
    required super.child,
  });
  final double startWidth;
  final double gap;

  static Rect? verticalHinge(MediaQueryData media) {
    for (final feature in media.displayFeatures) {
      if (feature.type != DisplayFeatureType.hinge &&
          feature.type != DisplayFeatureType.fold) {
        continue;
      }
      final bounds = feature.bounds;
      if (bounds.height > bounds.width &&
          bounds.left >= 300 + media.padding.left &&
          media.size.width - bounds.right >= 300 + media.padding.right) {
        return bounds;
      }
    }
    return null;
  }

  @override
  bool updateShouldNotify(HomeFold oldWidget) =>
      oldWidget.startWidth != startWidth || oldWidget.gap != gap;
}

/// A single scroll surface keeps pull-to-refresh and traversal predictable.
/// Phones read from the lead through the supporting section. Larger windows
/// display those sections alongside each other, respecting actual pane width.
class HomePanes extends StatelessWidget {
  const HomePanes({super.key, required this.lead, required this.support});
  final Widget lead;
  final Widget support;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final geometry = context.dependOnInheritedWidgetOfExactType<HomeFold>();
      final fold = geometry != null && geometry.startWidth > 0
          ? geometry
          : null;
      final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
      if (fold == null && box.maxWidth < (largeText ? 810 : 590)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [lead, const SizedBox(height: 16), support],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fold == null)
            Expanded(flex: 11, child: lead)
          else
            SizedBox(width: fold.startWidth - 32, child: lead),
          SizedBox(width: fold == null ? 20 : fold.gap + 32),
          Expanded(flex: 10, child: support),
        ],
      );
    },
  );
}

class HomeHeading extends StatelessWidget {
  const HomeHeading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fold = context.dependOnInheritedWidgetOfExactType<HomeFold>();
    final width = fold != null && fold.startWidth > 0
        ? fold.startWidth - 32
        : double.infinity;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.headlineMedium),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class HomeSection extends StatelessWidget {
  const HomeSection({
    super.key,
    required this.heading,
    required this.children,
    this.emphasis,
  });
  final String heading;
  final List<Widget> children;
  final Color? emphasis;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = emphasis;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: tone == null
          ? null
          : Color.alphaBlend(
              tone.withValues(alpha: .075),
              theme.cardTheme.color ?? theme.colorScheme.surface,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 6),
            child: Semantics(
              header: true,
              child: Text(heading, style: theme.textTheme.titleMedium),
            ),
          ),
          ...children,
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// No fixed row height. Titles and supporting labels wrap at large type sizes.
class HomeAction extends StatelessWidget {
  const HomeAction({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.detail,
    this.color,
    this.count,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final String? detail;
  final Color? color;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = color ?? theme.colorScheme.primary;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: .105),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: SpaceIcon(icon, size: 22, color: tone),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (detail != null)
                      Text(
                        detail!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(
                  MaterialLocalizations.of(context).formatDecimal(count!),
                  style: theme.textTheme.labelLarge,
                ),
              ],
              const SizedBox(width: 4),
              SpaceIcon(
                Icons.arrow_forward_ios_rounded,
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeCallToAction extends StatelessWidget {
  const HomeCallToAction({
    super.key,
    required this.icon,
    required this.title,
    required this.action,
    required this.onPressed,
    this.color,
  });
  final IconData icon;
  final String title;
  final String action;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = color ?? theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: tone,
              foregroundColor:
                  ThemeData.estimateBrightnessForColor(tone) == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
            icon: SpaceIcon(icon),
            label: Text(tt(action)),
          ),
        ],
      ),
    );
  }
}
