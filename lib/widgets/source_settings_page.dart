import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/key_event_utils.dart';
import 'app_icon.dart';
import 'desktop_app_bar.dart';
import 'desktop_top_bar.dart';
import 'system_bottom_inset.dart';

/// Shared layout for the three source management pages in Settings.
class SourceSettingsPage extends StatelessWidget {
  const SourceSettingsPage({
    super.key,
    required this.title,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.addLabel,
    required this.onAdd,
    required this.itemCount,
    required this.itemBuilder,
    this.header,
    this.isLoading = false,
    this.actions = const [],
    this.embedded = false,
    this.desktopTwoColumn = false,
    this.showHeaderWhenEmpty = false,
  });

  static const double contentMaxWidth = 640;
  static const double twoColumnMaxWidth = 1120;

  final String title;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyDescription;
  final String addLabel;
  final VoidCallback? onAdd;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? header;
  final bool isLoading;
  final List<Widget> actions;
  final bool embedded;
  final bool desktopTwoColumn;
  final bool showHeaderWhenEmpty;

  Widget _padToContent(Widget sliver, {double vertical = 0, double? maxWidth}) {
    final limit = maxWidth ?? contentMaxWidth;
    return SliverLayoutBuilder(
      builder: (context, constraints) => SliverPadding(
        padding: EdgeInsets.symmetric(
          horizontal: 16 + math.max(0.0, (constraints.crossAxisExtent - limit) / 2),
          vertical: vertical,
        ),
        sliver: sliver,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inDesktopTopBar = !embedded && DesktopTopBarScope.isActive(context);
    final toolbar = CustomAppBar(
      pinned: true,
      title: Text(title),
      actions: [
        ...actions,
        if (itemCount > 0 && onAdd != null)
          IconButton(autofocus: true, tooltip: addLabel, onPressed: onAdd, icon: const AppIcon(Symbols.add_rounded)),
        if (Platform.isWindows && ((itemCount > 0 && onAdd != null) || actions.isNotEmpty)) const SizedBox(width: 12),
      ],
    );

    Widget buildDesktopActionSliver(double crossAxisExtent) {
      final useTwoColumns = desktopTwoColumn && crossAxisExtent >= 820;
      final limit = useTwoColumns ? twoColumnMaxWidth : contentMaxWidth;
      return _padToContent(
        SliverToBoxAdapter(
          child: Row(
            children: [
              if (itemCount > 0)
                Text(
                  '共 $itemCount 项',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              const Spacer(),
              ...actions,
              if (itemCount > 0 && onAdd != null) ...[
                if (actions.isNotEmpty) const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const AppIcon(Symbols.add_rounded, size: 17),
                  label: Text(addLabel),
                ),
              ],
            ],
          ),
        ),
        vertical: 14,
        maxWidth: limit,
      );
    }

    Widget buildListSliver(double crossAxisExtent) {
      final useTwoColumns = desktopTwoColumn && crossAxisExtent >= 820;
      if (!useTwoColumns) {
        return _padToContent(
          SliverList.separated(
            itemCount: itemCount + (header == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (header != null) {
                if (index == 0) return header!;
                return itemBuilder(context, index - 1);
              }
              return itemBuilder(context, index);
            },
            separatorBuilder: (_, _) => const SizedBox(height: 12),
          ),
          vertical: 16,
        );
      }

      final rowCount = (itemCount + 1) ~/ 2 + (header == null ? 0 : 1);
      return _padToContent(
        SliverList.separated(
          itemCount: rowCount,
          itemBuilder: (context, rowIndex) {
            if (header != null) {
              if (rowIndex == 0) return header!;
              rowIndex--;
            }
            final leftIndex = rowIndex * 2;
            final rightIndex = leftIndex + 1;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: itemBuilder(context, leftIndex)),
                const SizedBox(width: 14),
                Expanded(
                  child: rightIndex < itemCount ? itemBuilder(context, rightIndex) : const SizedBox.shrink(),
                ),
              ],
            );
          },
          separatorBuilder: (_, _) => const SizedBox(height: 14),
        ),
        vertical: 16,
        maxWidth: twoColumnMaxWidth,
      );
    }

    final scrollBody = SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          slivers: [
            if (!embedded && !inDesktopTopBar)
              toolbar
            else if (inDesktopTopBar && ((itemCount > 0 && onAdd != null) || actions.isNotEmpty))
              buildDesktopActionSliver(constraints.maxWidth),
            if (itemCount > 0)
              buildListSliver(constraints.maxWidth)
            else
              SliverFillRemaining(
                hasScrollBody: false,
                child: isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: showHeaderWhenEmpty && header != null ? 640 : 420),
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (showHeaderWhenEmpty && header != null) ...[
                                  header!,
                                  const SizedBox(height: 24),
                                ],
                                AppIcon(emptyIcon, size: 64, color: theme.colorScheme.outline),
                                const SizedBox(height: 16),
                                Text(emptyTitle, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                                const SizedBox(height: 8),
                                Text(
                                  emptyDescription,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (onAdd != null) ...[
                                  const SizedBox(height: 24),
                                  FilledButton.icon(
                                    autofocus: true,
                                    onPressed: onAdd,
                                    style: FilledButton.styleFrom(minimumSize: const Size(200, 52)),
                                    icon: const AppIcon(Symbols.add_rounded),
                                    label: Text(addLabel),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            const SliverSystemBottomInset(),
          ],
        ),
      ),
    );

    if (embedded) return scrollBody;

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) =>
          isTextEditingFocused() ? KeyEventResult.ignored : handleBackKeyNavigation(context, event),
      child: Scaffold(body: scrollBody),
    );
  }
}
