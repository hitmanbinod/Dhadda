import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../insight_layout.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/page.dart';

/// Pushed Insights editor: drag to reorder, switch cards on or off. Every
/// change is persisted through the store, so the page behind it updates live.
class EditInsightsScreen extends StatelessWidget {
  const EditInsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final gutter = pageInsets(context, vertical: 0).left;
    final layout = store.insightLayout;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                gutter - Spacing.sm,
                Spacing.sm,
                gutter,
                0,
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('edit-insights-back'),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back, color: colors.textPrimary),
                  ),
                  const SizedBox(width: Spacing.xs),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Customize insights',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.largeTitle.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, Spacing.xs, gutter, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Drag to reorder. Changes apply to Insights immediately.',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ),
            ),
            const SizedBox(height: Spacing.md),
            Expanded(
              child: ReorderableListView.builder(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Spacing.sm),
                buildDefaultDragHandles: false,
                itemCount: layout.length,
                proxyDecorator: (child, index, animation) => Material(
                  color: Colors.transparent,
                  elevation: 4,
                  borderRadius: Radii.cardRadius,
                  shadowColor: Colors.black.withValues(alpha: 0.3),
                  child: child,
                ),
                onReorderItem: (oldIndex, newIndex) => store.setInsightLayout(
                  moveInsightCard(layout, oldIndex, newIndex),
                ),
                itemBuilder: (context, index) {
                  final setting = layout[index];
                  const radius = Radius.circular(Radii.cardLarge);
                  final border = BorderSide(color: colors.cardBorder);
                  return Container(
                    key: ValueKey('edit-insight-${setting.card.id}'),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.vertical(
                        top: index == 0 ? radius : Radius.zero,
                        bottom: index == layout.length - 1
                            ? radius
                            : Radius.zero,
                      ),
                      border: Border(
                        left: border,
                        right: border,
                        top: index == 0 ? border : BorderSide.none,
                        bottom: index == layout.length - 1
                            ? border
                            : BorderSide.none,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Spacing.xs,
                            Spacing.sm,
                            Spacing.sm,
                            Spacing.sm,
                          ),
                          child: Row(
                            children: [
                              Semantics(
                                label: 'Reorder ${setting.card.title}',
                                button: true,
                                child: ReorderableDragStartListener(
                                  index: index,
                                  child: SizedBox(
                                    width: Sizes.minTap,
                                    height: Sizes.minTap,
                                    child: Icon(
                                      Icons.drag_handle,
                                      size: 22,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: Spacing.xs),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      setting.card.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.title.copyWith(
                                        fontSize: 15,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      setting.card.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.caption.copyWith(
                                        fontSize: 12,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: Spacing.xs),
                              Switch(
                                key: Key(
                                  'edit-insight-switch-${setting.card.id}',
                                ),
                                value: setting.visible,
                                onChanged: (value) {
                                  final next = [...store.insightLayout];
                                  next[index] =
                                      next[index].copyWith(visible: value);
                                  store.setInsightLayout(next);
                                },
                              ),
                            ],
                          ),
                        ),
                        if (index != layout.length - 1)
                          Divider(height: 1, thickness: 1, color: colors.hairline),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                Spacing.sm,
                gutter,
                Spacing.lg,
              ),
              child: SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  key: const Key('edit-insights-reset'),
                  onPressed: () {
                    store.resetInsightLayout();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Insights reset to default.')),
                    );
                  },
                  icon: const Icon(Icons.restart_alt, size: 20),
                  label: const Text('Reset to default'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
