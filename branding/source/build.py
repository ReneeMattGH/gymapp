#!/usr/bin/env python3
"""Single source of the Elha logo. Writes every vector asset and platform resource.

    python3 branding/source/build.py          # SVG, Android vectors, Swift shapes
    node branding/source/render.cjs           # PNG, PDF and app icon bitmaps (needs Playwright)

Never edit the generated files by hand. Colours are the app's existing tokens.
"""
import json, math, pathlib, re

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "branding"
LIME, INK, PAPER, DEEP = "#C7FA4F", "#070806", "#F3F4EC", "#4F6E00"  # accent, ink, paper, accentText (light)
TEXT_DARK, TEXT_LIGHT = "#F3F6EE", "#101408"

# ---- Geometry. Cap height 100. Stem 24; shoulder 34 outside, 10 inside; lift gap 7. All arcs share a centre.
T, W, R, BAR, GAP = 24, 88, 34, 40, 7
CX, CY = W - R, BAR + R


def n(value):
    text = f"{value:.3f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def edge(x):
    return CY - math.sqrt((R + GAP) ** 2 - (x - CX) ** 2)


H_BASE = (f"M0 0H{T}V{BAR}H{CX}A{R} {R} 0 0 1 {W} {CY}V100H{W - T}V{CY}"
          f"A{R - T} {R - T} 0 0 0 {CX} {BAR + T}H{T}V100H0Z")
H_LIFT = f"M{W - T} 0H{W}V{n(edge(W))}A{R + GAP} {R + GAP} 0 0 0 {W - T} {n(edge(W - T))}Z"
SYMBOL = H_BASE + H_LIFT
E = "M0 0H62V21H24V39.5H56V60.5H24V75A4 4 0 0 0 28 79H62V100H28A28 28 0 0 1 0 72Z"
L = "M0 0H24V66A10 10 0 0 0 34 76H60V100H34A34 34 0 0 1 0 66Z"
# The round top overshoots by 1.5 so it looks the same height as the flat letters.
A = ("M0 100V42.5A44 44 0 0 1 44 -1.5A44 44 0 0 1 88 42.5V100H64V79H24V100Z"
     "M24 58H64V42.5A20 20 0 0 0 44 22.5A20 20 0 0 0 24 42.5Z")
WIDTH = {"E": 62, "L": 60, "H": W, "A": W}
KERN = {"EL": 17, "LH": 13, "HA": 16}
ARITY = {"M": 2, "L": 2, "H": 1, "V": 1, "A": 7, "C": 6, "Z": 0}


def commands(path):
    for letter, args in re.findall(r"([MLHVACZ])([^MLHVACZ]*)", path):
        yield letter, [float(v) for v in re.findall(r"-?\d*\.?\d+", args)]


def move(path, scale=1.0, dx=0.0, dy=0.0):
    out = ""
    for c, v in commands(path):
        if c in "ML": v = [v[0] * scale + dx, v[1] * scale + dy]
        elif c == "H": v = [v[0] * scale + dx]
        elif c == "V": v = [v[0] * scale + dy]
        elif c == "A": v = [v[0] * scale, v[1] * scale, v[2], v[3], v[4], v[5] * scale + dx, v[6] * scale + dy]
        out += c + " ".join(n(x) for x in v)
    return out


def word(extra=0):
    """(width, path of E L A, path of H). `extra` opens the spacing for small sizes."""
    x, letters, h = 0, "", ""
    for i, ch in enumerate("ELHA"):
        path = {"E": E, "L": L, "H": SYMBOL, "A": A}[ch]
        if ch == "H": h = move(path, dx=x)
        else: letters += move(path, dx=x)
        x += WIDTH[ch] + (KERN["ELHA"[i:i + 2]] + extra if i < 3 else 0)
    return x, letters, h


WORD_W, WORD_LETTERS, WORD_H = word()
SMALL_W, SMALL_LETTERS, SMALL_H = word(7)


def svg(view, body, title="Elha", bg=None):
    x, y, w, h = view
    back = f'<rect x="{n(x)}" y="{n(y)}" width="{n(w)}" height="{n(h)}" fill="{bg}"/>' if bg else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{n(x)} {n(y)} {n(w)} {n(h)}" '
            f'width="{n(w)}" height="{n(h)}" role="img" aria-label="{title}"><title>{title}</title>{back}{body}</svg>\n')


def p(path, fill):
    return f'<path fill="{fill}" d="{path}"/>'


def write(path, text):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


# ---- Logo exports: (letters, H, optional background)
MODES = {
    "on-dark": (TEXT_DARK, LIME, None), "on-light": (TEXT_LIGHT, DEEP, None),
    "mono-black": ("#000000", "#000000", None), "mono-white": ("#FFFFFF", "#FFFFFF", None),
    "dark-background": (TEXT_DARK, LIME, INK), "light-background": (TEXT_LIGHT, DEEP, PAPER),
}
TILE = 170  # tile side in the horizontal logo; the word sits centred beside it


def pad(view, bg, amount=60):
    x, y, w, h = view
    return (x - amount, y - amount, w + 2 * amount, h + 2 * amount) if bg else view


def rounded(side, radius):
    return f"M{n(radius)} 0H{n(side - radius)}A{n(radius)} {n(radius)} 0 0 1 {n(side)} {n(radius)}V{n(side - radius)}A{n(radius)} {n(radius)} 0 0 1 {n(side - radius)} {n(side)}H{n(radius)}A{n(radius)} {n(radius)} 0 0 1 0 {n(side - radius)}V{n(radius)}A{n(radius)} {n(radius)} 0 0 1 {n(radius)} 0Z"


def export_logos():
    for mode, (text, accent, bg) in MODES.items():
        name = lambda kind: f"branding/exports/svg/elha-{kind}-{mode}.svg"
        write(name("wordmark"), svg(pad((0, -2, WORD_W, 104), bg), p(WORD_LETTERS, text) + p(WORD_H, accent), bg=bg))
        write(name("compact"), svg(pad((0, -2, SMALL_W, 104), bg), p(SMALL_LETTERS, text) + p(SMALL_H, accent), bg=bg))
        write(name("symbol"), svg(pad((0, 0, W, 100), bg), p(SYMBOL, accent), bg=bg))
        # Horizontal: tile then name. The tile keeps it from reading as "HELHA".
        k = 0.98
        cut = move(SYMBOL, k, (TILE - W * k) / 2, (TILE - 100 * k) / 2)
        tile = f'<path fill="{accent}" fill-rule="evenodd" d="{rounded(TILE, TILE * .225)}{cut}"/>'
        dy = (TILE - 100) / 2
        body = tile + p(move(WORD_LETTERS + WORD_H, dx=TILE + 44, dy=dy), text)
        write(name("horizontal"), svg(pad((0, 0, TILE + 44 + WORD_W, TILE), bg), body, bg=bg))
    write("branding/source/elha-symbol.svg", svg((0, 0, W, 100), p(H_BASE, INK) + p(H_LIFT, INK)))
    write("branding/source/elha-wordmark.svg",
          svg((0, -2, WORD_W, 104), p(WORD_LETTERS, INK) + p(WORD_H, INK)))
    guide = "".join(f'<circle cx="{CX}" cy="{CY}" r="{r}" fill="none" stroke="{DEEP}" stroke-width=".5"/>'
                    for r in (R - T, R, R + GAP))
    guide += "".join(f'<path d="M{x} -12V112" stroke="{DEEP}" stroke-width=".35"/>' for x in (0, T, CX, W - T, W))
    guide += "".join(f'<path d="M-12 {y}H100" stroke="{DEEP}" stroke-width=".35"/>' for y in (0, BAR, BAR + T, CY, 100))
    write("branding/documentation/elha-symbol-construction.svg",
          svg((-20, -20, 128, 160), p(SYMBOL, LIME) + guide, "Construction of the Elha symbol", bg=PAPER))


# ---- App icon: the symbol at 58% of the tile height, centred
def icon(bg, fg, side=1024, k=0.58):
    s = side * k / 100
    body = p(move(SYMBOL, s, (side - W * s) / 2, (side - 100 * s) / 2), fg)
    return svg((0, 0, side, side), body, "Elha app icon", bg=bg)


def export_icons():
    write("branding/app-icons/elha-icon.svg", icon(INK, LIME))
    write("branding/app-icons/elha-icon-lime.svg", icon(LIME, INK))
    write("branding/app-icons/elha-icon-tinted.svg", icon("#000000", "#FFFFFF"))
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
def vector(path, size, view, items, note):
    paths = "".join(f'    <path\n        android:fillColor="{fill}"\n        android:pathData="{d}" />\n' for d, fill in items)
    write(f"android/app/src/main/res/drawable/{path}.xml",
          '<?xml version="1.0" encoding="utf-8"?>\n'
          f'<!-- Generated by branding/source/build.py. {note} -->\n'
          '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
          f'    android:width="{n(size[0])}dp"\n    android:height="{n(size[1])}dp"\n'
          f'    android:viewportWidth="{n(view[0])}"\n    android:viewportHeight="{n(view[1])}">\n{paths}</vector>\n')


def centred(side, height):
    s = height / 100
    return move(SYMBOL, s, (side - W * s) / 2, (side - height) / 2)


def export_android():
    white = "#FFFFFFFF"
    # 72dp of the 108dp canvas is visible; 42dp gives the same 58% as iOS and stays inside the 66dp safe circle.
    vector("ic_launcher_foreground", (108, 108), (108, 108), [(centred(108, 42), "@color/forma_lime")], "Launcher symbol.")
    vector("ic_launcher_monochrome", (108, 108), (108, 108), [(centred(108, 42), white)], "Themed icon; tinted by the launcher.")
    vector("ic_stat_forma", (24, 24), (24, 24), [(centred(24, 19), white)], "Status bar icon; the system uses its alpha.")
    vector("elha_symbol", (W, 100), (W, 100), [(SYMBOL, white)], "Tinted where it is used.")
    vector("elha_splash", (288, 288), (288, 288), [(centred(288, 72), "@color/widget_accent_text")], "System launch screen, Android 12 and later.")
    shift = lambda d: move(d, dy=2)
    vector("elha_wordmark_letters", (WORD_W, 104), (WORD_W, 104), [(shift(WORD_LETTERS), white)], "E, L and A; layered with elha_wordmark_h.")
    vector("elha_wordmark_h", (WORD_W, 104), (WORD_W, 104), [(shift(WORD_H), white)], "The H; layered with elha_wordmark_letters.")
    vector("ic_widget_brand", (SMALL_W / 10.4, 10), (SMALL_W, 104),
           [(shift(SMALL_LETTERS), "@color/widget_text"), (shift(SMALL_H), "@color/widget_accent_text")], "Compact wordmark for widgets.")
    vector("ic_widget_symbol", (42, 42), (100, 100), [(centred(100, 100), "@color/widget_accent_text")], "Symbol for the empty widget.")


# ---- Swift shapes. Arcs become cubic curves so there is no clockwise ambiguity.
def swift_body(path):
    lines, x, y = [], 0.0, 0.0
    pt = lambda a, b: f"at({n(a)}, {n(b)})"
    for c, v in commands(path):
        if c == "Z": lines.append("path.closeSubpath()"); continue
        if c == "A":
            r, large, sweep, x2, y2 = v[0], v[3], v[4], v[5], v[6]
            assert not large, "split arcs over 180 degrees"
            dx, dy = x2 - x, y2 - y
            d = math.hypot(dx, dy)
            h = math.sqrt(max(r * r - d * d / 4, 0)) * (1 if sweep else -1)
            cx, cy = (x + x2) / 2 - dy / d * h, (y + y2) / 2 + dx / d * h
            a1, a2 = math.atan2(y - cy, x - cx), math.atan2(y2 - cy, x2 - cx)
            if sweep and a2 < a1: a2 += 2 * math.pi
            if not sweep and a2 > a1: a2 -= 2 * math.pi
            k = 4 / 3 * math.tan((a2 - a1) / 4) * r
            c1 = (x - k * math.sin(a1), y + k * math.cos(a1))
            c2 = (x2 + k * math.sin(a2), y2 - k * math.cos(a2))
            lines.append(f"path.addCurve(to: {pt(x2, y2)}, control1: {pt(*c1)}, control2: {pt(*c2)})")
            x, y = x2, y2
            continue
        if c in "ML": x, y = v
        elif c == "H": x = v[0]
        elif c == "V": y = v[0]
        lines.append(f"path.{'move' if c == 'M' else 'addLine'}(to: {pt(x, y)})")
    return "\n".join("        " + line for line in lines)


def shape(name, doc, width, height, dy, path):
    return f'''/// {doc}
struct {name}: Shape {{
    static let aspectRatio: CGFloat = {n(width)} / {n(height)}

    func path(in rect: CGRect) -> Path {{
        let scale = min(rect.width / {n(width)}, rect.height / {n(height)})
        let left = rect.midX - {n(width)} * scale / 2
        let top = rect.midY - {n(height)} * scale / 2
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {{
            CGPoint(x: left + x * scale, y: top + (y + {n(dy)}) * scale)
        }}
        var path = Path()
{swift_body(path)}
        return path
    }}
}}
'''


def export_swift():
    write("native/Shared/ElhaLogo.swift",
          "import SwiftUI\n\n// Generated by branding/source/build.py. Do not edit by hand.\n\n"
          + "\n".join([
              shape("ElhaSymbol", "The signature H.", W, 100, 0, SYMBOL),
              shape("ElhaWordmarkLetters", "E, L and A of the wordmark. Layer with `ElhaWordmarkH`.", WORD_W, 104, 2, WORD_LETTERS),
              shape("ElhaWordmarkH", "The H of the wordmark, in the same frame as `ElhaWordmarkLetters`.", WORD_W, 104, 2, WORD_H),
              shape("ElhaCompactLetters", "E, L and A with wider spacing, for heights under about 14 points.", SMALL_W, 104, 2, SMALL_LETTERS),
              shape("ElhaCompactH", "The H in the same frame as `ElhaCompactLetters`.", SMALL_W, 104, 2, SMALL_H),
          ]) + '''
/// The full wordmark at a given height. `compact` opens the spacing for small sizes.
struct ElhaWordmark: View {
    var height: CGFloat
    var text: Color
    var accent: Color
    var compact = false

    var body: some View {
        ZStack {
            if compact {
                ElhaCompactLetters().fill(text)
                ElhaCompactH().fill(accent)
            } else {
                ElhaWordmarkLetters().fill(text)
                ElhaWordmarkH().fill(accent)
            }
        }
        .frame(
            width: height * (compact ? ElhaCompactLetters.aspectRatio : ElhaWordmarkLetters.aspectRatio),
            height: height
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Elha")
    }
}
''')


if __name__ == "__main__":
    export_logos(); export_icons(); export_android(); export_swift()
    print("wordmark width", n(WORD_W), "| symbol", W, "x 100 | lift edge", n(edge(W)), n(edge(W - T)))
