# The Bastide icon set

Every icon the app draws, once per size it is shown at: `20/`, `16/` and `14/`, one SVG per
icon, named as Lucide names it. `00-design-system.md` §10 binds; this file explains how the set
is made. Open `index.html` to see every master at 1× beside text and enlarged ×6, in both themes.

## Why one drawing per size

Lucide draws on a 24-unit grid. At 20, 16 and 14 px none of those sizes divides 24, so its
2-unit stroke was 1.67, 1.33 or 1.17 px wide and fell between pixels: at 1× each line rendered
as two grey columns. Each master here sits on its own size's pixel grid.

| Size | Stroke | Placement |
|---|---|---|
| 20 px | 2 px | Centred on whole pixels: both edges solid |
| 16 px, 14 px | 1.5 px | Centred on .25 or .75: the outer edge solid, the inner edge half |

Stroke is about 10 % of the size at each size. Round caps and joins. A small dot is a solid
square the stroke's width; Lucide's larger dots (its `r=1` circles) are 2 px squares at 16 and
14. A diagonal is anti-aliased on any grid; only its ends are placed.

## How the masters were made

- **Drawn by hand** on the grid, where fitting Lucide's shape was not enough: the 20 px
  navigation and pane icons (`layout-dashboard`, `wallet`, `arrow-left-right`, `download`,
  `tags`, `repeat`, `flag`, `house`, `chart-line`, `calculator`, `chart-pie`, `settings`,
  `panel-left-open`, `panel-left-close`); at 16 px `archive`, `calendar`, `calculator`,
  `download`, `ellipsis`, `external-link`, `minus`, `plus`, `triangle-alert`; at 14 px
  `calculator`, `check`, `circle-x`, `clock-alert`, `trending-up`, `trending-down`,
  `triangle-alert`.
- **Fitted from Lucide's stroke sources** for the rest: scaled to the size, each point snapped
  to the size's grid, a rectangle's outer edges on whole pixels, curve handles moved with their
  points.

All are derived from Lucide's shapes, so Lucide's ISC notice ships with the app
(`frontend/assets/licenses/lucide/LICENSE`, Settings › À propos).

Rendered at 1× on a 96 DPI display, the share of a glyph's ink in solid pixels (90 % coverage
or more) rose from about 0.55 to between 0.60 and 0.92 at 20 px. At 16 px `plus` went from 0.13
to 0.66 and `minus` from 0.00 to 0.64. At 125 % and 150 % scaling neither Lucide nor this set
is pixel-aligned; the set still scores slightly higher.

## Changing or adding an icon

1. Draw every size: `20/<name>.svg`, `16/<name>.svg` and `14/<name>.svg`, with the stroke and
   placement above. Only paths, lines, polylines, polygons, rects, circles and ellipses,
   stroked with `currentColor`, or filled for a dot.
2. Run `uv run tools/build_icon_font.py`. It refuses a name missing from one size, then
   rewrites the fonts (`frontend/assets/fonts/BastideIcons/`), `AppIcons`
   (`frontend/lib/core/widgets/app_icons.dart`) and `index.html`.
3. Draw it with `AppIcon(AppIcons.<name>)`, never `Icon`: `AppIcon` picks the master for the
   size it renders at. A category icon is also listed by name in `CategoryIcons`.
