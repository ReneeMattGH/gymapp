# Forma design system

Shared by the SwiftUI app (`native/`) and the Compose app (`android/`). A change
to a value here has to be made on both platforms.

## Colour

Unchanged. Tokens live in `native/Forma/Core/Theme.swift` and
`android/.../ui/theme/Color.kt`. Screens use tokens, never new literals.

## Type

Space Grotesk for display, Inter for body.

| Role | Face | Size |
| --- | --- | --- |
| Hero title / hero metric | Display bold | 32 / 26 |
| Page title | Display bold | 30 |
| Section heading | Display semibold | 18 |
| Set-logging value | Display bold | 30 |
| Body | Inter | 13–15 |
| Metadata | Inter | 11–12 |
| Tab label | Inter medium/semibold | 10 |

## Spacing and radius

Spacing 4, 8, 12, 16, 20, 24, 32, 48. Screen margin 20, section gap 20.
Radius: rows 14, cards 20, hero cards 26, buttons and navigation fully round.

## Components

| Component | Spec |
| --- | --- |
| Primary button | Capsule, min height 54, accent gradient, 16 semibold |
| Secondary button | Capsule, min height 48, surface, strong border |
| Text field | Min height 52, radius 14 |
| Card | Radius 20, 1px border, padding 16 |
| Stat tile | Radius 20, padding 16, value 28 |
| Progress ring (weekly) | 104, line 11, fills over 600 ms |
| Set stepper | 64 round; reps ±1, weight ±2.5 kg or ±5 lb |
| Tab bar | Floating capsule, height 68, inset 16/8, raised surface, sliding accent indicator (260 ms) |

## Motion

Press scale 0.98 (160 ms). No looping motion outside loading states. Respect
Reduce Motion (iOS) and the animator duration scale (Android).

## Shared patterns

`Patterns.kt` on Android, the "Shared patterns" section of `Components.swift` on iOS.

| Pattern | Spec | Used by |
| --- | --- | --- |
| Segmented control | Height 48, sliding accent pill | Progress range, account mode, Community sections |
| Stat strip | Equal columns, value 24 | Profile |
| Group card | One card, rows divided by 1px | Profile settings, personal records |
| Bar row | 8 high bar, label and value above | Muscle balance |

## Analytics

Computed only from logged, non-warm-up sets in completed sessions.
- Muscle balance: sets per primary muscle group in the selected range.
- Personal records: heaviest weighted set per exercise; the change line compares
  the top weight of the last two sessions that included it.
