import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../../core/panels/panel_writes.dart';
import '../data/properties_repository.dart';
import '../domain/property.dart';

/// Everything the Biens view renders: the live properties, the archived ones
/// behind the foot link, whether that link is open, and the last menu action
/// the server refused.
///
/// The archived list is loaded up front so the link can state how many there
/// are before it is opened.
@immutable
class PropertiesState implements PanelState<PropertiesState> {
  const PropertiesState({
    required this.properties,
    required this.archived,
    this.showArchived = false,
    this.actionError,
  });

  final List<Property> properties;
  final List<Property> archived;
  final bool showArchived;
  @override
  final Object? actionError;

  PropertiesState copyWith({
    List<Property>? properties,
    List<Property>? archived,
    bool? showArchived,
  }) => PropertiesState(
    properties: properties ?? this.properties,
    archived: archived ?? this.archived,
    showArchived: showArchived ?? this.showArchived,
    actionError: actionError,
  );

  @override
  PropertiesState withActionError(Object? error) => PropertiesState(
    properties: properties,
    archived: archived,
    showArchived: showArchived,
    actionError: error,
  );

  /// The archived link's state is already carried by the load, which folds
  /// it once the list is empty (see `PropertiesController.load`).
  @override
  PropertiesState keepViewFlags(PropertiesState previous) => this;
}

/// The declared properties: CRUD, « Nouvelle estimation », archive and
/// unarchive, each followed by a re-read of both lists.
///
/// No share is adjusted locally — the held share and the acquisition delta are
/// the server's.
class PropertiesController extends AsyncNotifier<PropertiesState>
    with ActionErrors<PropertiesState>, PanelWrites<PropertiesState> {
  PropertiesRepository get _repository =>
      ref.read(propertiesRepositoryProvider);

  @override
  Future<PropertiesState> build() {
    ref.reloadOn(const {});
    return _load();
  }

  @override
  Future<PropertiesState> load() =>
      _load(showArchived: state.value?.showArchived ?? false);

  /// The holdings changed, so the net worth follows in the same interaction.
  @override
  void afterWrite() => ref.reportChange(DataChange.balances);

  Future<PropertiesState> _load({bool showArchived = false}) async {
    final (properties, archived) = await (
      _repository.list(),
      _repository.list(archived: true),
    ).wait;
    return PropertiesState(
      properties: properties,
      archived: archived,
      // Nothing left to show: the link folds back up rather than staying open
      // on an empty list.
      showArchived: showArchived && archived.isNotEmpty,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_load);
  }

  /// Declares a property. Failures are rethrown: the form is still open and
  /// shows them beside the field to change.
  Future<Property> create(PropertyDraft draft) =>
      formWrite(() => _repository.create(draft));

  /// Edits a property's declared inputs. Like [create], failures reach the form.
  Future<Property> updateProperty(String propertyId, PropertyDraft draft) =>
      formWrite(() => _repository.update(propertyId, draft));

  /// « Nouvelle estimation »: a new declared value and its date. Rethrown for
  /// the modal that asked for it.
  Future<Property> revalue(
    String propertyId, {
    required int marketValueMinor,
    required DateTime valuedOn,
  }) => formWrite(
    () => _repository.revalue(
      propertyId,
      marketValueMinor: marketValueMinor,
      valuedOn: valuedOn,
    ),
  );

  /// Archives a property: it leaves the list and the summary's assets, and
  /// stays reachable through the archived link.
  Future<void> archive(String propertyId) =>
      panelWrite(() => _repository.archive(propertyId));

  Future<void> unarchive(String propertyId) =>
      panelWrite(() => _repository.unarchive(propertyId));

  /// Opens or folds the archived properties below the grid.
  void toggleArchived() {
    final current = state.value;
    if (current == null) return;
    state = AsyncValue.data(
      current.copyWith(
        showArchived: !current.showArchived && current.archived.isNotEmpty,
      ),
    );
  }
}

final propertiesControllerProvider =
    AsyncNotifierProvider<PropertiesController, PropertiesState>(
      PropertiesController.new,
    );
