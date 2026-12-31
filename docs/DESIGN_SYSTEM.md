# Elha design system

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
| Tab bar | Floating capsule, height 66, inset 20/8, raised surface. Active tab opens to a 124 lime pill with its name (300 ms) |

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

## Home and Progress dashboard

Both platforms build these screens from the same parts: `Dashboard.kt` on Android and
`Dashboard.swift` on iOS. `DashboardSpec` and `DashboardType` hold the same numbers in each.
Change both together. Icons come from `branding/source/icons.py`, which writes both platforms.

Principles

- Lime means one of three things: your data, the selected date, or the one action to take. Period
  switches and icon buttons stay neutral.
- A plate is a workout. The weekly goal and the sessions chart both count in plates.
- One number leads each card. Labels are quiet, and context sits underneath in a full sentence or
  a comparison with your own history.
- No card inside a card. Tabs under charts are text with a rule.

| Surface | Use | Look |
| --- | --- | --- |
| Feature | the one goal and next-workout card | raised, radius 28, border lit from the top |
| Metric | day figures | raised, radius 22, no border |
| Analytics | charts and lists | base surface, radius 24, hairline border |

| Type role | Size and tracking |
| --- | --- |
| Hero | 68 bold, -5% |
| Value, metric | 38 and 32 semibold, about -3% |
| Page, section | 32 and 20 semibold |
| Title, label, caption, axis | 15, 13, 12.5, 12. Nothing smaller |

| Part | Value |
| --- | --- |
| Section gap, title gap, card gap | 34, 14, 10 |
| Goal plate | 10 high, 5 apart; the next one is outlined |
| Bars | 14 wide, 124 high, top corners 5, number on the selected bar only |
| Trend | 2 line, dashed average, range labels on the right, monotone curve |
| Date cell | 48 by 72, selected pill radius 18 |
| Motion | selection 200 ms, charts 420 ms, goal 480 ms plus 60 per plate; off with reduced motion |

Tab order: Home, Workouts, Community, Progress, Profile.

Data comes from logged sessions only (`TrainingStats`). Volume is weight times reps over sets
with a weight. "Usually" is the average training day of the last four weeks. The weekly comparison
uses the same number of days of last week. Elha stores no heart-rate history, so there is no
heart-rate chart.
