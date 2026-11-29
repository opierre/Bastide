import 'fake_api.dart';

/// `GET /settings` as a fresh user has it, with [overrides] on top.
Map<String, dynamic> settingsJson([
  Map<String, dynamic> overrides = const {},
]) => {
  'ai_enabled': false,
  'inference_base_url': 'http://127.0.0.1:11434/v1',
  'model_tag': null,
  'confidence_threshold': 0.8,
  'last_backup_at': null,
  'declared_monthly_income_minor': null,
  'update_check_enabled': false,
  'savings_rate_goal_percent': 20,
  ...overrides,
};

/// Serves `/settings` and the runtime probe: AI off unless [aiEnabled], and
/// a runtime that answers unless [reachable] is false.
void serveSettings(
  FakeApi api, {
  bool aiEnabled = false,
  bool reachable = true,
  Map<String, dynamic> overrides = const {},
}) {
  api.reply(
    'GET',
    '/settings',
    settingsJson({'ai_enabled': aiEnabled, ...overrides}),
  );
  api.reply('GET', '/settings/inference/health', {
    'reachable': reachable,
    'models': reachable ? ['gemma4:e4b'] : <String>[],
    'detail': null,
  });
}
