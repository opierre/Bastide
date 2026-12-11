import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../data/categories_repository.dart';
import '../domain/category.dart';

/// The top-level categories open in the panel's tree, showing their
/// subcategories (`docs/design/08`). All closed when the panel first opens.
///
/// Which category the rules pane is filtered on is a separate thing, held by
/// `rulesCategoryFilterProvider`: closing a category leaves it selected.
class ExpandedCategoriesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    // Nothing of a previous session or a replaced profile carries over.
    ref.reloadOn(const {});
    return const <String>{};
  }

  void toggle(String categoryId) => state = state.contains(categoryId)
      ? {...state}.difference({categoryId})
      : {...state, categoryId};

  void expand(String categoryId) {
    if (!state.contains(categoryId)) state = {...state, categoryId};
  }
}

final expandedCategoriesProvider =
    NotifierProvider<ExpandedCategoriesNotifier, Set<String>>(
      ExpandedCategoriesNotifier.new,
    );

/// The category catalog: system rows plus the caller's own, and the app's
/// only `GET /categories` cache. The categories panel edits it; every other
/// feature (the transaction picker and labels, « Toujours catégoriser », the
/// subscriptions' chips and form) watches it too, or [categoriesByIdProvider],
/// so a category created or renamed here reaches them at once.
///
/// Every write reports [DataChange.categories] once it has landed, for the
/// views that carry category names in their own payload.
///
/// Mutations replace `state` only on success, so a rejected edit surfaces to the
/// form as a thrown [ApiFailure] without blanking the loaded list — and a
/// forced patch of a system category (which the API 404s) leaves the tree
/// exactly as it was.
class CategoriesController extends AsyncNotifier<List<AppCategory>> {
  @override
  Future<List<AppCategory>> build() {
    ref.reloadOn(const {});
    return ref.read(categoriesRepositoryProvider).list();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(categoriesRepositoryProvider).list(),
    );
  }

  Future<AppCategory> create({
    required String name,
    required String kind,
    required String icon,
    required String color,
    String? parentId,
  }) async {
    final created = await ref
        .read(categoriesRepositoryProvider)
        .create(
          name: name,
          kind: kind,
          icon: icon,
          color: color,
          parentId: parentId,
        );
    state = AsyncValue.data([...?state.value, created]);
    ref.reportChange(DataChange.categories);
    return created;
  }

  Future<AppCategory> updateCategory(
    String id, {
    String? name,
    String? kind,
    String? icon,
    String? color,
    String? parentId,
    bool clearParent = false,
  }) async {
    final updated = await ref
        .read(categoriesRepositoryProvider)
        .update(
          id,
          name: name,
          kind: kind,
          icon: icon,
          color: color,
          parentId: parentId,
          clearParent: clearParent,
        );
    state = AsyncValue.data([
      for (final category in state.value ?? const <AppCategory>[])
        if (category.id == id) updated else category,
    ]);
    ref.reportChange(DataChange.categories);
    return updated;
  }

  /// Deletes a user category. Its subcategories go with it in the local state:
  /// the row is gone server-side, and leaving orphans parented to a missing id
  /// would render them as stray top-level rows until the next reload.
  ///
  /// Server-side the rules filing into them go too and their transactions are
  /// unfiled, or all of them move to [replacementId] when one is given, so the
  /// rules and transactions views reload.
  Future<void> delete(String id, {String? replacementId}) async {
    await ref
        .read(categoriesRepositoryProvider)
        .delete(id, replacementId: replacementId);
    state = AsyncValue.data([
      for (final category in state.value ?? const <AppCategory>[])
        if (category.id != id && category.parentId != id) category,
    ]);
    ref.reportChange(DataChange.categories);
    ref.reportChange(DataChange.labels);
    ref.reportChange(DataChange.rules);
  }
}

final categoriesControllerProvider =
    AsyncNotifierProvider<CategoriesController, List<AppCategory>>(
      CategoriesController.new,
    );

/// The catalog keyed by id, empty while it loads or failed to.
final categoriesByIdProvider = Provider<Map<String, AppCategory>>((ref) {
  final categories =
      ref.watch(categoriesControllerProvider).value ?? const <AppCategory>[];
  return {for (final category in categories) category.id: category};
});

/// The flat catalog arranged as parents-with-children, ready to render.
///
/// Backend order is preserved rather than re-sorted (`GET /categories` returns
/// system groups first, then the user's own): a localized re-sort would be
/// display logic, and it belongs no more in a provider than in a widget — while
/// re-sorting on the raw `name` would order system rows by their i18n *key*,
/// which is not the order any user reads.
///
/// A subcategory whose parent isn't in the list — impossible today, but a
/// truncated response would produce it — is promoted to the top level rather
/// than dropped, so a category can never silently vanish from the panel.
final categoryTreeProvider = Provider<AsyncValue<List<CategoryNode>>>((ref) {
  return ref.watch(categoriesControllerProvider).whenData(buildCategoryTree);
});

@visibleForTesting
List<CategoryNode> buildCategoryTree(List<AppCategory> categories) {
  final byId = {for (final category in categories) category.id: category};
  final childrenOf = <String, List<AppCategory>>{};
  final roots = <AppCategory>[];

  for (final category in categories) {
    final parentId = category.parentId;
    if (parentId != null && byId.containsKey(parentId)) {
      childrenOf.putIfAbsent(parentId, () => []).add(category);
    } else {
      roots.add(category);
    }
  }

  return [
    for (final root in roots)
      CategoryNode(
        category: root,
        children: childrenOf[root.id] ?? const <AppCategory>[],
      ),
  ];
}
