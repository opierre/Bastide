/// The goals feature's published entry point: the only file of
/// `features/goals/` that code outside it imports (see the architecture
/// skill).
library;

export 'application/goals_controller.dart'
    show goalsControllerProvider, selectedGoalProvider;
export 'domain/goal.dart' show Goal;
export 'presentation/goals_screen.dart' show GoalsScreen, GoalsTopBarActions;
