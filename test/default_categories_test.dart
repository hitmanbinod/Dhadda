// The ten everyday categories, and what an older install receives once.
import 'dart:convert';

import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Category cat(String id, String name, {String type = 'expense'}) => Category(
    id: id,
    name: name,
    icon: 0xe532,
    color: 0xFF123456,
    budget: 50,
    type: type,
  );

  Future<ExpenseStore> open(List<Category> saved) async {
    SharedPreferences.setMockInitialValues({
      'expense_cats_v1': jsonEncode([for (final c in saved) c.toJson()]),
    });
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  List<String> names(ExpenseStore s) => [
    for (final c in s.categoriesOf('expense')) c.name,
  ];

  test('a new install starts with ten, Other last', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    expect(names(store), [
      'Food & Drinks',
      'Travel',
      'Fuel',
      'Rent',
      'Shopping',
      'Bills & Utilities',
      'Health',
      'Education',
      'Groceries',
      'Other',
    ]);
  });

  test('an older install: Food is renamed, two join, nothing else moves', () async {
    final store = await open([
      cat('food', 'Food'),
      cat('fuel', 'Fuel'),
      cat('other', 'Other'),
    ]);
    expect(names(store), [
      'Food & Drinks',
      'Fuel',
      'Education',
      'Groceries',
      'Other',
    ]);
    final food = store.categories.first;
    expect([food.id, food.icon, food.color, food.budget], [
      'food',
      0xe532,
      0xFF123456,
      50,
    ]);
  });

  test('a renamed Food and an own Education are left alone', () async {
    final store = await open([
      cat('food', 'Khana'),
      cat('fuel', 'Fuel'),
      cat('mine', 'education'),
      cat('other', 'Other'),
    ]);
    expect(names(store), ['Khana', 'Fuel', 'education', 'Groceries', 'Other']);
  });

  test('Health is crimson, also where the old green is stored', () async {
    final seed = defaultCategories().firstWhere((c) => c.id == 'health');
    expect(seed.shownColor, kHealthCrimson);
    Category stored(String id, int color) =>
        Category(id: id, name: id, icon: 0xe25b, color: color);
    final old = stored('health', 0xFF2E7D32);
    expect(old.shownColor, kHealthCrimson);
    // Only drawn: what is stored, sent and backed up stays.
    expect(old.toJson()['color'], 0xFF2E7D32);
    expect(stored('mine', 0xFF2E7D32).shownColor, 0xFF2E7D32);
    expect(stored('health', 0xFF1565C0).shownColor, 0xFF1565C0);
    // Green picked by hand stays green.
    final picked = pickedCategoryColor('health', 0xFF2E7D32);
    expect(stored('health', picked).shownColor, picked);
    expect(pickedCategoryColor('food', 0xFF2E7D32), 0xFF2E7D32);
  });

  test('Health is drawn as a plus; a heart picked by hand stays', () {
    Category health(IconData icon) =>
        Category(id: 'health', name: 'Health', icon: icon.codePoint, color: 1);
    final seed = defaultCategories().firstWhere((c) => c.id == 'health');
    expect(seed.iconData, Icons.add);
    expect(health(Icons.favorite).iconData, Icons.add);
    expect(health(Icons.favorite).icon, Icons.favorite.codePoint);
    expect(health(Icons.favorite_border).iconData, isNot(Icons.add));
    // The picker has no heart that would turn into a plus.
    expect(
      kCategoryIconPages.expand((page) => page).map((i) => i.codePoint),
      isNot(contains(Icons.favorite.codePoint)),
    );
  });

  group('an install of 1.17.0 to 1.19.0', () {
    Txn spent(String category) => Txn(
      id: 't1',
      type: 'expense',
      amount: 100,
      categoryId: category,
      date: 1,
      note: '',
    );

    Future<ExpenseStore> openDone(
      List<Category> saved, {
      List<Txn> entries = const [],
    }) async {
      SharedPreferences.setMockInitialValues({
        'expense_cats_v1': jsonEncode([for (final c in saved) c.toJson()]),
        'expense_txns_v1': jsonEncode([for (final t in entries) t.toJson()]),
        'expense_default_categories_v2': 1,
      });
      final store = ExpenseStore();
      await store.load();
      return store;
    }

    test('an unused Fun becomes Groceries, Bills gets its longer name, '
        'once', () async {
      final store = await openDone([
        cat('fuel', 'Fuel'),
        cat('bills', 'Bills'),
        funDefault(),
        cat('other', 'Other'),
      ]);
      const now = ['Fuel', 'Bills & Utilities', 'Groceries', 'Other'];
      expect(names(store), now);
      expect(store.categories[1].budget, 50);
      await store.updateCategory('bills', name: 'Bills');
      final again = ExpenseStore();
      await again.load();
      expect(names(again), ['Fuel', 'Bills', 'Groceries', 'Other']);
    });

    test('a Fun with entries stays, with them in it', () async {
      final store = await openDone(
        [cat('fuel', 'Fuel'), funDefault(), cat('other', 'Other')],
        entries: [spent('fun')],
      );
      expect(names(store), ['Fuel', 'Fun', 'Groceries', 'Other']);
      expect(store.transactions.single.categoryId, 'fun');
    });

    test('a changed Fun stays', () async {
      final store = await openDone([
        cat('fuel', 'Fuel'),
        cat('fun', 'Fun'),
        cat('other', 'Other'),
      ]);
      expect(names(store), ['Fuel', 'Fun', 'Groceries', 'Other']);
    });

    test('own Groceries, own name for Bills: nothing changes', () async {
      final store = await openDone([
        cat('fuel', 'Fuel'),
        cat('bills', 'Ghar'),
        funDefault(),
        cat('mine', 'groceries'),
        cat('other', 'Other'),
      ]);
      expect(names(store), ['Fuel', 'Ghar', 'Fun', 'groceries', 'Other']);
    });

    test('a deleted Education does not come back', () async {
      final store = await openDone([cat('fuel', 'Fuel'), cat('other', 'Other')]);
      expect(names(store), ['Fuel', 'Groceries', 'Other']);
    });
  });

  test('one deleted afterwards does not come back', () async {
    final store = await open([cat('fuel', 'Fuel'), cat('other', 'Other')]);
    await store.deleteCategory('groceries');
    final again = ExpenseStore();
    await again.load();
    expect(names(again), ['Fuel', 'Education', 'Other']);
  });
}
