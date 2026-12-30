# Elha brand

![Size test](documentation/size-test.png)

## The idea

The H is one continuous curve with its right stem lifted clear of it: the base you
have built, and the next step above it. That is what training is, without drawing a
dumbbell. The same shoulder shapes the L, and the A repeats the arch, so the four
letters belong to each other.

## Construction

On a cap height of 100: stem 24, width 88, shoulder radius 34 outside and 10 inside,
gap 7. The shoulder, its inner edge and the cut on the lifted stem share one centre.
See `documentation/elha-symbol-construction.svg`.

## Which file to use

| Need | File |
| --- | --- |
| Default logo | `exports/svg/elha-wordmark-*` |
| Avatar, favicon, tight spaces | `exports/svg/elha-symbol-*` |
| Name beside a tile: website header, partner lists | `exports/svg/elha-horizontal-*` |
| Under about 14 px high | `exports/svg/elha-compact-*` (same letters, wider spacing) |
| One-colour print, merchandise | `*-mono-black`, `*-mono-white` |
| Store listing | `app-icons/elha-icon-1024.png`, `app-icons/elha-play-store-512.png` |

`on-dark` and `on-light` have transparent backgrounds. `dark-background` and
`light-background` include the ink or paper colour. PNG and PDF copies sit beside
`svg/`.

## Colour

Existing app tokens only.

| Use | Dark | Light |
| --- | --- | --- |
| H | `#C7FA4F` | `#4F6E00` |
| E, L, A | `#F3F6EE` | `#101408` |
| Background | `#070806` | `#F3F4EC` |

Lime on paper is too faint to read, so light backgrounds use the deep lime.

## Rules

- Keep clear space of one stem (about a quarter of the height) on every side.
- Smallest sizes: symbol 16 px, compact 9 px, wordmark 14 px high.
- The H is always one colour. Do not colour the lifted stem separately: it then reads as "ELh".
- Do not place the symbol directly beside the wordmark. The horizontal logo puts it in a tile to avoid "HELHA".
- No outlines, glow, gradients, slant or stretching.

## In the apps

| Place | iOS | Android |
| --- | --- | --- |
| App icon | `AppIcon.appiconset` (default, dark, tinted) | `ic_launcher` adaptive icon with a themed layer |
| Launch screen | `LaunchMark` in `Info.plist` | `elha_splash`, Android 12 and later |
| Shapes in code | `native/Shared/ElhaLogo.swift` | `elha_symbol`, `elha_wordmark_*` drawables |
| Notifications | App icon | `ic_stat_forma` |
| Widgets | `ElhaWordmark(compact: true)` | `ic_widget_brand` |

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

The five explored directions are in `concepts/`.
