# Elha brand

![Size test](documentation/size-test.png)

## The idea

The H is a hex dumbbell: two heavy heads, a grip, and a lighter plate on each end.
E and H are the big letters, in lime on black; L and A support them in white. The
ten-degree lean gives it drive, and the cut corners come from real hex weights.

## Construction

The dumbbell: heads 30 by 84, end plates 15 by 46, grip 30 by 23, gaps 4, lean 10
degrees. In the word it is scaled evenly so the H is as tall as the E. On that height
of 100, L and A are 63. Light comes from the top left, so each head has
a shaded right face, and the grip and the arms of the E are lit above and shaded below.

## Which file to use

| Need | File |
| --- | --- |
| Main logo | `exports/svg/elha-wordmark-dark-background` |
| Same, transparent | `exports/svg/elha-wordmark-on-dark` |
| Avatar, favicon, tight spaces | `exports/svg/elha-symbol-*` |
| Symbol and name side by side | `exports/svg/elha-horizontal-*` |
| Under about 20 px high | `exports/svg/elha-compact-*` (same letters, wider spacing) |
| One-colour print, merchandise | `*-mono-black`, `*-mono-white` |
| Store listing | `app-icons/elha-icon-1024.png`, `app-icons/elha-play-store-512.png` |

`flat-on-dark` has no facets: use it under 24 px. `on-dark` and `on-light` have transparent backgrounds. `dark-background` and
`light-background` include the ink or paper colour. PNG and PDF copies sit beside
`svg/`.

## Colour

Existing app tokens only.

| Use | Dark | Light |
| --- | --- | --- |
| E, H | `#C7FA4F` | `#4F6E00` |
| Lit facet | `#D8FF76` | none, flat |
| Shaded facet | `#AEEB3E` | none, flat |
| L, A | `#F3F6EE` | `#101408` |
| Background | `#070806` | `#F3F4EC` |

The facets are the two ends of the app's button gradient. Dark is the first choice.
Lime on paper is too faint, so light backgrounds use the flat deep lime, or the symbol
on its dark tile.

## Rules

- Keep clear space of one dumbbell head (about a third of the height) on every side.
- Smallest sizes: symbol 16 px wide, compact 13 px high, wordmark 20 px high.
- Do not pull the end plates off the H, straighten the lean or make L and A lime.
- No outlines, glow or drop shadows.

## In the apps

| Place | iOS | Android |
| --- | --- | --- |
| App icon | `AppIcon.appiconset` (default, dark, tinted) | `ic_launcher` adaptive icon with a themed layer |
| Launch screen | `LaunchMark` in `Info.plist` | `elha_splash`, Android 12 and later |
| Shapes in code | `native/Shared/ElhaLogo.swift` | `elha_symbol`, `elha_tile`, `elha_wordmark_*` drawables |
| Notifications | App icon | `ic_stat_forma` |
| Widgets | `WidgetWordmark` | `ic_widget_brand` |

`app-icons/elha-icon-lime.svg` is an alternate tile, ink on lime. It is not used by the apps.

## Rebuilding

```bash
python3 branding/source/build.py
node branding/source/render.cjs
```

`build.py` is the only source of the shapes and writes the app resources too.
`render.cjs` needs Playwright.

## Before launch

The mark was drawn from scratch, but no trademark search has been done. Have the name
and the symbol checked in your markets before printing or filing.

The earlier directions are in `concepts/`.
