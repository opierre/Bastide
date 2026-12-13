import 'package:flutter/widgets.dart';

import 'app_icon.dart';

/// Category glyphs, from the Bastide icon set (`docs/design/00` §10); draw
/// them with `AppIcon`, which picks the master for the size.
///
/// Stored icons are **keys**, never codepoints: a codepoint turns into a blank
/// square the day the font changes, a key can always be resolved. A key is the
/// icon's name (`house`, `piggy-bank`). The system catalog
/// (`backend/app/core/seed.py`) stores one per entry and rewrites its rows at
/// boot when the catalog changes, so every key a row carries is one of
/// [glyphs] or [catalogGlyphs].
abstract final class CategoryIcons {
  /// The curated set the category form offers, by icon name. Grouped by
  /// theme so the picker reads in the order a user scans for a category.
  static const glyphs = <String, IconData>{
    // Housing
    'house': AppIcons.house,
    'key-round': AppIcons.keyRound,
    'zap': AppIcons.zap,
    'wrench': AppIcons.wrench,
    'sofa': AppIcons.sofa,
    // Food
    'soup': AppIcons.soup,
    'shopping-cart': AppIcons.shoppingCart,
    'utensils': AppIcons.utensils,
    'coffee': AppIcons.coffee,
    // Transport
    'car': AppIcons.car,
    'bus': AppIcons.bus,
    'fuel': AppIcons.fuel,
    'plane': AppIcons.plane,
    // Leisure
    'star': AppIcons.star,
    'ticket': AppIcons.ticket,
    'gamepad-2': AppIcons.gamepad2,
    'book-open': AppIcons.bookOpen,
    'dumbbell': AppIcons.dumbbell,
    // Subscriptions
    'refresh-cw': AppIcons.refreshCw,
    'smartphone': AppIcons.smartphone,
    'wifi': AppIcons.wifi,
    // Health
    'cross': AppIcons.cross,
    'pill': AppIcons.pill,
    // Money
    'coins': AppIcons.coins,
    'piggy-bank': AppIcons.piggyBank,
    'credit-card': AppIcons.creditCard,
    'landmark': AppIcons.landmark,
    'trending-up': AppIcons.trendingUp,
    'receipt': AppIcons.receipt,
    // Income
    'arrow-up': AppIcons.arrowUp,
    'briefcase': AppIcons.briefcase,
    'gift': AppIcons.gift,
    // Everyday life
    'shirt': AppIcons.shirt,
    'shopping-bag': AppIcons.shoppingBag,
    'graduation-cap': AppIcons.graduationCap,
    'baby': AppIcons.baby,
    'paw-print': AppIcons.pawPrint,
    'hand-heart': AppIcons.handHeart,
  };

  /// The glyphs the system catalog draws its categories with beyond
  /// [glyphs]: one fitting glyph per catalog entry. Resolved like the curated
  /// set, but not offered by the picker, which stays a short list a user can
  /// scan.
  static const catalogGlyphs = <String, IconData>{
    // Logement
    'umbrella': AppIcons.umbrella,
    'building-2': AppIcons.building2,
    'hammer': AppIcons.hammer,
    'spray-can': AppIcons.sprayCan,
    // Alimentation
    'utensils-crossed': AppIcons.utensilsCrossed,
    'pizza': AppIcons.pizza,
    'sandwich': AppIcons.sandwich,
    // Transport
    'square-parking': AppIcons.squareParking,
    'shield-check': AppIcons.shieldCheck,
    'route': AppIcons.route,
    'car-taxi-front': AppIcons.carTaxiFront,
    'car-front': AppIcons.carFront,
    // Santé
    'heart-pulse': AppIcons.heartPulse,
    'stethoscope': AppIcons.stethoscope,
    'shield-plus': AppIcons.shieldPlus,
    'smile': AppIcons.smile,
    'glasses': AppIcons.glasses,
    // Loisirs
    'ferris-wheel': AppIcons.ferrisWheel,
    'bed-double': AppIcons.bedDouble,
    // Achats
    'monitor-smartphone': AppIcons.monitorSmartphone,
    'scissors': AppIcons.scissors,
    // Finances
    'wallet': AppIcons.wallet,
    'scroll-text': AppIcons.scrollText,
    'badge-percent': AppIcons.badgePercent,
    'chart-line': AppIcons.chartLine,
    'hand-coins': AppIcons.handCoins,
    // Revenus
    'banknote-arrow-up': AppIcons.banknoteArrowUp,
    'armchair': AppIcons.armchair,
    'rotate-ccw': AppIcons.rotateCcw,
    'hand-helping': AppIcons.handHelping,
    'building': AppIcons.building,
    'tag': AppIcons.tag,
    'circle-plus': AppIcons.circlePlus,
    // Divers
    'shapes': AppIcons.shapes,
    'circle-help': AppIcons.circleHelp,
    'banknote': AppIcons.banknote,
    // Enfants
    'heart-handshake': AppIcons.heartHandshake,
    'school': AppIcons.school,
    'puzzle': AppIcons.puzzle,
    // Animaux
    'bone': AppIcons.bone,
    'syringe': AppIcons.syringe,
  };

  /// The icon key each category slug is drawn with when a row's own key is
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

  /// The glyph for a key nothing resolves: the tag, the categories
  /// destination's own glyph.
  static const fallback = AppIcons.tag;

  /// The « Non catégorisé » glyph.
  static const uncategorized = AppIcons.circleHelp;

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
