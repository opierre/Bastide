/// The categorization feature's published entry point: the only file of
/// `features/categorization/` that code outside it imports (see the architecture
/// skill).
library;

export 'application/run_controller.dart'
    show aiAvailabilityProvider, runControllerProvider;
export 'domain/categorization_run.dart' show CategorizationRun, RunStatus;
