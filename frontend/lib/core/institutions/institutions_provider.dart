import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client_provider.dart';
import '../changes/data_change.dart';
import '../logos/logo_ref.dart';
import 'institution.dart';

/// The user's institutions, in name order (`GET /institutions`).
///
/// In core because every panel that shows an institution's avatar reads its
/// logo from here.
final institutionsProvider = FutureProvider<List<Institution>>((ref) async {
  ref.reloadOn(const {DataChange.balances, DataChange.institutions});
  final json = await ref.watch(apiClientProvider).get('/institutions');
  return [
    for (final row in (json as List).cast<Map<String, dynamic>>())
      Institution(
        name: row['name'] as String,
        names: (row['names'] as List).cast<String>(),
        accountCount: row['account_count'] as int,
        placementCount: row['placement_count'] as int,
        loanCount: row['loan_count'] as int,
        logo: switch ((row['logo_id'], row['logo_updated_at'])) {
          (final String id, final String updatedAt) => LogoRef.institution(
            logoId: id,
            updatedAt: DateTime.parse(updatedAt),
          ),
          _ => null,
        },
      ),
  ];
});

final _logosByNameProvider = Provider<Map<String, LogoRef>>((ref) {
  final institutions = ref.watch(institutionsProvider).value ?? const [];
  return {
    for (final institution in institutions)
      if (institution.logo case final logo?)
        for (final name in institution.names) name.trim(): logo,
  };
});

/// The logo of the institution an account, a placement or a loan names;
/// `null` for the monogram.
final institutionLogoProvider = Provider.autoDispose.family<LogoRef?, String>(
  (ref, name) => ref.watch(_logosByNameProvider)[name.trim()],
);
