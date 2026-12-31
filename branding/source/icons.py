#!/usr/bin/env python3
"""Elha interface icons. One drawing per icon, written out for Android and iOS.

    python3 branding/source/icons.py

24-unit grid, 1.75 stroke, round caps and joins. `solid` parts are filled when an icon is active.
Paths may use absolute M L H V C Z plus circle() and rect(); the output only has M L C Z.
"""
import pathlib, re

ROOT = pathlib.Path(__file__).resolve().parents[2]
K = 0.5523


def n(v):
    s = f"{v:.2f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def circle(x, y, r):
    k = r * K
    return (f"M{n(x)} {n(y-r)} C{n(x+k)} {n(y-r)} {n(x+r)} {n(y-k)} {n(x+r)} {n(y)} C{n(x+r)} {n(y+k)} {n(x+k)} {n(y+r)} {n(x)} {n(y+r)} "
            f"C{n(x-k)} {n(y+r)} {n(x-r)} {n(y+k)} {n(x-r)} {n(y)} C{n(x-r)} {n(y-k)} {n(x-k)} {n(y-r)} {n(x)} {n(y-r)} Z")


def rect(x, y, w, h, r):
    k = r * (1 - K)
    X, Y = x + w, y + h
    return (f"M{n(x+r)} {n(y)} L{n(X-r)} {n(y)} C{n(X-k)} {n(y)} {n(X)} {n(y+k)} {n(X)} {n(y+r)} L{n(X)} {n(Y-r)} C{n(X)} {n(Y-k)} {n(X-k)} {n(Y)} {n(X-r)} {n(Y)} "
            f"L{n(x+r)} {n(Y)} C{n(x+k)} {n(Y)} {n(x)} {n(Y-k)} {n(x)} {n(Y-r)} L{n(x)} {n(y+r)} C{n(x)} {n(y+k)} {n(x+k)} {n(y)} {n(x+r)} {n(y)} Z")


HOUSE = "M4 10.8 L10.9 4.6 C11.5 4.05 12.5 4.05 13.1 4.6 L20 10.8 V18 C20 19.1 19.1 20 18 20 H6 C4.9 20 4 19.1 4 18 Z"
PLATES = [rect(5.4, 4.75, 3.9, 14.5, 1.4), rect(14.7, 4.75, 3.9, 14.5, 1.4)]
FRIEND = "M3.25 19.25 C3.25 16.1 5.8 14.25 9 14.25 C12.2 14.25 14.75 16.1 14.75 19.25"
SELF = "M4.75 19.75 C4.75 16.4 8 14.25 12 14.25 C16 14.25 19.25 16.4 19.25 19.75"

ICONS = {  # name: (strokes, solid when active)
    "home": ([HOUSE, "M9.75 19.75 V15 H14.25 V19.75"], [HOUSE]),
    "workouts": (PLATES + ["M9.3 12 H14.7", "M2.5 9.25 V14.75", "M21.5 9.25 V14.75"], PLATES),
    "community": ([circle(9, 8.25, 3.35), FRIEND, "M15.6 5.1 C17.1 5.4 18.2 6.7 18.2 8.25 C18.2 9.8 17.1 11.1 15.6 11.4", "M17.6 14.6 C19.6 15.3 20.9 16.9 20.9 19.25"],
                  [circle(9, 8.25, 3.35), FRIEND + " Z"]),
    "progress": (["M3.5 17 L9.25 11.25 L13 15 L20.25 7.5", "M15.25 7 H20.75 V12.5"], []),
    "profile": ([circle(12, 8, 3.75), SELF], [circle(12, 8, 3.75), SELF + " Z"]),
    "bell": (["M6.25 10.25 C6.25 6.9 8.75 4.5 12 4.5 C15.25 4.5 17.75 6.9 17.75 10.25 C17.75 14 19 15.1 19.75 16.5 H4.25 C5 15.1 6.25 14 6.25 10.25 Z", "M9.9 19.6 C10.4 20.2 11.1 20.5 12 20.5 C12.9 20.5 13.6 20.2 14.1 19.6"], []),
    "flame": (["M12.4 3.5 C12.9 7.2 17.9 9.2 17.9 14.2 C17.9 17.8 15.3 20.5 12 20.5 C8.7 20.5 6.1 17.9 6.1 14.6 C6.1 12.1 7.4 10.5 8.6 9.4 C9 10.8 9.7 11.6 10.6 12 C10.3 9 10.8 5.9 12.4 3.5 Z"], []),
    "timer": ([circle(12, 13.5, 7), "M12 13.5 V9.75", "M9.75 3.5 H14.25"], []),
    "sets": (["M12 4 L20 8.5 L12 13 L4 8.5 Z", "M4 12.5 L12 17 L20 12.5", "M4 16.25 L12 20.75 L20 16.25"], []),
    "volume": (["M9 8.75 C7.4 7 8.6 3.75 12 3.75 C15.4 3.75 16.6 7 15 8.75", "M8.1 8.75 H15.9 C16.7 8.75 17.4 9.3 17.6 10.1 L19.4 17.9 C19.7 19.1 18.8 20.25 17.5 20.25 H6.5 C5.2 20.25 4.3 19.1 4.6 17.9 L6.4 10.1 C6.6 9.3 7.3 8.75 8.1 8.75 Z"], []),
    "calendar": ([rect(4, 5.25, 16, 15, 3), "M4 10.25 H20", "M8.25 3.5 V6.75", "M15.75 3.5 V6.75"], []),
    "library": (["M12 6.75 C9.9 5.2 7.1 4.6 4 4.75 V18 C7.1 17.85 9.9 18.45 12 20 C14.1 18.45 16.9 17.85 20 18 V4.75 C16.9 4.6 14.1 5.2 12 6.75 Z", "M12 6.75 V20"], []),
    "recovery": (["M5.5 18.5 C3.6 10.4 9.6 4.6 19.75 4.5 C20.2 14.4 14.2 20.6 5.5 18.5 Z", "M4 20.25 C6.4 15.6 9.7 12.3 14 10.25"], []),
    "trophy": (["M7.5 4.25 H16.5 V9.5 C16.5 12.2 14.6 14.25 12 14.25 C9.4 14.25 7.5 12.2 7.5 9.5 Z", "M7.5 6 H4.25 C4.25 9 5.4 10.75 7.75 11", "M16.5 6 H19.75 C19.75 9 18.6 10.75 16.25 11", "M12 14.25 V19.75", "M8.5 19.75 H15.5"], []),
    "play": ([], ["M8.5 6.3 C8.5 5.4 9.5 4.85 10.3 5.35 L18.9 10.9 C19.7 11.4 19.7 12.6 18.9 13.1 L10.3 18.65 C9.5 19.15 8.5 18.6 8.5 17.7 Z"]),
    "check": (["M5 12.75 L10 17.5 L19 7"], []),
    "plus": (["M12 5.25 V18.75", "M5.25 12 H18.75"], []),
    "open": (["M7.25 16.75 L16.75 7.25", "M8.75 7.25 H16.75 V15.25"], []),
    "up": (["M12 19 V5.25", "M6.25 11 L12 5.25 L17.75 11"], []),
    "down": (["M12 5 V18.75", "M6.25 13 L12 18.75 L17.75 13"], []),
    "forward": (["M9.5 5.75 L15.75 12 L9.5 18.25"], []),
}


def simple(path):
    """Rewrites H and V as L."""
    out, x, y = [], 0.0, 0.0
    for c, args in re.findall(r"([MLHVCZ])([^MLHVCZ]*)", path):
        v = [float(t) for t in re.findall(r"-?[\d.]+", args)]
        if c == "H": x = v[0]; c, v = "L", [x, y]
        elif c == "V": y = v[0]; c, v = "L", [x, y]
        elif c != "Z": x, y = v[-2], v[-1]
        out.append(c + " ".join(n(t) for t in v))
    return " ".join(out)


def main():
    icons = {k: ([simple(p) for p in a], [simple(p) for p in b]) for k, (a, b) in ICONS.items()}
    arr = lambda items, f: f(", ".join(f'"{p}"' for p in items))
    kt = "\n".join(
        f"    {k.upper()}(\n        strokes = " + (arr(a, "listOf({})".format) if a else "emptyList()")
        + ",\n        solid = " + (arr(b, "listOf({})".format) if b else "emptyList()") + ",\n    )," for k, (a, b) in icons.items())
    (ROOT / "android/app/src/main/java/com/gymapp/android/ui/components/ElhaIcon.kt").write_text(f'''package com.gymapp.android.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

// Generated by branding/source/icons.py. Do not edit by hand.

/** Interface icons on a 24-unit grid. [solid] parts are filled when the icon is active. */
enum class ElhaIcon(val strokes: List<String>, val solid: List<String>) {{
{kt}
}}

@Composable
fun ElhaGlyph(icon: ElhaIcon, size: Dp = 22.dp, tint: Color, active: Boolean = false, weight: Float = 1.75f, modifier: Modifier = Modifier) {{
    val strokes = remember(icon) {{ icon.strokes.map(::parse) }}
    val solid = remember(icon) {{ icon.solid.map(::parse) }}
    Canvas(modifier.size(size)) {{
        scale(this.size.width / 24f, pivot = Offset.Zero) {{
            if (active || strokes.isEmpty()) solid.forEach {{ drawPath(it, tint) }}
            strokes.forEach {{ drawPath(it, tint, style = Stroke(weight, cap = StrokeCap.Round, join = StrokeJoin.Round)) }}
        }}
    }}
}}

private fun parse(data: String): Path = PathParser().parsePathString(data).toPath()
''')
    sw = "\n".join(
        f"    static let {k} = ElhaIcon(\n        strokes: [" + ", ".join(f'"{p}"' for p in a) + "],\n        solid: ["
        + ", ".join(f'"{p}"' for p in b) + "]\n    )" for k, (a, b) in icons.items())
    (ROOT / "native/Forma/UI/ElhaIcon.swift").write_text(f'''import SwiftUI

// Generated by branding/source/icons.py. Do not edit by hand.

/// Interface icons on a 24-unit grid. `solid` parts are filled when the icon is active.
struct ElhaIcon {{
    let strokes: [Path]
    let solid: [Path]

    init(strokes: [String], solid: [String]) {{
        self.strokes = strokes.map(Self.parse)
        self.solid = solid.map(Self.parse)
    }}

{sw}

    /// Reads absolute M, L, C and Z commands.
    private static func parse(_ data: String) -> Path {{
        var path = Path()
        var command: Character = "M"
        var numbers: [CGFloat] = []
        func point(_ index: Int) -> CGPoint {{ CGPoint(x: numbers[index], y: numbers[index + 1]) }}
        for token in data.split(separator: " ") {{
            var text = token
            if let first = text.first, first.isLetter {{
                command = first
                text = text.dropFirst()
                if command == "Z" {{
                    path.closeSubpath()
                    continue
                }}
            }}
            guard let value = Double(text) else {{ continue }}
            numbers.append(CGFloat(value))
            switch (command, numbers.count) {{
            case ("M", 2):
                path.move(to: point(0))
                numbers = []
            case ("L", 2):
                path.addLine(to: point(0))
                numbers = []
            case ("C", 6):
                path.addCurve(to: point(4), control1: point(0), control2: point(2))
                numbers = []
            default:
                break
            }}
        }}
        return path
    }}
}}

struct ElhaGlyph: View {{
    var icon: ElhaIcon
    var size: CGFloat = 22
    var active = false
    var weight: CGFloat = 1.75

    var body: some View {{
        let scale = CGAffineTransform(scaleX: size / 24, y: size / 24)
        ZStack {{
            if active || icon.strokes.isEmpty {{
                ForEach(Array(icon.solid.enumerated()), id: \\.offset) {{ _, path in
                    path.applying(scale).fill(.foreground)
                }}
            }}
            ForEach(Array(icon.strokes.enumerated()), id: \\.offset) {{ _, path in
                path.applying(scale).stroke(
                    .foreground,
                    style: StrokeStyle(lineWidth: weight * size / 24, lineCap: .round, lineJoin: .round)
                )
            }}
        }}
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }}
}}
''')
    cells = "".join(
        f'<div><svg viewBox="0 0 24 24" width="{s}" height="{s}">'
        + "".join(f'<path d="{p}" fill="currentColor"/>' for p in (b if act or not a else []))
        + "".join(f'<path d="{p}" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"/>' for p in a)
        + "</svg></div>" for s, act in ((56, 0), (56, 1), (22, 0)) for a, b in icons.values())
    (ROOT / "branding/documentation/icons.html").write_text(
        f'<body style="margin:0;background:#070806;color:#F3F6EE;display:grid;grid-template-columns:repeat({len(icons)},72px);gap:12px 0;padding:16px">{cells}</body>')


main()
