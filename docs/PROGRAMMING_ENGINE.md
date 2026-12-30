# Workout programming engine

This document records the audit of the old generator, the architecture that
replaces it, and the rules the engine follows. The iOS implementation is
`native/Forma/Programming/`, the Android implementation is
`android/app/src/main/java/com/gymapp/android/domain/programming/`. Both are
pinned by `shared/programming-parity.json`.

## 1. Audit: why the old plans were weak

The old `PlanGenerator` (algorithm version 2) was deterministic but not
programmed. Every weakness below was visible in the code:

| # | Problem | Where |
|---|---------|-------|
| 1 | Exercise choice was `candidates[(dayIndex + slotIndex) % candidates.count]` — an index rotation over the whole library. No score, no reason, and the result depended on JSON file order. | `PlanGenerator.pickExercise` |
| 2 | Split was chosen from the number of training days only. 6 days was always push/pull/legs, even for a beginner; 7 days produced 7 sessions with no recovery day. | `templateSequence` |
| 3 | Slight variations (goal, experience, recovery, weekday pattern) never changed the split. | same |
| 4 | Sets were 2 (beginner) or 3, plus one for the first slot when advanced. Isolation, compound and core work all got the same prescription. | `setCount` |
| 5 | One rep range was reused for every exercise in the session, from goal and experience only. | `repRange` |
| 6 | No weekly volume calculation at all. Secondary muscles were ignored during generation. | — |
| 7 | No recovery check. Chest could be trained hard on Monday and Tuesday. | — |
| 8 | Muscle groups were neglected silently (arms and calves often got no direct work). | — |
| 9 | One week only: no programme length, no progression, no deload, no review point. | — |
| 10 | Session length was `8 + exercises * 6 + 4` minutes, not `sets × (work + rest)`. The validator then demanded the made-up number to be within 15 minutes of the request, so the two could contradict each other. | `estimatedMinutes` |
| 11 | Exercise count came from minutes only: 60 minutes meant 6 exercises, including 6 compounds for a beginner. | `exerciseCount` |
| 12 | Training history, missed sessions, RIR and performance were never read when building a plan. | — |
| 13 | No explanation of the split, the day or the exercise. | — |
| 14 | iOS and Android were two hand-ported copies with no shared fixtures, so drift was invisible. | `PlanGenerator.kt` header "ported rule-for-rule" |
| 15 | The AI path clamped values but accepted any structure, so an AI draft and an on-device plan were held to different standards. | `planFromAIPayload` |

## 2. Architecture

```
UserTrainingProfile ──► TrainingProfileSummary   (age, goal, experience, availability)
                            │
                            ▼
                     TrainingSplitSelector        (structure + rationale)
                            │
                            ▼
                     SessionBlueprints            (slot plan per day kind)
                            │
                            ▼
                     ExerciseSelectionEngine      (scored selection + volume caps)
                            │
                            ▼
                     PrescriptionRules            (sets, reps, rest, RIR)
                            │
                            ▼
                     session time fitting         (real sets × work + rest)
                            │
                            ▼
             VolumeModel ──► ProgrammeValidator ──► GeneratedProgramme
                            │                         (plan, split, volume,
                     RecoveryModel                     progression block, issues)
                            │
                            ▼
                     ProgressionPlanner  +  TrainingHistoryAnalyzer (adaptation)
```

`PlanGenerator.generateLocalPlan` now delegates to `ProgrammeEngine.build`.
`PlanGenerator.generateProgramme` returns the full output. A programme with any
validation **error** is not returned to the caller; warnings are reported.

## 3. Split selection

| Days | Structure | Reason |
|------|-----------|--------|
| 1 | Full body | One whole-body exposure |
| 2 | Full body ×2 | Two weekly exposures per muscle beats a split |
| 3 | Full body ×3 | Frequency with rest between sessions |
| 4 | Upper / lower | Alternate regions, two rest days inside the rotation |
| 5 | Upper / lower + full body | Adds frequency without stacking a region |
| 6 | Beginner: upper / lower; otherwise push / pull / legs ×2 | Beginners get the simpler rotation |
| 7 | 6 strength sessions + mobility day | Never 7 hard days |

The selected weekdays are used exactly. The engine never adds or drops a
session. A 7-day selection keeps one mobility day.

## 4. Muscle groups, volume and recovery

* Volume is counted per muscle group: direct sets from the primary muscle plus
  **half a set** per exercise that lists the group as secondary (one
  contribution per group, not per muscle inside the group).
* Weekly target ranges: beginner 8–14, intermediate 10–18, advanced 12–22 direct
  sets, scaled by goal (muscle 1.0, strength 0.9, general 0.85, endurance 0.75,
  mobility 0.55), by age (65+ ×0.8, under 18 ×0.75, 55+ ×0.9) and by consistency.
* The selector stops adding work for a group that reaches its weekly cap, and
  penalises a second core exercise in one session.
* Consecutive calendar days (including Sunday → Monday) are compared. A group
  with **8+ weighted sets on both days** is an error; 6+ is a warning. Only the
  large groups drive this rule (chest, back, shoulders, quads, hamstrings,
  glutes). Core, arms and calves tolerate frequent low-fatigue work.

## 5. Exercise selection

Each candidate is scored and the best score wins; ties break on exercise **id**
so the catalog order cannot change the plan. Points:

* +30 primary group match, +5 secondary only
* +25 exact movement pattern, +10 same pattern family, −12 different
* +18 compound for compound slots, −30 isolation for compound slots (and the
  reverse for isolation slots)
* +8 goal supported, +6 experience match, +20 preferred exercise
* −22 per earlier use this week, −12 if used in the last two sessions
* −40 if the pattern is already in the session, −12 for a repeated group,
  −35 for a second core exercise
* Hard filters: inactive, wrong category, difficulty above the user's level,
  equipment not owned, avoid list, duplicate, weekly volume cap.

Substitution keeps the movement pattern and primary muscle group and respects
equipment, difficulty and the avoid list. A limitation such as "knee pain"
removes jumping patterns only; the app never diagnoses.

## 6. Prescription

Sets, rep ranges, rest and RIR target come from goal × role × experience, for
example:

| Goal | Compound | Isolation |
|------|----------|-----------|
| Strength | 3–4 × 4–8, 150 s, RIR 2 | 2 × 8–12, 90 s |
| Muscle | 3–4 × 6–10, 120 s, RIR 1–2 | 2–3 × 10–15, 75 s |
| Endurance | 2 × 12–20, 45 s | 2 × 12–20, 45 s |
| General | 3 × 8–12, 90 s | 2–3 × 10–15, 60 s |

Sets are capped at 5 and never exceed 6; beginners at 3. RIR is written into
the exercise note, so it survives the current database schema.

## 7. Session length

`estimatedMinutes = 8 min warm-up + Σ sets × (reps × 3 s + rest) − last rest`.
Sessions are capped at 4 exercises (beginner), 5 (intermediate) and 6
(advanced). If a session overruns the window by more than 15 minutes the plan
fails validation; a shorter session is allowed and filler sets are never
invented.

## 8. Progression

`ProgressionPlanner` builds a block of 8 weeks, or 12 for advanced strength and
6 for mobility. Exercise selection stays fixed so progress can be measured;
repetitions move first, then one set on compounds, and a deload is placed only
in a block of 8+ weeks for intermediate and advanced users. Beginner blocks
have no forced deload.

## 9. Adaptation

`TrainingHistoryAnalyzer` reads only recorded data:

* Missed sessions in the current ISO week (planned day in the past with no
  completed session that day). Two or more missed sessions produce a
  "do not stack" recommendation, three or more also reduce volume.
* Extra sessions are counted and keep the next prescription unchanged.
* An exercise progresses when the last 8 recorded sets average at or above the
  top of the range with RIR ≤ 2; it stalls when the average falls below the
  bottom of the range.
* No history means no signals, never invented values.

The engine uses a 0.85 volume factor when consistency is below 60% with at
least four sessions in 28 days.

## 10. Validation

`ProgrammeValidator` (used by `PlanValidator.issues`) checks: training days
match availability, structure, known exercises, equipment, avoid list, weekly
volume per group, consecutive-day recovery, session length, exercise count,
compound-before-isolation order, repeated movement patterns, and set/rep/rest
bounds. Errors block the plan; warnings are reported.

## 11. Cross-platform parity

`shared/programming-parity.json` holds eight scenarios (2–7 days, beginner to
advanced, five goals, four equipment sets). Both
`ProgrammeEngineTests.swift` and `ProgrammeEngineTest.kt` read that file and
assert the same split identifier, day kinds and training weekdays. Both suites
also run the same scenario sweep (goals × levels × equipment × day patterns)
and assert that no realistic profile produces a validation error.

## 12. UI

The plan card shows the split name, the rationale, the weekly volume per group
and the progression summary. The day screen shows why the day exists. All text
comes from `ProgrammeNarrative` and the stored plan, never from a model.

## 13. Known limitations

* The multi-week block is derived from the active plan and goal, not stored as
  separate week rows. Historical sessions, plans and archives are untouched.
* AI plan drafts still go through the old `planFromAIPayload` clamping path.
  They are validated by the same `ProgrammeValidator`, but the AI is not yet
  asked to write explanations from the validated programme.
* The bundled library has gaps that the engine cannot invent around: few
  beginner hamstring-primary options, one shoulder-abduction exercise, no
  vertical pull without a bar. Those days get volume warnings instead of
  invalid plans.
* Recovery defaults are heuristics (weighted sets and consecutive days). They
  are not a medical guarantee and the app does not diagnose.
* `KeychainStoreTests` fails on this machine with `errSecMissingEntitlement`
  (−34018) in the simulator; it is unrelated to programming and was already
  failing before this work.

## 14. Version 4 (supersedes the sections above where they differ)

Found by running the version 3 engine on the profiles in
`shared/personalisation-profiles.json`:

| Problem in version 3 | Version 4 |
| --- | --- |
| Holds, face pulls and carries filled main-lift slots | Never used as main lifts; holds are labelled as timed |
| Bodyweight moves won ties over loadable lifts | Loadable lifts preferred for strength, muscle and general goals |
| "A or B" equipment records required both | Any one is enough; load-only kit is optional |
| Returning after a break changed nothing | Over 28 days since the last session: volume ×0.7, at most 3 sets, one more rep in reserve |
| Low-consistency factor could never apply | Compared with selected training days once 3 weeks of history exist |
| "Sore lower back" ignored | Barbell squat, Romanian and single-leg deadlift, kettlebell swing left out |
| Secondary-muscle sets counted as a quarter | Counted as half, as section 4 states |
| Beginners could get RIR 1 and 4 sets | RIR at least 2, at most 3 sets |
| Secondary goal unused | Sets the prescription for accessory and isolation work |
| Session estimate left out cool-down and transitions | 8 min warm-up + work + 1 min per change of exercise + 4 min cool-down; never above the chosen time |

Next-load guidance (`ProgressionAdvisor`) is shown in the active workout: add one
step only when every set at the top weight reached the top of the range.

### What is evidence-informed and what is a heuristic

* Evidence-informed principles: training each major muscle at least twice a
  week, weekly set volume as the main driver of muscle gain, heavier loads and
  longer rest for strength, stopping short of failure, progressive overload.
  Starting points: ACSM position stand on progression models in resistance
  training (Med Sci Sports Exerc, 2009); Schoenfeld, Ogborn and Krieger, dose-response
  of weekly sets (J Sports Sci, 2017).
* Heuristics chosen for this app and **not validated**: every numeric threshold
  (volume ranges, the 28-day and 0.7 return rule, age factors, recovery limits,
  selection scores, time estimate) and the limitation keyword lists.
* None of this has been reviewed by a qualified coach or clinician.

### Known gaps

* No time-based prescription for holds.
* The 60-exercise library limits home training: no row without a bench or bar,
  little direct hamstring or calf work.

## 15. Muscle priority and declared return

Both are stored with the training preferences (database migration
`v4_training_priorities` on iOS, Room 1→2 on Android). Plans pick them up when
they are built or rebuilt.

**Muscle priority** (up to two groups; ignored for a mobility goal): weekly
volume range ×1.25; an extra accessory slot when a session has room; one extra
set per exercise for the group (at most 3 for beginners, 5 otherwise, none when
returning); time is trimmed from other work first.

**Coming back after a break**: counts for 28 days from the day it is switched
on, with the same effect as a history gap (section 14). Saving again while it is
active does not extend it. The plan stays gentle until it is rebuilt.

**Recovery relief**: if back-to-back days would both load a large muscle with
12 or more weighted sets, sets come off the heavier day.

These factors are heuristics and have not been reviewed by a coach.
