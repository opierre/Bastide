import 'package:bastide/features/recurring/domain/recurring_series.dart';
import 'package:bastide/features/recurring/domain/recurring_summary.dart';

/// May 2026 — the month every mockup and fixture in the project is set in.
final testToday = DateTime(2026, 5, 14);

RecurringSeries testSeries({
  String id = 's1',
  String accountId = 'a1',
  String label = 'Netflix',
  String? categoryId,
  Cadence cadence = Cadence.monthly,
  int expectedAmountMinor = -1549,
  String currency = 'EUR',
  DateTime? firstSeenDate,
  DateTime? lastSeenDate,
  DateTime? nextExpectedDate,
  int occurrenceCount = 5,
  SeriesStatus status = SeriesStatus.detected,
  bool isManual = false,
  int? priceChangeMinor,
  DateTime? priceChangedAt,
  bool isArchived = false,
}) => RecurringSeries(
  id: id,
  accountId: accountId,
  label: label,
  categoryId: categoryId,
  cadence: cadence,
  medianIntervalDays: 30,
  expectedAmountMinor: expectedAmountMinor,
  currency: currency,
  firstSeenDate: firstSeenDate ?? DateTime(2025, 12, 15),
  lastSeenDate: lastSeenDate ?? DateTime(2026, 4, 15),
  nextExpectedDate: nextExpectedDate ?? DateTime(2026, 5, 15),
  occurrenceCount: occurrenceCount,
  status: status,
  isManual: isManual,
  priceChangeMinor: priceChangeMinor,
  priceChangedAt: priceChangedAt,
  isArchived: isArchived,
);

RecurringSummary testSummary({
  int monthlyTotalMinor = -21208,
  int activeCount = 1,
  int cancelledCount = 0,
  Map<Cadence, int>? cadenceCounts,
  NextCharge? nextCharge,
  List<PriceIncrease> priceIncreases = const [],
  List<MissedCharge> missed = const [],
  String currency = 'EUR',
}) => RecurringSummary(
  monthlyTotalMinor: monthlyTotalMinor,
  activeCount: activeCount,
  cancelledCount: cancelledCount,
  cadenceCounts:
      cadenceCounts ??
      {
        Cadence.weekly: 0,
        Cadence.monthly: activeCount,
        Cadence.quarterly: 0,
        Cadence.yearly: 0,
        Cadence.irregular: 0,
      },
  nextCharge: nextCharge,
  priceIncreases: priceIncreases,
  missed: missed,
  currency: currency,
);
