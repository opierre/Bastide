/// The recurring feature's published entry point: the only file of
/// `features/recurring/` that code outside it imports (see the architecture
/// skill).
library;

export 'application/subscriptions_controller.dart' show selectedSeriesProvider;
export 'domain/recurring_series.dart' show Cadence;
export 'presentation/mark_recurring_dialog.dart'
    show openRecurringSeries, showMarkRecurringDialog;
export 'presentation/recurring_labels.dart' show cadenceLabel;
export 'presentation/subscriptions_screen.dart'
    show SubscriptionsScreen, SubscriptionsTitle, SubscriptionsTopBarActions;
