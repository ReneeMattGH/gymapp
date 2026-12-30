#!/usr/bin/env python3
"""Single source of the Elha logo. Writes every vector asset and platform resource.

    python3 branding/source/build.py          # SVG, Android vectors, Swift shapes
    node branding/source/render.cjs           # PNG, PDF and app icon bitmaps (needs Playwright)

Never edit the generated files by hand. Colours are the app's existing tokens.
"""
import json, math, pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
LIME, INK, PAPER, DEEP = "#C7FA4F", "#070806", "#F3F4EC", "#4F6E00"  # accent, ink, paper, accentText (light)
HI, LO = "#D8FF76", "#AEEB3E"  # the two ends of the app's button gradient, used as lit and shaded facets
TEXT_DARK, TEXT_LIGHT = "#F3F6EE", "#101408"

# ---- Geometry. Every shape is a list of straight-edged polygons on a cap height of 100, leaning 10 degrees.
LEAN = math.tan(math.radians(10))
INNER, OUTER, OUTER_H, GAP, HANDLE, GRIP = 30, 15, 46, 4, 30, 23
HEAD_H = 84  # the weights are shorter than the drawing grid, so the H reads as a dumbbell
SMALL = 63  # height of L and A


def n(value):
    text = f"{value:.2f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def plate(x, w, h, cut):
    """A hex weight seen from the side."""
    y = 50 - h / 2
    return [(x + cut, y), (x + w - cut, y), (x + w, y + cut), (x + w, y + h - cut),
            (x + w - cut, y + h), (x + cut, y + h), (x, y + h - cut), (x, y + cut)]


def shade(x, w, h, cut):
    y, f = 50 - h / 2, w * 0.34
    k = cut * max(0, (cut - f) / cut)  # follow the chamfer when the facet is narrower than it
    return [(x + w - f, y + k), (x + w - cut, y), (x + w, y + cut), (x + w, y + h - cut),
            (x + w - cut, y + h), (x + w - f, y + h - k)] if f >= cut else \
           [(x + w - f, y + cut - f), (x + w, y + cut), (x + w, y + h - cut), (x + w - f, y + h - cut + f)]


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def dumbbell():
    plates, x = [], 0
    for w, h, cut, step in ((OUTER, OUTER_H, 6, GAP), (INNER, HEAD_H, 9, HANDLE), (INNER, HEAD_H, 9, GAP), (OUTER, OUTER_H, 6, 0)):
        plates.append((x, w, h, cut))
        x += w + step
    a, b = OUTER + GAP + INNER, OUTER + GAP + INNER + HANDLE
    top, low = 50 - GRIP / 2, 50 + GRIP / 2
    k = 100 / HEAD_H  # scaled up evenly, so the H still stands as tall as the E
    fit = lambda polys: [[(px * k, 50 + (py - 50) * k) for px, py in poly] for poly in polys]
    layers = {
        "base": [plate(*p) for p in plates] + [box(a - 1, top, b + 1, low)],
        "hi": [box(a, top, b, top + 6)],
        "lo": [shade(*p) for p in plates] + [box(a, low - 7, b, low)],
    }
    return x * k, {role: fit(polys) for role, polys in layers.items()}


def big_e(w=64, t=27, b=24, c=9):
    mid0, mid1, r = 50 - b / 2, 50 + b / 2, w - 8
    outline = [(c, 0), (w, 0), (w, b - c), (w - c, b), (t, b), (t, mid0), (r, mid0), (r, mid1 - c), (r - c, mid1),
               (t, mid1), (t, 100 - b), (w, 100 - b), (w, 100 - c), (w - c, 100), (c, 100), (0, 100 - c), (0, c)]
    under = lambda right, low: [(t, low - 7), (right - c + 7, low - 7), (right - c, low), (t, low)]
    return w, {"base": [outline],
               "hi": [[(c, 0), (w, 0), (w, 6), (c - 6, 6)], box(t, mid0, r, mid0 + 6), box(t, 100 - b, w, 100 - b + 6)],
               "lo": [under(w, b), under(r, mid1),
                      [(2, 93), (w - c + 7, 93), (w - c, 100), (c, 100)]]}


def small_l(h=SMALL, w=42, t=18, c=5):
    y = 100 - h
    return w, {"text": [[(0, y), (t, y), (t, 100 - 17), (w, 100 - 17), (w, 100 - c), (w - c, 100), (c, 100), (0, 100 - c)]]}


def small_a(h=SMALL, w=56, t=18, c=11):
    y, bar, low = 100 - h, 100 - h + 17, 100 - h * 0.24
    hole = [(t, bar), (t, low - 15), (w - t, low - 15), (w - t, bar)]  # wound the other way
    return w, {"text": [[(0, y + c), (c, y), (w - c, y), (w, y + c), (w, 100), (w - t, 100), (w - t, low), (t, low), (t, 100), (0, 100)], hole]}


def lean(polys, dx=0.0):
    return [[(x + dx + (100 - y) * LEAN, y) for x, y in poly] for poly in polys]


def assemble(items):
    """[(shape, gap before)] -> (width, layers) with the lean applied."""
    x, layers = 0, {"text": [], "base": [], "hi": [], "lo": []}
    for (w, parts), gap in items:
        x += gap
        for role, polys in parts.items():
            layers[role] += lean(polys, x)
        x += w
    xs = [px for polys in layers.values() for poly in polys for px, _ in poly]
    left = min(xs)  # the lean leaves a sliver of space here; trim it so the logo centres exactly
    return max(xs) - left, {role: [[(px - left, py) for px, py in poly] for poly in polys] for role, polys in layers.items()}


def word(extra=0):
    return assemble([(big_e(), 0), (small_l(), 8 + extra), (dumbbell(), 8 + extra), (small_a(), 7 + extra)])


W, SYMBOL = assemble([(dumbbell(), 0)])
WORD_W, WORD = word()
SMALL_W, COMPACT = word(4)


def path(polys, scale=1.0, dx=0.0, dy=0.0):
    return "".join("M" + "L".join(f"{n(x * scale + dx)} {n(y * scale + dy)}" for x, y in poly) + "Z" for poly in polys)


def paint(layers, colours, scale=1.0, dx=0.0, dy=0.0):
    """[(path, colour)] for the layers that have a colour, bottom first."""
    return [(path(layers[r], scale, dx, dy), colours[r]) for r in ("text", "base", "hi", "lo") if layers[r] and r in colours]


def facets(text):
    return {"text": text, "base": LIME, "hi": HI, "lo": LO}


def flat(text, accent):
    return {"text": text, "base": accent}


def svg(view, body, title="Elha", bg=None):
    x, y, w, h = view
    back = f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" fill="{bg}"/>' if bg else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{n(x)} {n(y)} {n(w)} {n(h)}" '
            f'width="{n(w)}" height="{n(h)}" role="img" aria-label="{title}"><title>{title}</title>{back}{body}</svg>\n')


def shapes(items):
    return "".join(f'<path fill="{fill}" d="{d}"/>' for d, fill in items)


def write(name, text):
    target = ROOT / name
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text)


# ---- Logo exports: (colours, optional background)
MODES = {
    "dark-background": (facets(TEXT_DARK), INK), "on-dark": (facets(TEXT_DARK), None),
    "flat-on-dark": (flat(TEXT_DARK, LIME), None),
    "light-background": (flat(TEXT_LIGHT, DEEP), PAPER), "on-light": (flat(TEXT_LIGHT, DEEP), None),
    "mono-black": (flat("#000000", "#000000"), None), "mono-white": (flat("#FFFFFF", "#FFFFFF"), None),
}


def export_logos():
    for mode, (colours, bg) in MODES.items():
        m = 40 if bg else 0
        for kind, width, layers in (("wordmark", WORD_W, WORD), ("compact", SMALL_W, COMPACT), ("symbol", W, SYMBOL)):
            write(f"branding/exports/svg/elha-{kind}-{mode}.svg",
                  svg((-m, -m, width + 2 * m, 100 + 2 * m), shapes(paint(layers, colours)), bg=bg))
        # Horizontal: symbol, a hairline divider, then the name in one colour so the H is not said twice.
        name = {"text": colours["text"], "base": colours["text"]}
        x = W + 26
        rule = [(f"M{n(x)} 8H{n(x + 3)}V92H{n(x)}Z", colours["text"])]
        body = shapes(paint(SYMBOL, colours) + rule + paint(WORD, name, 0.7, x + 29, 15))
        write(f"branding/exports/svg/elha-horizontal-{mode}.svg",
              svg((-m, -m, x + 29 + WORD_W * 0.7 + 2 * m, 100 + 2 * m), body, bg=bg))
    write("branding/source/elha-symbol.svg", svg((0, 0, W, 100), shapes(paint(SYMBOL, facets(INK)))))
    write("branding/source/elha-wordmark.svg", svg((0, 0, WORD_W, 100), shapes(paint(WORD, facets(INK)))))


def centred(side, width):
    s = width / W
    return {"scale": s, "dx": (side - width) / 2, "dy": (side - 100 * s) / 2}


# ---- App icon: the dumbbell H across 79.5% of the tile
FILL = 0.795


def export_icons():
    grey = {"base": "#E4E4E4", "hi": "#FFFFFF", "lo": "#B4B4B4"}
    for name, bg, colours in (("elha-icon", INK, facets(INK)), ("elha-icon-lime", LIME, flat(INK, INK)), ("elha-icon-tinted", "#000000", grey)):
        write(f"branding/app-icons/{name}.svg",
              svg((0, 0, 1024, 1024), shapes(paint(SYMBOL, colours, **centred(1024, 1024 * FILL))), "Elha app icon", bg=bg))
    entries = [("elha-icon.png", None), ("elha-icon-dark.png", "dark"), ("elha-icon-tinted.png", "tinted")]
    images = []
    for filename, look in entries:
        image = {"filename": filename, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
        if look: image["appearances"] = [{"appearance": "luminosity", "value": look}]
        images.append(image)
    info = {"author": "xcode", "version": 1}
    base = "native/Forma/Assets.xcassets/"
    write(base + "AppIcon.appiconset/Contents.json", json.dumps({"images": images, "info": info}, indent=2) + "\n")
    write(base + "LaunchMark.imageset/Contents.json", json.dumps({"images": [
        {"filename": f"launch-mark@{s}x.png", "idiom": "universal", "scale": f"{s}x"} for s in (1, 2, 3)
    ], "info": info}, indent=2) + "\n")


# ---- Android vectors
def vector(name, size, view, items, note, folder="drawable"):
    paths = "".join(f'    <path\n        android:fillColor="{fill}"\n        android:pathData="{d}" />\n' for d, fill in items)
    write(f"android/app/src/main/res/{folder}/{name}.xml",
          '<?xml version="1.0" encoding="utf-8"?>\n'
          f'<!-- Generated by branding/source/build.py. {note} -->\n'
          '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
          f'    android:width="{n(size[0])}dp"\n    android:height="{n(size[1])}dp"\n'
          f'    android:viewportWidth="{n(view[0])}"\n    android:viewportHeight="{n(view[1])}">\n{paths}</vector>\n')


def tile(side, inset=0.0):
    """Rounded square, as the launcher icon looks."""
    a, b = inset, side - inset
    r = (b - a) * 0.225
    q = f"A{n(r)} {n(r)} 0 0 1 "
    return (f"M{n(a + r)} {n(a)}H{n(b - r)}{q}{n(b)} {n(a + r)}V{n(b - r)}{q}{n(b - r)} {n(b)}"
            f"H{n(a + r)}{q}{n(a)} {n(b - r)}V{n(a + r)}{q}{n(a + r)} {n(a)}Z")


def export_android():
    white = "#FFFFFFFF"
    metal, ink = facets(INK), "@color/forma_ink"
    # 72dp of the 108dp canvas is visible; 79.5% of that stays inside the 66dp safe circle.
    launcher = centred(108, 72 * FILL)
    vector("ic_launcher_foreground", (108, 108), (108, 108), paint(SYMBOL, metal, **launcher), "Launcher symbol.")
    vector("ic_launcher_monochrome", (108, 108), (108, 108), paint(SYMBOL, {"base": white}, **launcher), "Themed icon; tinted by the launcher.")
    vector("ic_stat_forma", (24, 24), (24, 24), paint(SYMBOL, {"base": white}, **centred(24, 23)), "Status bar icon; the system uses its alpha.")
    vector("elha_symbol", (W, 100), (W, 100), paint(SYMBOL, metal), "For dark backgrounds.")
    on_tile = [(tile(100), ink)] + paint(SYMBOL, metal, **centred(100, 78))
    vector("elha_tile", (100, 100), (100, 100), on_tile, "Symbol on its dark tile, for light backgrounds.")
    vector("elha_splash", (288, 288), (288, 288), [(tile(288, 100), ink)] + paint(SYMBOL, metal, **centred(288, 88 * .78)), "System launch screen, light.")
    vector("elha_splash", (288, 288), (288, 288), paint(SYMBOL, metal, **centred(288, 104)), "System launch screen, dark.", "drawable-night")
    vector("elha_wordmark_dark", (WORD_W, 100), (WORD_W, 100), paint(WORD, facets(TEXT_DARK)), "For dark backgrounds.")
    vector("elha_wordmark_light", (WORD_W, 100), (WORD_W, 100), paint(WORD, flat(TEXT_LIGHT, DEEP)), "For light backgrounds.")
    vector("ic_widget_brand", (SMALL_W * .13, 13), (SMALL_W, 100),
           paint(COMPACT, flat("@color/widget_text", "@color/widget_accent_text")), "Compact wordmark for widgets.")
    vector("ic_widget_symbol", (48, 48), (100, 100), paint(SYMBOL, {"base": "@color/widget_accent_text"}, **centred(100, 100)), "Symbol for the empty widget.")


# ---- Swift
def swift_layers(name, layers):
    rows = []
    for role in ("text", "base", "hi", "lo"):
        polys = ",\n".join("            [" + ", ".join(f"({n(x)}, {n(y)})" for x, y in poly) + "]" for poly in layers[role])
        rows.append(f"        {role}: [" + (f"\n{polys}\n        ]" if polys else "]"))
    return f"    static let {name} = ElhaArtwork(\n        width: {n(max(x for ps in layers.values() for p in ps for x, _ in p))},\n" + ",\n".join(rows) + "\n    )\n"


def export_swift():
    write("native/Shared/ElhaLogo.swift", '''import SwiftUI

// Generated by branding/source/build.py. Do not edit by hand.

/// Straight-edged artwork on a cap height of 100, split by colour role.
struct ElhaArtwork {
    typealias Polygon = [(CGFloat, CGFloat)]
    var width: CGFloat
    var text: [Polygon]
    var base: [Polygon]
    var hi: [Polygon]
    var lo: [Polygon]

    var aspectRatio: CGFloat { width / 100 }

''' + "\n".join([swift_layers("symbol", SYMBOL), swift_layers("wordmark", WORD), swift_layers("compact", COMPACT)]) + '''}

/// One colour layer, scaled to fit and centred.
struct ElhaLayer: Shape {
    var polygons: [ElhaArtwork.Polygon]
    var width: CGFloat

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / width, rect.height / 100)
        let left = rect.midX - width * scale / 2
        let top = rect.midY - 50 * scale
        var path = Path()
        for polygon in polygons {
            for (index, point) in polygon.enumerated() {
                let target = CGPoint(x: left + point.0 * scale, y: top + point.1 * scale)
                if index == 0 { path.move(to: target) } else { path.addLine(to: target) }
            }
            path.closeSubpath()
        }
        return path
    }
}

/// Draws the artwork. Facets need a dark background; without them it is flat.
struct ElhaLogo: View {
    var artwork: ElhaArtwork
    var text: Color = .clear
    var accent: Color
    var facets: (light: Color, shade: Color)?

    var body: some View {
        ZStack {
            layer(artwork.text).fill(text)
            layer(artwork.base).fill(accent)
            if let facets {
                layer(artwork.hi).fill(facets.light)
                layer(artwork.lo).fill(facets.shade)
            }
        }
        .aspectRatio(artwork.aspectRatio, contentMode: .fit)
    }

    private func layer(_ polygons: [ElhaArtwork.Polygon]) -> ElhaLayer {
        ElhaLayer(polygons: polygons, width: artwork.width)
    }
}
''')


if __name__ == "__main__":
    export_logos(); export_icons(); export_android(); export_swift()
    print("symbol", n(W), "x 100 | wordmark", n(WORD_W), "x 100 | compact", n(SMALL_W), "x 100")
