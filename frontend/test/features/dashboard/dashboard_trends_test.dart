import 'package:bastide/features/dashboard/domain/dashboard_trends.dart';
import 'package:flutter_test/flutter_test.dart';

/// Twelve invented months, January to December 2025, the server marking [current] (an
/// index) as the month in progress.
DashboardTrends _year({int? current}) => DashboardTrends(
  savingsSeries: [
    for (var i = 0; i < 12; i++)
      SavingsPoint(
        month: DateTime(2025, 1 + i),
        savedMinor: 1000,
        inProgress: i == current,
      ),
  ],
  averageSavedMinor: 1000,
  currency: 'EUR',
);

void main() {
  group('inProgress', () {
    test('is the month the server marks in progress', () {
      expect(_year(current: 11).inProgress, {11});
      expect(_year(current: 6).inProgress, {6});
    });

    test('is empty when the window ends before the current month', () {
      expect(_year().inProgress, isEmpty);
    });
  });
}
