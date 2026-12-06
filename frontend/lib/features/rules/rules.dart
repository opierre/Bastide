/// What the rules feature publishes to the other features. Anything not
/// exported here is the feature's own (see `test/architecture_spec.dart`).
library;

export 'application/rule_preview_controller.dart'
    show rulePreviewControllerProvider;
export 'application/rules_controller.dart' show rulesControllerProvider;
export 'application/rules_filter.dart'
    show ruleCountsByCategoryProvider, rulesCategoryFilterProvider;
export 'domain/rule.dart' show RuleMatchField, RuleMatchType;
export 'presentation/always_categorize_modal.dart' show showAlwaysCategorize;
export 'presentation/rule_editor_modal.dart' show showRuleEditor;
export 'presentation/rule_error_localizer.dart' show localizeRuleError;
export 'presentation/rule_match_preview_banner.dart'
    show RuleMatchPreviewBanner;
export 'presentation/rules_view.dart' show RulesView;
