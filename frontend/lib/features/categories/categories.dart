/// What the categories feature publishes to the other features. Anything not
/// exported here is the feature's own (see `test/architecture_spec.dart`).
library;

export 'application/categories_controller.dart'
    show categoriesByIdProvider, categoriesControllerProvider;
export 'domain/category.dart' show AppCategory;
export 'domain/category_lineage.dart' show CategoryLineage, categoryLineage;
export 'presentation/category_color.dart' show categorySlot;
export 'presentation/category_labels.dart' show categoryPath;
export 'presentation/category_picker.dart' show showCategoryPicker;
