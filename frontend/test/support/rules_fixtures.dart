import 'package:bastide/features/rules/domain/rule.dart';

Rule testRule({
  String id = 'r1',
  int priority = 1,
  RuleMatchField matchField = RuleMatchField.merchant,
  RuleMatchType matchType = RuleMatchType.contains,
  String pattern = 'CARREFOUR',
  String categoryId = 'groceries',
  bool enabled = true,
  DateTime? appliesFrom,
}) => Rule(
  id: id,
  priority: priority,
  matchField: matchField,
  matchType: matchType,
  pattern: pattern,
  categoryId: categoryId,
  enabled: enabled,
  appliesFrom: appliesFrom,
  createdAt: DateTime.utc(2026, 1, 1),
);
