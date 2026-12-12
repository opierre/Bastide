import 'package:flutter/foundation.dart';

import 'category.dart';

/// A category and, when it is a subcategory, the top-level category above it.
@immutable
class CategoryLineage {
  const CategoryLineage({required this.top, this.sub});

  final AppCategory top;
  final AppCategory? sub;
}

/// Where category [id] sits in [catalog]; `null` when the catalog does not
/// hold it (not loaded yet, or a category since deleted).
CategoryLineage? categoryLineage(List<AppCategory> catalog, String id) {
  final byId = {for (final category in catalog) category.id: category};
  final category = byId[id];
  if (category == null) return null;
  final parent = category.parentId == null ? null : byId[category.parentId];
  return parent == null
      ? CategoryLineage(top: category)
      : CategoryLineage(top: parent, sub: category);
}

/// The catalog in picker order: each top-level category followed by its
/// subcategories.
List<CategoryLineage> pickerOrder(List<AppCategory> catalog) {
  final children = <String, List<AppCategory>>{};
  for (final category in catalog) {
    final parent = category.parentId;
    if (parent != null) (children[parent] ??= []).add(category);
  }
  return [
    for (final top in catalog)
      if (top.parentId == null) ...[
        CategoryLineage(top: top),
        for (final sub in children[top.id] ?? const <AppCategory>[])
          CategoryLineage(top: top, sub: sub),
      ],
  ];
}
