/// The categories feature's published entry point: the only file of
/// `features/categories/` that code outside it imports (see the architecture
/// skill).
library;

export 'application/categories_controller.dart'
    show categoriesByIdProvider, categoriesControllerProvider;
export 'domain/category.dart' show AppCategory;
export 'presentation/categories_screen.dart' show CategoriesScreen;
export 'presentation/categories_title.dart' show CategoriesTitle;
export 'presentation/category_color.dart' show categorySlot;
