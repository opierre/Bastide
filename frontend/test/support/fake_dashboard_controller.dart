import 'dart:async';

import 'package:bastide/core/navigation/sidebar_controller.dart';
import 'package:bastide/features/dashboard/application/dashboard_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A no-network `DashboardController` double for widget tests: holds a fixed state without
/// touching the real API client — see `fake_transactions_controller.dart` for the same pattern.
class FakeDashboardController extends DashboardController {
  FakeDashboardController({required this.initialState});

  final DashboardState initialState;

  final changeMonthCalls = <DateTime>[];

  @override
  Future<DashboardState> build() async => initialState;

  @override
  Future<void> changeMonth(DateTime month) async {
    changeMonthCalls.add(month);
  }
}

/// A controller that pages between fixed months the way the real one does:
/// loading (keeping the month on display), then the next month's data once
/// [hold] completes, or at once without it.
class FakePagingDashboardController extends DashboardController {
  FakePagingDashboardController({
    required this.initialState,
    required this.months,
  });

  final DashboardState initialState;
  final Map<DateTime, DashboardState> months;

  /// Completed by the test to let the next month land.
  Completer<void>? hold;

  @override
  Future<DashboardState> build() async => initialState;

  @override
  Future<void> changeMonth(DateTime month) async {
    state = const AsyncLoading();
    await hold?.future;
    state = AsyncData(months[month]!);
  }
}

/// A controller that never resolves, so the screen stays on its loading branch.
class FakeLoadingDashboardController extends DashboardController {
  @override
  Future<DashboardState> build() => Completer<DashboardState>().future;
}

/// The sidebar already collapsed, for the panel's « nav réduite » state.
class FakeCollapsedSidebar extends SidebarCollapsed {
  @override
  bool build() => true;
}
