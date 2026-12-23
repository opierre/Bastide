import 'package:flutter/foundation.dart';

/// Which logo a row shows, and which version of it: a rule's, on a transaction
/// or a series, or an institution's.
///
/// The backend resolves a rule's when the row is read (the first enabled rule, by
/// priority, that has a logo and matches) and sends `logo_rule_id` +
/// `logo_updated_at`; both `null` mean the monogram. The version is part of
/// the identity: a replaced logo is a new [LogoRef], so a picture cached
/// under the old one is never shown in its place.
@immutable
class LogoRef {
  const LogoRef({required String this.ruleId, required this.updatedAt})
    : path = '/rules/$ruleId/logo';

  const LogoRef.institution({
    required String institutionId,
    required this.updatedAt,
  }) : ruleId = null,
       path = '/institutions/$institutionId/logo';

  /// The reference a wire row carries, or `null` when it shows the monogram.
  static LogoRef? fromJson(Map<String, dynamic> json) {
    final ruleId = json['logo_rule_id'] as String?;
    final updatedAt = json['logo_updated_at'] as String?;
    if (ruleId == null || updatedAt == null) return null;
    return LogoRef(ruleId: ruleId, updatedAt: DateTime.parse(updatedAt));
  }

  /// The rule the logo hangs off; `null` for an institution's.
  final String? ruleId;

  /// Where the backend serves the picture.
  final String path;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LogoRef && other.path == path && other.updatedAt == updatedAt);

  @override
  int get hashCode => Object.hash(path, updatedAt);
}
