import 'package:flutter/widgets.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

/// Category glyphs, drawn from Fluent UI System Icons (MIT, see
/// `frontend/assets/licenses/fluentui/LICENSE`).
///
/// Every glyph is the regular style's 16 px drawing, the one
/// `docs/design/00` §Iconography pins: Fluent draws each size on its own grid,
/// so the 16 px set stays sharp at the app's 16, 14 and 13 px tokens where a
/// glyph scaled down from 24 would blur.
///
/// Stored icons are **keys**, never codepoints: a codepoint turns into a blank
/// square the day the font changes, a key can always be resolved. A key is the
/// Fluent icon name without its size and style (`home`, `savings`). The system catalog
/// (`backend/app/core/seed.py`) stores one per entry and rewrites its rows at
/// boot when the catalog changes, so every key a row carries is one of
/// [glyphs] or [catalogGlyphs].
abstract final class CategoryIcons {
  /// The curated set the category form offers, by Fluent name. Grouped by
  /// theme so the picker reads in the order a user scans for a category.
  static const glyphs = <String, IconData>{
    // Housing
    'home': FluentIcons.home_16_regular,
    'key': FluentIcons.key_16_regular,
    'flash': FluentIcons.flash_16_regular,
    'wrench': FluentIcons.wrench_16_regular,
    'seat': FluentIcons.seat_16_regular,
    // Food
    'bowl_chopsticks': FluentIcons.bowl_chopsticks_16_regular,
    'cart': FluentIcons.cart_16_regular,
    'food': FluentIcons.food_16_regular,
    'drink_coffee': FluentIcons.drink_coffee_16_regular,
    // Transport
    'vehicle_car': FluentIcons.vehicle_car_16_regular,
    'vehicle_bus': FluentIcons.vehicle_bus_16_regular,
    'drop': FluentIcons.drop_16_regular,
    'airplane': FluentIcons.airplane_16_regular,
    // Leisure
    'star': FluentIcons.star_16_regular,
    'ticket_diagonal': FluentIcons.ticket_diagonal_16_regular,
    'games': FluentIcons.games_16_regular,
    'book_open': FluentIcons.book_open_16_regular,
    'dumbbell': FluentIcons.dumbbell_16_regular,
    // Subscriptions
    'arrow_sync': FluentIcons.arrow_sync_16_regular,
    'phone': FluentIcons.phone_16_regular,
    'globe': FluentIcons.globe_16_regular,
    // Health
    'briefcase_medical': FluentIcons.briefcase_medical_16_regular,
    'pill': FluentIcons.pill_16_regular,
    // Money
    'coin_multiple': FluentIcons.coin_multiple_16_regular,
    'savings': FluentIcons.savings_16_regular,
    'payment': FluentIcons.payment_16_regular,
    'building_bank': FluentIcons.building_bank_16_regular,
    'arrow_trending': FluentIcons.arrow_trending_16_regular,
    'receipt': FluentIcons.receipt_16_regular,
    // Income
    'arrow_up': FluentIcons.arrow_up_16_regular,
    'briefcase': FluentIcons.briefcase_16_regular,
    'gift': FluentIcons.gift_16_regular,
    // Everyday life
    'clothes_hanger': FluentIcons.clothes_hanger_16_regular,
    'shopping_bag': FluentIcons.shopping_bag_16_regular,
    'hat_graduation': FluentIcons.hat_graduation_16_regular,
    'balloon': FluentIcons.balloon_16_regular,
    'animal_paw_print': FluentIcons.animal_paw_print_16_regular,
    'heart': FluentIcons.heart_16_regular,
  };

  /// The glyphs the system catalog draws its categories with beyond
  /// [glyphs]: one fitting glyph per catalog entry. Resolved like the curated
  /// set, but not offered by the picker, which stays a short list a user can
  /// scan.
  static const catalogGlyphs = <String, IconData>{
    // Logement
    'shield': FluentIcons.shield_16_regular,
    'building_skyscraper': FluentIcons.building_skyscraper_16_regular,
    'toolbox': FluentIcons.toolbox_16_regular,
    'broom': FluentIcons.broom_16_regular,
    // Alimentation
    'box': FluentIcons.box_16_regular,
    'food_toast': FluentIcons.food_toast_16_regular,
    // Transport
    'vehicle_car_parking': FluentIcons.vehicle_car_parking_16_regular,
    'shield_checkmark': FluentIcons.shield_checkmark_16_regular,
    'map': FluentIcons.map_16_regular,
    'vehicle_cab': FluentIcons.vehicle_cab_16_regular,
    'vehicle_car_profile': FluentIcons.vehicle_car_profile_16_regular,
    // Santé
    'doctor': FluentIcons.doctor_16_regular,
    'shield_add': FluentIcons.shield_add_16_regular,
    'emoji': FluentIcons.emoji_16_regular,
    'glasses': FluentIcons.glasses_16_regular,
    // Loisirs
    'tent': FluentIcons.tent_16_regular,
    'bed': FluentIcons.bed_16_regular,
    // Achats
    'phone_laptop': FluentIcons.phone_laptop_16_regular,
    'cut': FluentIcons.cut_16_regular,
    // Finances
    'wallet': FluentIcons.wallet_16_regular,
    'building_government': FluentIcons.building_government_16_regular,
    'calculator': FluentIcons.calculator_16_regular,
    'data_trending': FluentIcons.data_trending_16_regular,
    'money_hand': FluentIcons.money_hand_16_regular,
    // Revenus
    'money': FluentIcons.money_16_regular,
    'beach': FluentIcons.beach_16_regular,
    'arrow_counterclockwise': FluentIcons.arrow_counterclockwise_16_regular,
    'people_community': FluentIcons.people_community_16_regular,
    'building': FluentIcons.building_16_regular,
    'tag': FluentIcons.tag_16_regular,
    'add_circle': FluentIcons.add_circle_16_regular,
    // Divers
    'shapes': FluentIcons.shapes_16_regular,
    'question_circle': FluentIcons.question_circle_16_regular,
    'currency_dollar_euro': FluentIcons.currency_dollar_euro_16_regular,
    // Enfants
    'home_heart': FluentIcons.home_heart_16_regular,
    'backpack': FluentIcons.backpack_16_regular,
    'puzzle_piece': FluentIcons.puzzle_piece_16_regular,
    // Animaux
    'food_chicken_leg': FluentIcons.food_chicken_leg_16_regular,
    'animal_dog': FluentIcons.animal_dog_16_regular,
  };

  /// The key each category slug is drawn with when a row's own key is
  /// unknown: its top-level bucket's glyph, the one the system catalog stores
  /// for it. Paired with the slug's hue, so a category carries its identity
  /// twice over: meaning is never on color alone.
  static const slugKeys = <String, String>{
    'logement': 'home',
    'alimentation': 'food',
    'transport': 'vehicle_car',
    'loisirs': 'tent',
    'abonnements': 'arrow_sync',
    'sante': 'briefcase_medical',
    'achats': 'shopping_bag',
    'finances': 'wallet',
    'enfants': 'balloon',
    'animaux': 'animal_paw_print',
    'autres': 'shapes',
    'epargne': 'savings',
    'revenus': 'money',
  };

  /// The key a new custom category starts on in the form: a curated glyph,
  /// so the picker shows it selected.
  static const defaultKey = 'coin_multiple';

  /// The glyph for a key nothing resolves: Fluent's tag, the glyph
  /// categories carry across the app.
  static const fallback = FluentIcons.tag_16_regular;

  /// The « Non catégorisé » glyph.
  static const uncategorized = FluentIcons.question_circle_16_regular;

  /// The stored icon key itself when this set draws it, `null` otherwise.
  static String? resolveKey(String? key) =>
      glyphs.containsKey(key) || catalogGlyphs.containsKey(key) ? key : null;

  /// The glyph for a stored icon key, [fallback] when it resolves to nothing.
  static IconData forKey(String? key) {
    final resolved = resolveKey(key);
    return glyphs[resolved] ?? catalogGlyphs[resolved] ?? fallback;
  }

  /// The glyph for a category slug, [fallback] for an unknown one.
  static IconData forSlug(String? slug) => forKey(slugKeys[slug]);
}
