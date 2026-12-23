import 'package:flutter/foundation.dart';

/// Which side of the asset strip a composition slice belongs to.
enum CompositionGroup {
  account('account'),
  property('property'),
  investment('investment');

  const CompositionGroup(this.wireValue);

  final String wireValue;

  /// The group named [value], or null for a group this build doesn't know
  /// yet (a newer backend), so the slice is skipped instead of failing.
  static CompositionGroup? tryFromWire(String value) {
    for (final group in values) {
      if (group.wireValue == value) return group;
    }
    return null;
  }
}

/// One slice of the assets: an account type, a property kind, or every
/// placement together, with its server-computed share of total assets in bps.
@immutable
class CompositionEntry {
  const CompositionEntry({
    required this.group,
    required this.key,
    required this.amountMinor,
    required this.shareBps,
  });

  final CompositionGroup group;

  /// The account `type` or the property `kind` wire value, labelled from ARB;
  /// [investmentsKey] for the placements' one slice.
  final String key;
  final int amountMinor;
  final int shareBps;

  /// The key of the one « Placements » slice.
  static const investmentsKey = 'investments';
}

/// Net worth at the end of one closed month.
@immutable
class NetWorthPoint {
  const NetWorthPoint({
    required this.month,
    required this.netWorthMinor,
    this.declared = false,
  });

  /// First day of the month.
  final DateTime month;
  final int netWorthMinor;

  /// The accounts part is a total the user declared, not the imported ledger:
  /// the chart draws it dashed.
  final bool declared;
}

/// A month-end total of every account, declared by the user for a month the
/// imports don't cover.
@immutable
class DeclaredBalance {
  const DeclaredBalance({
    required this.month,
    required this.amountMinor,
    required this.currency,
    required this.superseded,
  });

  /// First day of the month.
  final DateTime month;
  final int amountMinor;
  final String currency;

  /// The imports cover this month: the chart shows their figure instead.
  final bool superseded;
}

/// `GET /networth/summary`, plus the active loan count the Passif caption
/// names.
///
/// Every figure is derived server-side. The panel formats
/// them and adds nothing: not a percentage, not a delta, not a zero-filled month.
@immutable
class NetWorthSummary {
  const NetWorthSummary({
    required this.accountsMinor,
    required this.propertiesMinor,
    required this.investmentsMinor,
    required this.mortgagesMinor,
    required this.netWorthMinor,
    required this.composition,
    required this.monthDeltaPct,
    required this.series,
    required this.propertyValuesHeldFlat,
    required this.valuedOnOldest,
    required this.activeLoanCount,
    required this.currency,
  });

  final int accountsMinor;

  /// The Actif figure: the three asset parts the API returns, added. The API
  /// states net worth but not this total; nothing else is derived here.
  int get assetsMinor => accountsMinor + propertiesMinor + investmentsMinor;

  /// The held shares of the non-archived properties.
  final int propertiesMinor;

  /// The open placements at their last declared value (net payments before
  /// the first declaration).
  final int investmentsMinor;

  /// Outstanding principal of the active loans.
  final int mortgagesMinor;
  final int netWorthMinor;
  final List<CompositionEntry> composition;

  /// [composition] by descending amount, the order the panel lists and
  /// colours it in (`15-synthese.md` §3a). Stable, so two equal slices keep
  /// the server's order.
  List<CompositionEntry> get compositionByAmount {
    final indexed = composition.indexed.toList()
      ..sort((a, b) {
        final byAmount = b.$2.amountMinor.compareTo(a.$2.amountMinor);
        return byAmount != 0 ? byAmount : a.$1.compareTo(b.$1);
      });
    return [for (final (_, entry) in indexed) entry];
  }

  /// The last series point against the one before, in percent; `null` with
  /// fewer than two points, or when the earlier one is zero or negative.
  final double? monthDeltaPct;

  /// Every closed month with data, oldest first — the panel picks the range
  /// it shows. A month without data is absent.
  final List<NetWorthPoint> series;
  final bool propertyValuesHeldFlat;

  /// The oldest current estimate across properties — what the caveat names.
  final DateTime? valuedOnOldest;
  final int activeLoanCount;
  final String currency;

  /// Nothing to add up: no account, no property, no loan, no history. The one
  /// case the panel shows its empty state instead of the page.
  bool get isEmpty =>
      composition.isEmpty && activeLoanCount == 0 && series.isEmpty;
}
