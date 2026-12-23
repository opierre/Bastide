import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_client_provider.dart';

/// A logo change waiting for « Enregistrer »: the new picture, or `null` to
/// remove the logo.
typedef LogoChange = ({Uint8List? png});

/// Writes to `/institutions`; the list itself is read by core's
/// `institutionsProvider`.
class InstitutionsRepository {
  InstitutionsRepository(this._apiClient);

  final ApiClient _apiClient;

  /// Renames [institution] everywhere it appears and applies [logo], in one
  /// write. A [name] that is another institution's is refused with
  /// `INSTITUTION_EXISTS` unless [merge] says the two are one.
  Future<void> update(
    String institution, {
    required String name,
    required bool merge,
    LogoChange? logo,
  }) => _apiClient.patch(
    '/institutions',
    body: {
      'institution': institution,
      'name': name,
      'merge': merge,
      // Left out, the logo is kept; null removes it.
      if (logo != null)
        'logo': switch (logo.png) {
          final png? => base64Encode(png),
          null => null,
        },
    },
  );
}

final institutionsRepositoryProvider = Provider<InstitutionsRepository>(
  (ref) => InstitutionsRepository(ref.watch(apiClientProvider)),
);
