import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/key_event_utils.dart';
import 'app_icon.dart';
import 'desktop_app_bar.dart';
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
  });

  static const double contentMaxWidth = 640;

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

  Widget _padToContent(Widget sliver, {double vertical = 0}) {
    return SliverLayoutBuilder(
      builder: (context, constraints) => SliverPadding(
        padding: EdgeInsets.symmetric(
          horizontal: 16 + math.max(0.0, (constraints.crossAxisExtent - contentMaxWidth) / 2),
          vertical: vertical,
        ),
        sliver: sliver,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) =>
          isTextEditingFocused() ? KeyEventResult.ignored : handleBackKeyNavigation(context, event),
      child: Scaffold(
        body: SafeArea(
          top: false,
          bottom: false,
          child: CustomScrollView(
            slivers: [
              toolbar,
              if (itemCount > 0)
                _padToContent(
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
                )
              else
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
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
      ),
    );
  }
}
