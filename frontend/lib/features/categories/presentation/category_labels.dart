import '../../../core/l10n/category_display.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/category.dart';

/// The localized name of a category kind (`income` · `expense` · `transfer`).
///
/// A function over the wire value rather than an enum: `kind` is a string in
/// the API and a `switch` here fails loudly the day the backend grows a fourth
/// one, where a silent `_ =>` default would show an empty select.
String categoryKindLabel(AppLocalizations l10n, String kind) => switch (kind) {
  'income' => l10n.categoryKindIncome,
  'transfer' => l10n.categoryKindTransfer,
  _ => l10n.categoryKindExpense,
};

/// The localized name of a glyph in the form's icon picker.
///
/// The picker offers a curated Fluent set by key (see `CategoryIcons` in
/// `core/widgets/category_icons.dart`), so what is stored is a key the app can
/// always render — never a raw icon codepoint that a later icon-set change
/// would turn into a blank square. A key outside the set reads « Autre ».
String categoryIconLabel(AppLocalizations l10n, String key) => switch (key) {
  'home' => l10n.categoryIconHousing,
  'key' => l10n.categoryIconKey,
  'flash' => l10n.categoryIconEnergy,
  'wrench' => l10n.categoryIconRepairs,
  'seat' => l10n.categoryIconFurniture,
  'bowl_chopsticks' => l10n.categoryIconFood,
  'cart' => l10n.categoryIconGroceries,
  'food' => l10n.categoryIconRestaurant,
  'drink_coffee' => l10n.categoryIconCoffee,
  'vehicle_car' => l10n.categoryIconTransport,
  'vehicle_bus' => l10n.categoryIconPublicTransport,
  'drop' => l10n.categoryIconFuel,
  'airplane' => l10n.categoryIconTravel,
  'star' => l10n.categoryIconLeisure,
  'ticket_diagonal' => l10n.categoryIconOutings,
  'games' => l10n.categoryIconGames,
  'book_open' => l10n.categoryIconReading,
  'dumbbell' => l10n.categoryIconSport,
  'arrow_sync' => l10n.categoryIconSubscriptions,
  'phone' => l10n.categoryIconPhone,
  'globe' => l10n.categoryIconInternet,
  'briefcase_medical' => l10n.categoryIconHealth,
  'pill' => l10n.categoryIconPharmacy,
  'savings' => l10n.categoryIconSavings,
  'payment' => l10n.categoryIconCard,
  'building_bank' => l10n.categoryIconBank,
  'arrow_trending' => l10n.categoryIconInvestments,
  'receipt' => l10n.categoryIconBills,
  'arrow_up' => l10n.categoryIconIncome,
  'briefcase' => l10n.categoryIconSalary,
  'gift' => l10n.categoryIconGifts,
  'clothes_hanger' => l10n.categoryIconClothing,
  'shopping_bag' => l10n.categoryIconShopping,
  'hat_graduation' => l10n.categoryIconEducation,
  'balloon' => l10n.categoryIconChildren,
  'animal_paw_print' => l10n.categoryIconPets,
  'heart' => l10n.categoryIconDonations,
  _ => l10n.categoryIconOther,
};

/// « Alimentation › Courses » — the parent is what disambiguates a subcategory
/// whose own name (« Autres », « Assurance ») repeats across several groups.
String categoryPath(
  AppLocalizations l10n,
  AppCategory category,
  List<AppCategory> catalog,
) {
  final name = localizedCategoryName(l10n, category.name);
  final parentId = category.parentId;
  if (parentId == null) return name;
  for (final candidate in catalog) {
    if (candidate.id == parentId) {
      return '${localizedCategoryName(l10n, candidate.name)} › $name';
    }
  }
  return name;
}
