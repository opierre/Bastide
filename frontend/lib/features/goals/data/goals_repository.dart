import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_client_provider.dart';
import '../../../core/api/wire_dates.dart';
import '../domain/goal.dart';
import '../domain/goal_allocation.dart';

/// Calls the `/goals` endpoints and maps the wire JSON to domain models. The
/// only place in this feature that knows the response shapes.
///
/// It also reads `/accounts`, for the savings total the over-allocation banner
/// compares against. That is a foreign resource but the affordance is *this*
/// panel's, so the call stays here rather than reaching into another feature's
/// controller — the same arrangement the recurring repository uses for its
/// account picker. Only the narrow [SavingsAccount] shape is mapped: a balance
/// is all the banner needs.
class GoalsRepository {
  GoalsRepository(this._apiClient);

  final ApiClient _apiClient;

  /// Lists goals. Omitting [status] returns the active *and* reached ones —
  /// the table's contents — and archived goals only come back when asked for
  /// by name, for the « N objectifs archivés » link.
  Future<List<Goal>> list({GoalStatus? status}) async {
    final json =
        await _apiClient.get(
              '/goals',
              query: {if (status != null) 'status': status.wireValue},
            )
            as List<dynamic>;
    return json
        .map((entry) => _parseGoal(entry as Map<String, dynamic>))
        .toList();
  }

  Future<Goal> create({
    required String name,
    required int targetMinor,
    DateTime? targetDate,
  }) async {
    final json =
        await _apiClient.post(
              '/goals',
              body: {
                'name': name,
                'target_minor': targetMinor,
                'target_date': ?_isoOrNull(targetDate),
              },
            )
            as Map<String, dynamic>;
    return _parseGoal(json);
  }

  /// Patches a goal, including archiving and restoring it through [status].
  ///
  /// Omitted fields are left alone. [clearTargetDate] sends an explicit `null`
  /// target date, which removes the deadline.
  Future<Goal> update(
    String goalId, {
    String? name,
    int? targetMinor,
    DateTime? targetDate,
    bool clearTargetDate = false,
    GoalStatus? status,
  }) async {
    final json =
        await _apiClient.patch(
              '/goals/$goalId',
              body: {
                'name': ?name,
                'target_minor': ?targetMinor,
                if (targetDate != null || clearTargetDate)
                  'target_date': _isoOrNull(targetDate),
                if (status != null) 'status': status.wireValue,
              },
            )
            as Map<String, dynamic>;
    return _parseGoal(json);
  }

  /// Makes [png] the goal's banner image, replacing any earlier one. The
  /// backend re-encodes it to 44:19 without its metadata.
  Future<Goal> uploadImage(String goalId, Uint8List png) async {
    final json = await _apiClient.putMultipart(
      '/goals/$goalId/image',
      fileField: 'file',
      fileName: 'banner.png',
      fileBytes: png,
    );
    return _parseGoal(json as Map<String, dynamic>);
  }

  /// Deletes a goal with its allocations and banner image. No account or
  /// transaction is touched: archiving is how to keep its history.
  Future<void> delete(String goalId) => _apiClient.delete('/goals/$goalId');

  /// Drops the goal's banner image; the inspector shows its tomettes again.
  Future<Goal> removeImage(String goalId) async {
    final json = await _apiClient.delete('/goals/$goalId/image');
    return _parseGoal(json as Map<String, dynamic>);
  }

  /// The bytes of a goal's banner image.
  Future<Uint8List> imageBytes(String goalId) async =>
      (await _apiClient.getBytes('/goals/$goalId/image')).bytes;

  /// One goal's allocation history, newest first.
  Future<List<GoalAllocation>> listAllocations(String goalId) async {
    final json =
        await _apiClient.get('/goals/$goalId/allocations') as List<dynamic>;
    return json
        .map((entry) => _parseAllocation(entry as Map<String, dynamic>))
        .toList();
  }

  /// Appends one signed line. A negative [amountMinor] takes money back out of
  /// the envelope; there is no separate withdrawal call.
  Future<GoalAllocation> createAllocation(
    String goalId, {
    required int amountMinor,
    required DateTime allocatedOn,
    String? note,
  }) async {
    final json =
        await _apiClient.post(
              '/goals/$goalId/allocations',
              body: {
                'amount_minor': amountMinor,
                'allocated_on': formatWireDate(allocatedOn),
                'note': ?note,
              },
            )
            as Map<String, dynamic>;
    return _parseAllocation(json);
  }

  Future<void> deleteAllocation(String goalId, String allocationId) =>
      _apiClient.delete('/goals/$goalId/allocations/$allocationId');

  /// The user's live savings accounts, for the over-allocation total.
  ///
  /// Archived accounts are left out: their balance is no longer money the user
  /// is holding anywhere, so counting it would understate the over-allocation
  /// the banner exists to report.
  Future<List<SavingsAccount>> listSavingsAccounts() async {
    final json = await _apiClient.get('/accounts') as List<dynamic>;
    return [
      for (final entry in json.cast<Map<String, dynamic>>())
        if (entry['type'] == 'savings' && entry['archived'] == false)
          SavingsAccount(
            id: entry['id'] as String,
            balanceMinor: entry['balance_minor'] as int,
            currency: entry['currency'] as String,
          ),
    ];
  }

  String? _isoOrNull(DateTime? date) =>
      date == null ? null : formatWireDate(date);

  Goal _parseGoal(Map<String, dynamic> json) => Goal(
    id: json['id'] as String,
    name: json['name'] as String,
    targetMinor: json['target_minor'] as int,
    currency: json['currency'] as String,
    targetDate: json['target_date'] == null
        ? null
        : DateTime.parse(json['target_date'] as String),
    status: GoalStatus.fromWire(json['status'] as String),
    progressMinor: json['progress_minor'] as int,
    progressPct: (json['progress_pct'] as num).toDouble(),
    reachedOn: parseOptionalWireDate(json['reached_on']),
    imageUpdatedAt: parseOptionalWireDate(json['image_updated_at']),
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
  );

  GoalAllocation _parseAllocation(Map<String, dynamic> json) => GoalAllocation(
    id: json['id'] as String,
    goalId: json['goal_id'] as String,
    amountMinor: json['amount_minor'] as int,
    allocatedOn: DateTime.parse(json['allocated_on'] as String),
    note: json['note'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}

final goalsRepositoryProvider = Provider<GoalsRepository>((ref) {
  return GoalsRepository(ref.watch(apiClientProvider));
});

/// The bytes of one version of a goal's banner image.
///
/// Keyed by the whole [GoalImageRef], version included, so a replaced image
/// is fetched at once instead of served from the old entry. Kept once
/// fetched; a failure is not retried, and the banner falls back to its
/// tomettes until the next version asks again.
final goalImageProvider = FutureProvider.autoDispose
    .family<Uint8List, GoalImageRef>((ref, image) async {
      final bytes = await ref
          .watch(goalsRepositoryProvider)
          .imageBytes(image.goalId);
      ref.keepAlive();
      return bytes;
    }, retry: (_, _) => null);
