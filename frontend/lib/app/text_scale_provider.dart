import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/text_size_preference.dart';
import '../core/theme/tokens.dart';
import '../features/auth/application/current_user_provider.dart';

/// The factor every text in the app is scaled by: the signed-in user's text
/// size, [AppTextScale.normal] before anyone signs in.
final textScaleProvider = Provider<double>((ref) {
  final preference = ref.watch(
    currentUserProvider.select((user) => user?.textSize),
  );
  return switch (preference) {
    TextSizePreference.large => AppTextScale.large,
    TextSizePreference.xlarge => AppTextScale.xlarge,
    TextSizePreference.normal || null => AppTextScale.normal,
  };
});
