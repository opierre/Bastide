# /// script
# requires-python = ">=3.12"
# dependencies = [
#     "fonttools==4.66.1",
#     "picosvg==0.22.3",
#     "skia-pathops==0.9.2",
# ]
# ///
"""Build the Bastide icon fonts and their Dart bindings from the SVG masters.

Run from anywhere with ``uv run tools/build_icon_font.py``.

The source is ``docs/design/icons/<size>/<name>.svg``: every icon is drawn once per
size the app shows it at (20, 16 and 14 px, ``docs/design/00`` §10), each on its own
pixel grid. A font cannot hold strokes, so each master's strokes are expanded to
outlines and its shapes merged into one glyph. Outputs:

- ``frontend/assets/fonts/BastideIcons/BastideIcons<size>.ttf``, one family per
  size, the same codepoint for an icon in every family;
- ``frontend/lib/core/widgets/app_icons.dart``: ``AppIcons.<name>`` (the 20 px
  master) and ``AppIcons.forSize``, which ``AppIcon`` uses to swap in the master
  drawn for the size it renders at;
- ``frontend/assets/fonts/BastideIcons/MaterialIcons.ttf``: the few glyphs Material
  widgets draw on their own (the date picker's arrows and mode switch, the licence
  page's back button), drawn from our 20 px masters under the family name and
  codepoints those widgets ask for, so no Material icon is left in the app;
- ``docs/design/icons/index.html``, the gallery: every master at 1× beside text and
  enlarged ×6 without smoothing, in both themes.

A glyph fills the em square like the master's viewBox: 64 font units a pixel, the
ascent the full em and no descent, so ``Icon`` lays it out on whole pixels. Files
are only rewritten when their bytes change, so a second run is a no-op.
"""

import io
import json
import re
import shutil
import subprocess
from pathlib import Path

import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path
from picosvg.svg import SVG

ROOT = Path(__file__).resolve().parents[1]
MASTERS = ROOT / "docs" / "design" / "icons"
FONTS = ROOT / "frontend" / "assets" / "fonts" / "BastideIcons"
DART = ROOT / "frontend" / "lib" / "core" / "widgets" / "app_icons.dart"
GALLERY = MASTERS / "index.html"
GALLERY_TEMPLATE = Path(__file__).with_name("icon_gallery.html")

SIZES = (20, 16, 14)
DEFAULT_SIZE = 20
UNITS_PER_PIXEL = 64
FIRST_CODEPOINT = 0xE000

# The Material icons Flutter's own widgets draw (`Icons.<name>` codepoints), and
# the master standing in for each. pubspec.yaml turns Material's font off, so one
# Material widget drawing an icon missing here shows an empty box: add it here.
MATERIAL_FAMILY = "MaterialIcons"
MATERIAL_STAND_INS = {
    0xE092: "arrow-left",  # arrow_back: BackButton, the licence page
    0xE098: "chevron-down",  # arrow_drop_down: the date picker's month and year
    0xE122: "calendar",  # calendar_today: the date picker's switch to the calendar
    0xE15E: "chevron-left",  # chevron_left: the date picker's previous month
    0xE15F: "chevron-right",  # chevron_right: the date picker's next month
    0xF00D: "pencil",  # edit_outlined: the date picker's switch to typing
    0xF570: "arrow-left",  # arrow_back_ios_new_rounded: BackButton on macOS
}


def family(size: int) -> str:
    return f"BastideIcons{size}"


def dart_name(name: str) -> str:
    head, *rest = name.split("-")
    return head + "".join(part[:1].upper() + part[1:] for part in rest)


def outline(svg_path: Path) -> pathops.Path:
    """The master's strokes and fills, expanded and merged into one filled path."""
    pico = SVG.parse(str(svg_path)).topicosvg()
    merged = pathops.Path()
    for shape in pico.shapes():
        path = pathops.Path()
        parse_path(shape.d, path.getPen())
        merged = pathops.op(merged, path, pathops.PathOp.UNION)
    return merged


def glyph(svg_path: Path, size: int):
    upm = size * UNITS_PER_PIXEL
    pen = TTGlyphPen(None)
    # SVG y runs down from the top; font y runs up from the baseline at the em's foot.
    flip = TransformPen(
        Cu2QuPen(pen, max_err=1, reverse_direction=True),
        (UNITS_PER_PIXEL, 0, 0, -UNITS_PER_PIXEL, 0, upm),
    )
    outline(svg_path).draw(flip)
    return pen.glyph()


def build_font(size: int, cmap: dict[int, str], family_name: str) -> bytes:
    upm = size * UNITS_PER_PIXEL
    names = sorted(set(cmap.values()))
    order = [".notdef", *names]
    fb = FontBuilder(upm, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    glyphs = {".notdef": TTGlyphPen(None).glyph()}
    glyphs.update({n: glyph(MASTERS / str(size) / f"{n}.svg", size) for n in names})
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(
        {n: (upm, glyphs[n].xMin if hasattr(glyphs[n], "xMin") else 0) for n in order}
    )
    fb.setupHorizontalHeader(ascent=upm, descent=0)
    fb.setupNameTable({"familyName": family_name, "styleName": "Regular"})
    fb.setupOS2(
        sTypoAscender=upm, sTypoDescender=0, sTypoLineGap=0, usWinAscent=upm, usWinDescent=0
    )
    fb.setupPost()
    # A fixed date, so the same masters build the same bytes.
    fb.updateHead(created=0, modified=0)
    fb.font.recalcTimestamp = False
    out = io.BytesIO()
    fb.save(out)
    return out.getvalue()


def build_dart(names: list[str]) -> str:
    cp = {n: FIRST_CODEPOINT + i for i, n in enumerate(names)}
    lines = [
        "// GENERATED by tools/build_icon_font.py from docs/design/icons. Do not edit.",
        "",
        "import 'package:flutter/widgets.dart';",
        "",
        "/// The Bastide icon set (docs/design/00 §10). Each constant is the 20 px",
        "/// master; draw it with `AppIcon`, which swaps in the master drawn for the",
        "/// size it renders at.",
        "abstract final class AppIcons {",
    ]
    default = family(DEFAULT_SIZE)
    lines += [
        f"  static const {dart_name(n)} = IconData(0x{cp[n]:x}, fontFamily: '{default}');"
        for n in names
    ]
    for size in SIZES:
        if size == DEFAULT_SIZE:
            continue
        lines += ["", f"  static const _masters{size} = <int, IconData>{{"]
        lines += [
            f"    0x{cp[n]:x}: IconData(0x{cp[n]:x}, fontFamily: '{family(size)}')," for n in names
        ]
        lines += ["  };"]
    lines += [
        "",
        "  /// The master of [icon] drawn for [size]: 14 px below 15, 16 px below 18,",
        "  /// the 20 px master above. A size between masters takes the nearest one.",
        "  static IconData forSize(IconData icon, double size) =>",
        "      switch (size) {",
        "        < 15 => _masters14[icon.codePoint],",
        "        < 18 => _masters16[icon.codePoint],",
        "        _ => null,",
        "      } ??",
        "      icon;",
        "}",
        "",
    ]
    return "\n".join(lines)


def build_gallery(names: list[str]) -> bytes:
    def body(size: int, name: str) -> str:
        text = (MASTERS / str(size) / f"{name}.svg").read_text(encoding="utf-8")
        return re.search(r"<svg[^>]*>(.*)</svg>", text, re.S).group(1)

    icons = {n: [body(size, n) for size in SIZES] for n in names}
    head = "".join(f"<th>{size} px, 1×</th><th>×6</th>" for size in SIZES)
    page = (
        GALLERY_TEMPLATE.read_text(encoding="utf-8")
        .replace("__HEAD__", head)
        .replace("__SIZES__", json.dumps(SIZES))
    )
    return page.replace("__ICONS__", json.dumps(icons)).encode()


def dart_format(source: str) -> bytes:
    """[source] as `dart format` leaves it, so a rebuild doesn't churn the file."""
    dart = shutil.which("dart")
    if dart is None:
        raise SystemExit("dart is not on the PATH")
    run = subprocess.run(
        [dart, "format", "--output=show"], input=source.encode(), capture_output=True, check=True
    )
    return run.stdout.replace(b"\r\n", b"\n")


def write(path: Path, data: bytes) -> None:
    if path.exists() and path.read_bytes() == data:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    print(f"wrote {path.relative_to(ROOT)}")


def main() -> None:
    sets = {size: sorted(p.stem for p in (MASTERS / str(size)).glob("*.svg")) for size in SIZES}
    names = sets[DEFAULT_SIZE]
    for size, found in sets.items():
        if found != names:
            raise SystemExit(
                f"{size} px masters differ from 20 px: {sorted(set(found) ^ set(names))}"
            )
    bad = [n for n in names if not re.fullmatch(r"[a-z][a-z0-9]*(-[a-z0-9]+)*", n)]
    if bad:
        raise SystemExit(f"icon names must be kebab-case: {bad}")
    missing = sorted(set(MATERIAL_STAND_INS.values()) - set(names))
    if missing:
        raise SystemExit(f"Material stand-ins without a master: {missing}")
    cmap = {FIRST_CODEPOINT + i: n for i, n in enumerate(names)}
    for size in SIZES:
        write(FONTS / f"{family(size)}.ttf", build_font(size, cmap, family(size)))
    write(
        FONTS / f"{MATERIAL_FAMILY}.ttf",
        build_font(DEFAULT_SIZE, MATERIAL_STAND_INS, MATERIAL_FAMILY),
    )
    write(DART, dart_format(build_dart(names)))
    write(GALLERY, build_gallery(names))


if __name__ == "__main__":
    main()
