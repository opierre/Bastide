# Grid-fitted icon proposals

Status: **proposal**. Nothing here is wired into the app; `00-design-system.md` §10 (« Lucide
only ») still binds until it is amended.

## Why

The app draws Lucide 400 (a 2-unit stroke on a 24-unit grid) at 20, 16 and 14 px (§10). None of
those sizes divides 24, so every stroke is 1.67, 1.33 or 1.17 px wide and lands between pixels:
at 1× (a 96 DPI display) each line renders as two grey columns instead of one solid one.

Every glyph the app uses (146) was extracted from the bundled `LucideVariable-w400.ttf`,
rasterised at 14, 16 and 20 px at 1×, and scored. The glyphs below are the ones where a redraw on
the target size's own pixel grid is clearly sharper. Open `index.html` to compare them at 1× and
enlarged ×6 without smoothing, in both themes. `../vB_icons/index.html` shows them in the mockup
(toolbar « Icônes » : Grille / Lucide), at the app sizes 20, 16 and 14 px.

## Family rules

| Size | Where (§10) | Stroke | Placement |
|---|---|---|---|
| 20 px | Default: navigation, pane toggles | 2 px | Centres on whole pixels: both edges solid |
| 16 px | Buttons, selects, banners, notes | 1.5 px | Centres on .75 / .25: the outer edge solid, the inner edge half |
| 14 px | Status text | 1.5 px | As 16 px |

Stroke is about 10 % of the size at every size (Lucide 400 is 8.3 %), so the weight stays one
family; round caps and joins as Lucide; padding about 2 px at 20, 1 to 2 px at 16 and 14. A
symmetric glyph in an even box whose stem is 1.5 px sits 0.25 px left of centre rather than
blurring both edges. Calibration also tried 1 px at 16 (crisp but too light: diagonals fade
beside 13 px text) and 2 px at 16 (crisp, about a weight heavier than Lucide 400).

## Results

Two measures, at 1×, on the master's own size. **Solid ink**: share of the glyph's ink in
pixels at 90 % coverage or more (higher is sharper). **Grey ratio**: grey coverage over ink
(lower is sharper; a 1.5 px stroke always keeps one half-covered edge, so it understates the
16 and 14 px gains).

| Size | Glyph | Solid ink, Lucide → proposal | Grey ratio, Lucide → proposal |
|---|---|---|---|
| 20 | `arrow-left-right` | 0.60 → 0.67 | 0.41 → 0.18 |
| 20 | `calculator` | 0.49 → 0.85 | 0.85 → 0.24 |
| 20 | `chart-line` | 0.62 → 0.71 | 0.65 → 0.16 |
| 20 | `chart-pie` | 0.44 → 0.70 | 0.56 → 0.38 |
| 20 | `download` | 0.56 → 0.72 | 0.59 → 0.17 |
| 20 | `flag` | 0.55 → 0.79 | 0.66 → 0.20 |
| 20 | `house` | 0.58 → 0.81 | 0.57 → 0.18 |
| 20 | `layout-dashboard` | 0.57 → 0.78 | 0.68 → 0.14 |
| 20 | `panel-left-close` | 0.65 → 0.92 | 0.64 → 0.12 |
| 20 | `panel-left-open` | 0.65 → 0.92 | 0.64 → 0.12 |
| 20 | `repeat` | 0.47 → 0.67 | 0.54 → 0.23 |
| 20 | `settings` | 0.47 → 0.60 | 0.53 → 0.45 |
| 20 | `tags` | 0.49 → 0.53 | 0.64 → 0.28 |
| 20 | `wallet` | 0.60 → 0.89 | 0.55 → 0.09 |
| 16 | `archive` | 0.41 → 0.61 | 0.57 → 0.62 |
| 16 | `calendar` | 0.49 → 0.64 | 0.51 → 0.55 |
| 16 | `download` | 0.22 → 0.56 | 0.74 → 0.64 |
| 16 | `ellipsis` | 0.49 → 0.78 | 0.64 → 0.20 |
| 16 | `external-link` | 0.18 → 0.59 | 0.75 → 0.63 |
| 16 | `minus` | 0.00 → 0.64 | 0.71 → 0.72 |
| 16 | `plus` | 0.13 → 0.66 | 0.64 → 0.66 |
| 16 | `triangle-alert` | 0.28 → 0.53 | 0.71 → 0.68 |
| 14 | `check` | 0.17 → 0.53 | 0.69 → 0.64 |
| 14 | `circle-x` | 0.43 → 0.57 | 0.74 → 0.64 |
| 14 | `clock-alert` | 0.32 → 0.43 | 0.88 → 0.68 |
| 14 | `trending-down` | 0.46 → 0.78 | 0.92 → 0.43 |
| 14 | `trending-up` | 0.46 → 0.78 | 0.93 → 0.43 |
| 14 | `triangle-alert` | 0.17 → 0.55 | 1.00 → 0.60 |

At 125 % and 150 % scaling neither set is pixel-aligned; the proposals still score slightly
higher on solid ink (16 px set: 0.55 → 0.59 at 125 %, 0.63 → 0.67 at 150 %).

## Kept as Lucide

- **Diagonal glyphs at 16 px** (`chevron-*`, `chevrons-up-down`, `x`, `check`, `pencil`): a
  diagonal stroke is anti-aliased on any grid. Redraws scored no better, so Lucide stays.
- **16 px glyphs that already land well** (`copy`, `lock`, `trash-2`, `search`, `info`,
  `circle-x`): redraws scored the same or lower.
- **Category glyphs** (about 100, 16 px in category menus): not reviewed in this round.

## Adopting them

Flutter draws Lucide from a font; these are SVGs. Adoption needs a decision: render them with
`flutter_svg` (a new dependency), or build a small icon font from them and keep `Icon`. Either way
§10 changes from « Lucide only » to « Lucide, except the grid-fitted set in `docs/design/icons/` ».
