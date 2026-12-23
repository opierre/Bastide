import 'package:flutter/foundation.dart';

import '../logos/logo_ref.dart';

/// A bank or investment company named by at least one account, placement or
/// loan. It has no record of its own: the backend groups the names the user
/// typed, whatever their case, accents or spacing.
@immutable
class Institution {
  const Institution({
    required this.name,
    required this.names,
    required this.accountCount,
    required this.placementCount,
    required this.loanCount,
    this.logo,
  });

  final String name;

  /// Every spelling in use, [name] included.
  final List<String> names;
  final int accountCount;
  final int placementCount;
  final int loanCount;

  /// The logo the user gave it; `null` for the monogram.
  final LogoRef? logo;
}
