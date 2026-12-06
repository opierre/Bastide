/// What the goals feature publishes to the other features. Anything not
/// exported here is the feature's own (see `test/architecture_spec.dart`).
library;

export 'application/goals_controller.dart'
    show goalsControllerProvider, selectedGoalProvider;
export 'domain/goal.dart' show Goal;
