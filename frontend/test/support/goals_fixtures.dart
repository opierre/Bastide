import 'package:bastide/features/goals/domain/goal.dart';
import 'package:bastide/features/goals/domain/goal_allocation.dart';

/// The four goals of the `docs/design/11-goals.md` mockup, in the drawn
/// order, so a widget test asserting on amounts is asserting against the
/// design.
List<Goal> specGoals() => [
  testGoal(
    id: 'g1',
    name: "Fonds d'urgence",
    targetMinor: 1000000,
    progressMinor: 640000,
  ),
  testGoal(
    id: 'g2',
    name: 'Apport immobilier',
    targetMinor: 3000000,
    progressMinor: 1280000,
    targetDate: DateTime(2028, 6, 30),
  ),
  testGoal(
    id: 'g3',
    name: 'Voyage Japon',
    targetMinor: 400000,
    progressMinor: 400000,
    targetDate: DateTime(2026, 6, 30),
    status: GoalStatus.reached,
    reachedOn: DateTime(2026, 4, 12),
  ),
  testGoal(
    id: 'g4',
    name: 'Nouvelle cuisine',
    targetMinor: 800000,
    progressMinor: 125000,
    targetDate: DateTime(2026, 12, 31),
  ),
];

/// One goal. [progressPct] is derived the way the backend derives it, so a
/// fixture can't quietly disagree with the ratio it reports.
Goal testGoal({
  String id = 'g1',
  String name = "Fonds d'urgence",
  int targetMinor = 1000000,
  int progressMinor = 640000,
  String currency = 'EUR',
  DateTime? targetDate,
  String icon = 'flag',
  String color = '#8B8CF9',
  GoalStatus status = GoalStatus.active,
  DateTime? reachedOn,
  DateTime? imageUpdatedAt,
}) => Goal(
  id: id,
  name: name,
  targetMinor: targetMinor,
  currency: currency,
  targetDate: targetDate,
  icon: icon,
  color: color,
  status: status,
  progressMinor: progressMinor,
  progressPct: progressMinor / targetMinor,
  reachedOn: reachedOn,
  imageUpdatedAt: imageUpdatedAt,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 5, 1),
);

GoalAllocation testAllocation({
  String id = 'al1',
  String goalId = 'g1',
  int amountMinor = 30000,
  DateTime? allocatedOn,
  String? note = 'Virement mensuel',
}) => GoalAllocation(
  id: id,
  goalId: goalId,
  amountMinor: amountMinor,
  allocatedOn: allocatedOn ?? DateTime(2026, 5, 1),
  note: note,
  createdAt: DateTime(2026, 5, 1),
);

SavingsAccount testSavingsAccount({
  String id = 'a1',
  int balanceMinor = 2210000,
  String currency = 'EUR',
}) => SavingsAccount(id: id, balanceMinor: balanceMinor, currency: currency);
