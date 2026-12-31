// The ten everyday categories, and what an older install receives once.
import 'dart:convert';

import 'package:expense/models.dart';
import 'package:expense/store.dart';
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
      'Bills',
      'Health',
      'Education',
      'Fun',
      'Other',
    ]);
  });

  test('an older install: Food is renamed, two join, nothing else moves', () async {
    final store = await open([
      cat('food', 'Food'),
      cat('fuel', 'Fuel'),
      cat('other', 'Other'),
    ]);
    expect(names(store), ['Food & Drinks', 'Fuel', 'Education', 'Fun', 'Other']);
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
    expect(names(store), ['Khana', 'Fuel', 'education', 'Fun', 'Other']);
  });

  test('one deleted afterwards does not come back', () async {
    final store = await open([cat('fuel', 'Fuel'), cat('other', 'Other')]);
    await store.deleteCategory('fun');
    final again = ExpenseStore();
    await again.load();
    expect(names(again), ['Fuel', 'Education', 'Other']);
  });
}
