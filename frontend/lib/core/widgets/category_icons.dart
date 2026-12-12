import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons_400.dart';

/// Category glyphs, drawn from Lucide (ISC — see
/// `frontend/assets/licenses/lucide/LICENSE`).
///
/// Every glyph comes from the package's weight-300 font: its stroke is 1.5 px
/// on Lucide's 24-unit grid with round caps and joins, the line style
/// `docs/design/00` §Iconography pins. The default Lucide font draws 2 px,
/// which reads heavier than the rest of the UI.
///
/// Stored icons are **keys**, never codepoints: a codepoint turns into a blank
/// square the day the font changes, a key can always be resolved. A key is the
/// Lucide icon name (`house`, `piggy-bank`). The system catalog
/// (`backend/app/core/seed.py`) stores one per entry and rewrites its rows at
/// boot when the catalog changes, so every key a row carries is one of
/// [glyphs] or [catalogGlyphs].
abstract final class CategoryIcons {
  /// The curated set the category form offers, by Lucide name. Grouped by
  /// theme so the picker reads in the order a user scans for a category.
  static const glyphs = <String, IconData>{
    // Housing
    'house': LucideIcons400.house,
    'key-round': LucideIcons400.keyRound,
    'zap': LucideIcons400.zap,
    'wrench': LucideIcons400.wrench,
    'sofa': LucideIcons400.sofa,
    // Food
    'soup': LucideIcons400.soup,
    'shopping-cart': LucideIcons400.shoppingCart,
    'utensils': LucideIcons400.utensils,
    'coffee': LucideIcons400.coffee,
    // Transport
    'car': LucideIcons400.car,
    'bus': LucideIcons400.bus,
    'fuel': LucideIcons400.fuel,
    'plane': LucideIcons400.plane,
    // Leisure
    'star': LucideIcons400.star,
    'ticket': LucideIcons400.ticket,
    'gamepad-2': LucideIcons400.gamepad2,
    'book-open': LucideIcons400.bookOpen,
    'dumbbell': LucideIcons400.dumbbell,
    // Subscriptions
    'refresh-cw': LucideIcons400.refreshCw,
    'smartphone': LucideIcons400.smartphone,
    'wifi': LucideIcons400.wifi,
    // Health
    'cross': LucideIcons400.cross,
    'pill': LucideIcons400.pill,
    // Money
    'coins': LucideIcons400.coins,
    'piggy-bank': LucideIcons400.piggyBank,
    'credit-card': LucideIcons400.creditCard,
    'landmark': LucideIcons400.landmark,
    'trending-up': LucideIcons400.trendingUp,
    'receipt': LucideIcons400.receipt,
    // Income
    'arrow-up': LucideIcons400.arrowUp,
    'briefcase': LucideIcons400.briefcase,
    'gift': LucideIcons400.gift,
    // Everyday life
    'shirt': LucideIcons400.shirt,
    'shopping-bag': LucideIcons400.shoppingBag,
    'graduation-cap': LucideIcons400.graduationCap,
    'baby': LucideIcons400.baby,
    'paw-print': LucideIcons400.pawPrint,
    'hand-heart': LucideIcons400.handHeart,
  };

  /// The glyphs the system catalog draws its categories with beyond
  /// [glyphs]: one fitting glyph per catalog entry. Resolved like the curated
  /// set, but not offered by the picker, which stays a short list a user can
  /// scan.
  static const catalogGlyphs = <String, IconData>{
    // Logement
    'umbrella': LucideIcons400.umbrella,
    'building-2': LucideIcons400.building2,
    'hammer': LucideIcons400.hammer,
    'spray-can': LucideIcons400.sprayCan,
    // Alimentation
    'utensils-crossed': LucideIcons400.utensilsCrossed,
    'pizza': LucideIcons400.pizza,
    'sandwich': LucideIcons400.sandwich,
    // Transport
    'square-parking': LucideIcons400.squareParking,
    'shield-check': LucideIcons400.shieldCheck,
    'route': LucideIcons400.route,
    'car-taxi-front': LucideIcons400.carTaxiFront,
    'car-front': LucideIcons400.carFront,
    // Santé
    'heart-pulse': LucideIcons400.heartPulse,
    'stethoscope': LucideIcons400.stethoscope,
    'shield-plus': LucideIcons400.shieldPlus,
    'smile': LucideIcons400.smile,
    'glasses': LucideIcons400.glasses,
    // Loisirs
    'ferris-wheel': LucideIcons400.ferrisWheel,
    'bed-double': LucideIcons400.bedDouble,
    // Achats
    'monitor-smartphone': LucideIcons400.monitorSmartphone,
    'scissors': LucideIcons400.scissors,
    // Finances
    'wallet': LucideIcons400.wallet,
    'scroll-text': LucideIcons400.scrollText,
    'badge-percent': LucideIcons400.badgePercent,
    'chart-line': LucideIcons400.chartLine,
    'hand-coins': LucideIcons400.handCoins,
    // Revenus
    'banknote-arrow-up': LucideIcons400.banknoteArrowUp,
    'armchair': LucideIcons400.armchair,
    'rotate-ccw': LucideIcons400.rotateCcw,
    'hand-helping': LucideIcons400.handHelping,
    'building': LucideIcons400.building,
    'tag': LucideIcons400.tag,
    'circle-plus': LucideIcons400.circlePlus,
    // Divers
    'shapes': LucideIcons400.shapes,
    'circle-help': LucideIcons400.circleHelp,
    'banknote': LucideIcons400.banknote,
    // Enfants
    'heart-handshake': LucideIcons400.heartHandshake,
    'school': LucideIcons400.school,
    'puzzle': LucideIcons400.puzzle,
    // Animaux
    'bone': LucideIcons400.bone,
    'syringe': LucideIcons400.syringe,
  };

  /// The Lucide key each category slug is drawn with when a row's own key is
  /// unknown: its top-level bucket's glyph, the one the system catalog stores
  /// for it. Paired with the slug's hue, so a category carries its identity
  /// twice over: meaning is never on color alone.
  static const slugKeys = <String, String>{
    'logement': 'house',
    'alimentation': 'utensils',
    'transport': 'car',
    'loisirs': 'ferris-wheel',
    'abonnements': 'refresh-cw',
    'sante': 'heart-pulse',
    'achats': 'shopping-bag',
    'finances': 'wallet',
    'enfants': 'baby',
    'animaux': 'paw-print',
    'autres': 'shapes',
    'epargne': 'piggy-bank',
    'revenus': 'banknote-arrow-up',
  };

  /// The key a new custom category starts on in the form: a curated glyph,
  /// so the picker shows it selected.
  static const defaultKey = 'coins';

  /// The glyph for a key nothing resolves: Lucide's tag, the categories
  /// destination's own glyph.
  static const fallback = LucideIcons400.tag;

  /// The « Non catégorisé » glyph.
  static const uncategorized = LucideIcons400.circleHelp;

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
