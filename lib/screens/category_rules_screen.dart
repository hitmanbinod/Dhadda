import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../category_rules.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/category_icon.dart';
import '../widgets/menu_icons.dart';
import '../widgets/page.dart';
import '../widgets/popup_menu.dart';

/// Ordered note-contains -> category rules, stored per-device only.
class CategoryRulesScreen extends StatefulWidget {
  const CategoryRulesScreen({super.key});

  @override
  State<CategoryRulesScreen> createState() => _CategoryRulesScreenState();
}

class _CategoryRulesScreenState extends State<CategoryRulesScreen> {
  final _test = TextEditingController();

  @override
  void dispose() {
    _test.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final gutter = pageInsets(context, vertical: 0).left;
    final matching = store.categoryRuleFor(
      _test.text,
      'expense',
    );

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
                    key: const Key('rules-back'),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.arrow_back, color: colors.textPrimary),
                  ),
                  const SizedBox(width: Spacing.xs),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Auto-category rules',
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
            Expanded(
              child: ListView(
                padding: pageInsets(context),
                children: [
                  Text(
                    'First match wins',
                    style: AppType.caption.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: Spacing.md),
                  if (store.categoryRules.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Spacing.xl),
                      child: Text(
                        'No rules',
                        style: AppType.body.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: store.categoryRules.length,
                      onReorderItem: (oldIndex, newIndex) =>
                          store.reorderCategoryRule(oldIndex, newIndex),
                      itemBuilder: (context, index) {
                        final rule = store.categoryRules[index];
                        final orphaned =
                            !store.categories.any((c) => c.id == rule.categoryId);
                        final category = store.categoryOf(rule.categoryId);
                        return ListTile(
                          key: ValueKey(rule.id),
                          onLongPress: () => _editRule(context, store, rule),
                          leading: ReorderableDragStartListener(
                            index: index,
                            child: SizedBox(
                              width: Sizes.minTap,
                              height: Sizes.minTap,
                              child: Icon(
                                Icons.drag_handle,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                          title: Text(
                            rule.text,
                            style: AppType.body.copyWith(
                              fontSize: 15,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            orphaned
                                ? 'Category deleted — rule disabled'
                                : '${category.name} · ${rule.type.name}',
                            style: AppType.caption.copyWith(
                              color: orphaned
                                  ? colors.expense
                                  : colors.textSecondary,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                key: Key('rule-switch-${rule.id}'),
                                value: rule.enabled && !orphaned,
                                onChanged: orphaned
                                    ? null
                                    : (v) => store.updateCategoryRule(
                                          rule.id,
                                          rule.copyWith(enabled: v),
                                        ),
                              ),
                              IconButton(
                                tooltip: 'Delete rule',
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: colors.expense,
                                ),
                                onPressed: () =>
                                    store.deleteCategoryRule(rule.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: Spacing.md),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const Key('rules-add'),
                      onPressed: () => _editRule(context, store, null),
                      icon: const Icon(Icons.add),
                      label: const Text('Add rule'),
                    ),
                  ),
                  const SizedBox(height: Spacing.xl),
                  Semantics(
                    header: true,
                    child: Text(
                      'Test a note',
                      style: AppType.captionStrong.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  TextField(
                    key: const Key('rules-test'),
                    controller: _test,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Note',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    matching == null
                        ? 'No matching rule'
                        : 'Matches: ${store.categoryOf(matching.categoryId).name}',
                    style: AppType.body.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Text(
                    'Local only',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editRule(
    BuildContext context,
    ExpenseStore store,
    CategoryRule? rule,
  ) async {
    final text = TextEditingController(text: rule?.text ?? '');
    String type = rule?.type.name ?? 'any';
    String categoryId = rule?.categoryId ?? '';
    if (categoryId.isEmpty && store.categories.isNotEmpty) {
      categoryId = store.categories.first.id;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(rule == null ? 'Add rule' : 'Edit rule'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: text,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Note contains',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: Spacing.md),
              const Text('Category'),
              const SizedBox(height: 4),
              InkWell(
                key: const Key('rule-category-picker'),
                onTap: () async {
                  final picked = await showPopupChoice<String>(
                    context: ctx,
                    items: [
                      for (final c in store.categories)
                        PopupItem(
                          icon: renderIcon(c.iconData),
                          label: c.name,
                          selected: c.id == categoryId,
                          onTap: () => Navigator.of(ctx).pop(c.id),
                        ),
                    ],
                  );
                  if (picked != null) setD(() => categoryId = picked);
                },
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.of(ctx).cardBorder),
                  ),
                  child: Row(
                    children: [
                      CategoryIcon(
                        category: store.categoryOf(categoryId),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(store.categoryOf(categoryId).name)),
                      const Icon(Icons.keyboard_arrow_down, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Spacing.md),
              const Text('Applies to'),
              const SizedBox(height: 4),
              InkWell(
                key: const Key('rule-type-picker'),
                onTap: () async {
                  const choices = [
                    ('any', 'Any'),
                    ('expense', 'Expense'),
                    ('income', 'Income'),
                  ];
                  final picked = await showPopupChoice<String>(
                    context: ctx,
                    items: [
                      for (final (value, label) in choices)
                        PopupItem(
                          icon: menuTypeIcon(value),
                          label: label,
                          selected: value == type,
                          onTap: () => Navigator.of(ctx).pop(value),
                        ),
                    ],
                  );
                  if (picked != null) setD(() => type = picked);
                },
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.of(ctx).cardBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(menuTypeIcon(type), size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          type == 'any'
                              ? 'Any'
                              : type == 'expense'
                              ? 'Expense'
                              : 'Income',
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (text.text.trim().length < 2) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (rule == null) {
      await store.addCategoryRule(
        text: text.text,
        categoryId: categoryId,
        type: type,
      );
    } else {
      await store.updateCategoryRule(
        rule.id,
        rule.copyWith(
          text: normalizeRuleText(text.text),
          categoryId: categoryId,
          type: CategoryRuleType.values.firstWhere(
            (t) => t.name == type,
            orElse: () => CategoryRuleType.any,
          ),
        ),
      );
    }
  }
}
