import 'package:flutter/foundation.dart';

import '../logos/logo_ref.dart';

/// A bank or investment company at least one account, placement or loan is
/// held at. The forms take its name; the backend finds or creates it,
/// whatever the case, accents or spacing typed.
@immutable
class Institution {
  const Institution({
    required this.id,
    required this.name,
    required this.accountCount,
    required this.placementCount,
    required this.loanCount,
    this.logo,
  });

  final String id;
  final String name;
  final int accountCount;
  final int placementCount;
  final int loanCount;

  /// The logo the user gave it; `null` for the monogram.
  final LogoRef? logo;
}
