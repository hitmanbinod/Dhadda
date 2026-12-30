import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../category_rules.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/shape.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/category_icon.dart';
import '../widgets/category_tile.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/form/form.dart';
import '../widgets/menu_icons.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/reorderable_toggle_list.dart';
import '../widgets/settings_row.dart';
import '../widgets/top_bar_action.dart';

/// Ordered note-contains -> category rules, stored per-device only.
class CategoryRulesScreen extends StatefulWidget {
  const CategoryRulesScreen({super.key});

  @override
  State<CategoryRulesScreen> createState() => _CategoryRulesScreenState();
}

class _CategoryRulesScreenState extends State<CategoryRulesScreen> {
  final _test = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _test.dispose();
    _scroll.dispose();
    super.dispose();
  }

  static String _typeLabel(CategoryRuleType type) => switch (type) {
    CategoryRuleType.any => 'Any type',
    CategoryRuleType.expense => 'Expense',
    CategoryRuleType.income => 'Income',
  };

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final rules = store.categoryRules;
    final matching = store.categoryRuleFor(_test.text, 'expense');

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('rules-back'),
              title: 'Auto-category rules',
              scrollController: _scroll,
              actions: [
                TopBarAction(
                  key: const Key('rules-add'),
                  icon: AppIcons.add,
                  tooltip: 'Add rule',
                  onPressed: () => _editRule(context, store, null),
                ),
              ],
            ),
            Expanded(
              child: rules.isEmpty
                  ? EmptyStateFill(
                      icon: AppIcons.sparkle,
                      title: 'No rules yet',
                      message: 'A word in a note picks the category.',
                      actionLabel: 'Add rule',
                      actionIcon: AppIcons.add,
                      onAction: () => _editRule(context, store, null),
                    )
                  : ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.screen,
                        Spacing.sm,
                        Spacing.screen,
                        Spacing.block,
                      ),
                      children: [
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: true,
                          itemCount: rules.length,
                          proxyDecorator: segmentProxyDecorator(
                            colors,
                            AppShape.of(context),
                            rules.length,
                          ),
                          onReorderItem: (oldIndex, newIndex) =>
                              store.reorderCategoryRule(oldIndex, newIndex),
                          itemBuilder: (context, index) => AppCardSegment(
                            key: ValueKey(rules[index].id),
                            first: index == 0,
                            last: index == rules.length - 1,
                            dividerIndent: kSettingsTextInset,
                            child: _row(context, store, colors, rules[index]),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: Spacing.sm),
                          child: Text(
                            'First match wins',
                            style: AppType.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                        const SettingsSectionTitle('Test'),
                        AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              FormSheetField(
                                fieldKey: const Key('rules-test'),
                                label: 'Note',
                                controller: _test,
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: Spacing.md),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  matching == null
                                      ? 'No matching rule'
                                      : 'Matches: '
                                            '${store.categoryOf(matching.categoryId).name}',
                                  style: AppType.body.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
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

  /// One rule: the category's own tile, the note text, "Food · Any type" and
  /// the on/off switch. A tap edits; Delete lives in the edit sheet.
  Widget _row(
    BuildContext context,
    ExpenseStore store,
    AppColors colors,
    CategoryRule rule,
  ) {
    final orphaned = !store.categories.any((c) => c.id == rule.categoryId);
    final category = store.categoryOf(rule.categoryId);
    final subtitle = orphaned
        ? 'Category deleted. Rule is off.'
        : '${category.name} · ${_typeLabel(rule.type)}';
    return InkWell(
      onTap: () => _editRule(context, store, rule),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.sm,
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: orphaned
                    ? SettingsIconBadge(AppIcons.sparkle, destructive: true)
                    : CategoryTile(category: category),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rule.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w500,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        color: orphaned
                            ? colors.expense
                            : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Semantics(
                toggled: rule.enabled && !orphaned,
                label: 'Use rule ${rule.text}',
                child: Switch(
                  key: Key('rule-switch-${rule.id}'),
                  value: rule.enabled && !orphaned,
                  onChanged: orphaned
                      ? null
                      : (v) => store.updateCategoryRule(
                          rule.id,
                          rule.copyWith(enabled: v),
                        ),
                ),
              ),
            ],
          ),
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
      ('any', 'Any type'),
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
      deleteKey: const Key('rule-delete'),
      onDelete: rule == null
          ? null
          : () => deleteCategoryRuleWithUndo(context, store, rule),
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
