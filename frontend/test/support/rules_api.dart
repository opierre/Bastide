import 'package:bastide/core/api/api_client.dart';
import 'package:bastide/features/categories/domain/category.dart';
import 'package:bastide/features/rules/domain/rule.dart';

import 'fake_api.dart';
import 'transactions_api.dart' show categoryJson;

/// A [Rule] as `/rules` sends it.
Map<String, dynamic> ruleJson(Rule rule) => {
  'id': rule.id,
  'priority': rule.priority,
  'match_field': rule.matchField.wire,
  'match_type': rule.matchType.wire,
  'pattern': rule.pattern,
  'category_id': rule.categoryId,
  'enabled': rule.enabled,
  'applies_from': wireDay(rule.appliesFrom),
  'logo_updated_at': rule.logoUpdatedAt?.toIso8601String(),
  'created_at': rule.createdAt.toIso8601String(),
};

/// The `/categories` and `/rules` endpoints over in-memory lists: creating,
/// editing and deleting change what the next read returns.
class RulesApi {
  RulesApi(
    this.api, {
    List<AppCategory> categories = const [],
    List<Rule> rules = const [],
    Map<String, int> matchCounts = const {},
    int applyCount = 0,
    bool failCategories = false,
    bool failRules = false,
  }) : categories = [for (final c in categories) categoryJson(c)],
       rules = [for (final r in rules) ruleJson(r)] {
    api.on('GET', '/categories', (_) {
      if (failCategories) throw _failure;
      return this.categories;
    });
    api.on('POST', '/categories', (call) {
      final created = {
        'id': 'new-${this.categories.length + 1}',
        'user_id': 'u1',
        'is_system': false,
        'parent_id': null,
        ...call.json,
      };
      this.categories.add(created);
      return created;
    });
    api.on('PATCH', '/categories/:id', (call) {
      return _category(call.params['id']!)..addAll(call.json);
    });
    api.on('DELETE', '/categories/:id', (call) {
      final id = call.params['id']!;
      final gone = {
        for (final c in this.categories)
          if (c['id'] == id || c['parent_id'] == id) c['id'],
      };
      this.categories.removeWhere((c) => gone.contains(c['id']));
      // Like the backend: the rules filing into them move to the replacement,
      // or go too without one.
      final replacement = call.query?['replacement_id'];
      if (replacement == null) {
        this.rules.removeWhere((r) => gone.contains(r['category_id']));
      } else {
        for (final r in this.rules) {
          if (gone.contains(r['category_id'])) r['category_id'] = replacement;
        }
      }
      return null;
    });
    api.on('GET', '/rules', (_) {
      if (failRules) throw _failure;
      return this.rules;
    });
    api.on('POST', '/rules', (call) {
      final created = {
        'id': 'rule-${this.rules.length + 1}',
        'applies_from': null,
        'logo_updated_at': null,
        'created_at': '2026-01-01T00:00:00Z',
        ...call.json,
      };
      this.rules.add(created);
      return created;
    });
    api.on('PATCH', '/rules/:id', (call) {
      return _rule(call.params['id']!)..addAll(call.json);
    });
    api.on('DELETE', '/rules/:id', (call) {
      this.rules.removeWhere((r) => r['id'] == call.params['id']);
      return null;
    });
    api.reply('POST', '/rules/apply', {'recategorized_count': applyCount});
    api.reply('GET', '/rules/match-counts', [
      for (final entry in matchCounts.entries)
        {'rule_id': entry.key, 'match_count': entry.value},
    ]);
  }

  static const _failure = ApiFailure(code: 'INTERNAL_ERROR', message: 'boom');

  final FakeApi api;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> rules;

  Map<String, dynamic> _category(String id) =>
      categories.firstWhere((c) => c['id'] == id);

  Map<String, dynamic> _rule(String id) =>
      rules.firstWhere((r) => r['id'] == id);

  List<Map<String, dynamic>> bodiesOf(String method, String path) => [
    for (final call in api.callsTo(method, path)) call.json,
  ];

  /// The ids of every call to `method path`.
  List<String> ids(String method, String path) => [
    for (final call in api.callsTo(method, path)) call.params['id']!,
  ];

  /// The `(id, body)` of every call to `method path`.
  List<(String, Map<String, dynamic>)> withIds(String method, String path) => [
    for (final call in api.callsTo(method, path))
      (call.params['id']!, call.body == null ? const {} : call.json),
  ];
}
