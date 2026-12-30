#!/usr/bin/env python3
"""Independent check of the engine's golden output. Shares no code with either engine.

Recomputes duration, weekly volume, equipment, difficulty, restrictions, frequency
and consecutive-day load from shared/personalisation-golden.json and the exercise
library. Exit status 1 means a hard rule was broken.
"""
import json, pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
library = {e["id"]: e for e in json.loads((root / "native/Forma/Resources/exercises.json").read_text())}
profiles = json.loads((root / "shared/personalisation-profiles.json").read_text())["profiles"]
golden = json.loads((root / "shared/personalisation-golden.json").read_text())

GROUP = {}
for group, muscles in {
    "chest": "upper-chest middle-chest lower-chest chest",
    "back": "lats upper-back rhomboids traps spinal-erectors back lower-back",
    "shoulders": "front-deltoids side-deltoids rear-deltoids shoulders",
    "arms": "biceps triceps forearms",
    "quads": "quadriceps", "hamstrings": "hamstrings", "glutes": "glutes",
    "calves": "calves", "core": "rectus-abdominis transverse-abdominis obliques",
    "hips": "hip-flexors hip-adductors hip-abductors", "other": "full-body cardiovascular",
}.items():
    for muscle in muscles.split():
        GROUP[muscle] = group
ANY = {"goblet-squat", "romanian-deadlift", "face-pull", "pallof-press", "lat-pulldown", "seated-cable-row", "farmer-carry"}
OPTIONAL = {"split-squat": {"dumbbells"}, "walking-lunge": {"dumbbells"}, "standing-calf-raise": {"dumbbells"},
            "step-up": {"dumbbells"}, "hip-thrust": {"barbell"}, "glute-bridge": {"bench"}}
LEVEL = {"beginner": 0, "intermediate": 1, "advanced": 2}
MAJOR = ["chest", "back", "shoulders", "quads", "hamstrings", "glutes"]
ITEM = re.compile(r"^  (\S+) (\d+)x(\d+)-(\d+) rest (\d+) rir (\d+)$")

failures = []
for person in profiles:
    key, days, current = person["key"], {}, None
    for line in golden[key]:
        if line.startswith("day "):
            current = int(line.split()[1])
            days[current] = {"claimed": int(line.rsplit("| ", 1)[1].split()[0]), "items": []}
        elif (match := ITEM.match(line)):
            name, *numbers = match.groups()
            days[current]["items"].append((name, *map(int, numbers)))
    fail = lambda text: failures.append(f"{key}: {text}")
    if sorted(days) != sorted(person["weekdays"]):
        fail(f"training days {sorted(days)} differ from selected {person['weekdays']}")

    level = LEVEL[person["experience"]]
    if person["limitations"] and level == 2:
        level = 1
    equipment = set(person["equipment"]) | {"bodyweight"}
    weekly, frequency, per_day = {}, {}, {}
    for weekday, day in days.items():
        # 8 min warm-up, 3 s per rep (20 s floor), rest between sets, 60 s transitions, 4 min cool-down.
        work = sum(sets * (max(20, high * 3) + rest) - rest for _, sets, _, high, rest, _ in day["items"])
        minutes = int((480 + work + 60 * (len(day["items"]) - 1) + 240) / 60 + 0.5)
        if minutes != day["claimed"]:
            fail(f"day {weekday} claims {day['claimed']} min, recomputed {minutes}")
        if minutes > person["minutes"]:
            fail(f"day {weekday} takes {minutes} min, limit {person['minutes']}")
        names = [item[0] for item in day["items"]]
        if len(names) != len(set(names)):
            fail(f"day {weekday} repeats an exercise")
        load = {}
        for name, sets, low, high, rest, rir in day["items"]:
            exercise = library[name]
            required = [e for e in exercise["equipment"] if e != "bodyweight" and e not in OPTIONAL.get(name, set())]
            available = (not required or any(e in equipment for e in required)) if name in ANY else all(e in equipment for e in required)
            if not available:
                fail(f"{name} needs {required}")
            if LEVEL[exercise["difficulty"]] > level:
                fail(f"{name} is {exercise['difficulty']} for a {person['experience']} user")
            if name in person["avoid"]:
                fail(f"{name} is on the avoid list")
            text = (person["limitations"] or "").lower()
            if "shoulder" in text and exercise.get("movementPattern") == "vertical-push":
                fail(f"{name} presses overhead despite the shoulder note")
            if "lower back" in text and name in {"barbell-back-squat", "romanian-deadlift", "single-leg-rdl", "kettlebell-swing"}:
                fail(f"{name} loads the lower back despite the note")
            if not (1 <= sets <= 5 and low <= high and 30 <= rest <= 180):
                fail(f"{name} prescription out of bounds: {sets}x{low}-{high} rest {rest}")
            if person.get("returningDaysAgo") is not None and (sets > 3 or rir < 2):
                fail(f"{name} is not conservative enough after a break: {sets} sets, RIR {rir}")
            if person["experience"] == "beginner" and (rir < 2 or sets > 3):
                fail(f"{name} too intense for a beginner: {sets} sets, RIR {rir}")
            primary = {GROUP[m] for m in exercise["primaryMuscles"]}
            secondary = {GROUP[m] for m in exercise.get("secondaryMuscles", [])} - primary
            for group in primary:
                weekly.setdefault(group, [0, 0.0])[0] += sets
                frequency.setdefault(group, set()).add(weekday)
                load[group] = load.get(group, 0) + sets
            for group in secondary:
                # A secondary muscle counts half a set, once.
                weekly.setdefault(group, [0, 0.0])[1] += sets * 0.5
                load[group] = load.get(group, 0) + sets * 0.5
        per_day[weekday] = load
    for weekday, load in per_day.items():
        following = per_day.get(weekday % 7 + 1, {})
        for group in MAJOR:
            if load.get(group, 0) >= 12 and following.get(group, 0) >= 12:
                fail(f"{group} heavy on consecutive days {weekday} and {weekday % 7 + 1}")

    print(f"{key}: {len(days)} days, {sum(len(d['items']) for d in days.values())} exercises, "
          f"{min(d['claimed'] for d in days.values())}-{max(d['claimed'] for d in days.values())} of {person['minutes']} min")
    print("   sets direct+indirect (days): " + ", ".join(
        f"{g} {d}+{i:g} ({len(frequency.get(g, ()))})" for g, (d, i) in sorted(weekly.items()) if g != "other"))

print("\n".join(["", "FAILURES:"] + failures) if failures else "\nAll hard rules hold.")
sys.exit(1 if failures else 0)
