/// The rules feature's published entry point: the only file another feature
/// imports from `features/rules/` (see the architecture skill).
library;

export 'application/rule_preview_controller.dart'
    show rulePreviewControllerProvider;
export 'application/rules_controller.dart' show rulesControllerProvider;
export 'application/rules_filter.dart'
    show ruleCountsByCategoryProvider, rulesCategoryFilterProvider;
export 'domain/rule.dart'
    show RuleFromTransactionResult, RuleMatchField, RuleMatchType;
export 'presentation/always_categorize_modal.dart' show showAlwaysCategorize;
export 'presentation/rule_editor_modal.dart' show showRuleEditor;
export 'presentation/rule_match_preview_banner.dart'
    show RuleMatchPreviewBanner;
export 'presentation/rules_top_bar_actions.dart' show RulesTopBarActions;
export 'presentation/rules_view.dart' show RulesView;
