import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../category_rules.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/category_icon.dart';
import '../widgets/form/form.dart';
import '../widgets/menu_icons.dart';
import '../widgets/page.dart';
import '../widgets/delete.dart';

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
    final matching = store.categoryRuleFor(_test.text, 'expense');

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
                    icon: Icon(AppIcons.back, color: colors.textPrimary),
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
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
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
                        final orphaned = !store.categories.any(
                          (c) => c.id == rule.categoryId,
                        );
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
                                AppIcons.dragHandle,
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
                                  AppIcons.delete,
                                  color: colors.expense,
                                ),
                                onPressed: () => deleteCategoryRuleWithUndo(
                                  context,
                                  store,
                                  rule,
                                ),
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
                      icon: const Icon(AppIcons.add),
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
                    style: AppType.body.copyWith(color: colors.textSecondary),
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
    String categoryId = rule?.categoryId ?? '';
    if (categoryId.isEmpty && store.categories.isNotEmpty) {
      categoryId = store.categories.first.id;
    }
    String type = rule?.type.name ?? 'any';
    const typeChoices = [
      ('any', 'Any'),
      ('expense', 'Expense'),
      ('income', 'Income'),
    ];
    final choice = await showFormSheet(
      context,
      title: rule == null ? 'New rule' : 'Edit rule',
      namePlaceholder: '',
      nameLabel: 'Note contains',
      nameMinLength: 2,
      initialName: rule?.text ?? '',
      nameKey: const Key('rule-text'),
      iconSet: FormIconSet.none,
      cta: rule == null ? 'Create' : 'Save',
      pickers: [
        FormSheetPicker(
          id: 'category',
          label: 'Category',
          initialValue: categoryId,
          fieldKey: const Key('rule-category-picker'),
          options: [
            for (final c in store.categories)
              FormSheetPickerOption(
                value: c.id,
                label: c.name,
                iconWidget: CategoryIcon(
                  category: c,
                  size: DesignTokens.menuIcon,
                  color: c.colorValue,
                ),
              ),
          ],
        ),
        FormSheetPicker(
          id: 'type',
          label: 'Applies to',
          initialValue: type,
          fieldKey: const Key('rule-type-picker'),
          options: [
            for (final (value, label) in typeChoices)
              FormSheetPickerOption(
                value: value,
                label: label,
                icon: menuTypeIcon(value),
              ),
          ],
        ),
      ],
    );
    if (choice == null || !mounted) return;
    final pickedCategory = choice.pickers['category'] ?? categoryId;
    final pickedType = choice.pickers['type'] ?? type;
    if (rule == null) {
      await store.addCategoryRule(
        text: choice.name,
        categoryId: pickedCategory,
        type: pickedType,
      );
    } else {
      await store.updateCategoryRule(
        rule.id,
        rule.copyWith(
          text: normalizeRuleText(choice.name),
          categoryId: pickedCategory,
          type: CategoryRuleType.values.firstWhere(
            (t) => t.name == pickedType,
            orElse: () => CategoryRuleType.any,
          ),
        ),
      );
    }
  }
}
