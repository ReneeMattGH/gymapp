import Foundation

// MARK: - Stage orchestration
//
// 1 profile/goal/availability analysis → 2 split selection → 3 weekday
// distribution → 4 session blueprints → 5 exercise selection → 6 prescription
// → 7 session time fitting → 8 weekly volume → 9 recovery validation → 10 plan
// validation → 11 programme progression block.

enum ProgrammeEngine {
    /// Bump when generation rules change in a way that makes plans
    /// incomparable across versions.
    static let algorithmVersion = 4

    private struct ChosenExercise {
        var exercise: Exercise
        var slot: SessionSlot
        var prescription: ProgrammePrescription
    }

    static func build(
        userId: String,
        profile: Profile,
        preferences: Preferences,
        catalog: [Exercise] = ExerciseCatalog.all,
        sessions: [WorkoutSession] = [],
        now: Date = Date()
    ) -> GeneratedProgramme? {
        guard !catalog.isEmpty else { return nil }

        let summary = TrainingProfileSummary.make(profile: profile, preferences: preferences, sessions: sessions, now: now)

        var split = TrainingSplitSelector.select(summary: summary)
        if summary.goal == .mobility {
            split = ProgrammeSplit(
                identifier: "mobility-\(summary.trainingDays)",
                name: "Mobility · \(summary.trainingDays) day\(summary.trainingDays == 1 ? "" : "s")",
                rationale: "Your goal is to move better, so every session is a mobility and recovery session rather than a strength session.",
                dayKinds: Array(repeating: .mobility, count: summary.trainingDays)
            )
        }

        var context = SelectionContext(
            profile: profile,
            preferences: preferences,
            summary: summary,
            catalog: catalog,
            recentUsage: recentExerciseIDs(sessions: sessions, now: now)
        )
        for group in MuscleGroup.trainingGroups {
            let target = VolumeModel.target(
                group: group,
                experience: summary.programmingExperience,
                goal: summary.goal,
                volumeFactor: summary.volumeFactor,
                priority: summary.priority.contains(group)
            )
            context.volumeCaps[group] = target.max
        }

        let planId = IDs.uuid()
        var days: [WorkoutDay] = []
        var occurrences: [PlanKind: Int] = [:]
        let totalKinds = split.dayKinds
        let repeatedKinds = Set(totalKinds.map { kind in totalKinds.filter { $0 == kind }.count > 1 ? kind : nil }.compactMap { $0 })

        for weekday in 1...7 {
            guard let index = summary.weekdays.firstIndex(of: weekday) else {
                days.append(restDay(planId: planId, weekday: weekday))
                continue
            }
            let kind = totalKinds.indices.contains(index) ? totalKinds[index] : .full
            let variant = occurrences[kind, default: 0]
            occurrences[kind] = variant + 1

            var blueprint = SessionBlueprints.blueprint(for: kind, variant: variant)
            if repeatedKinds.contains(kind) && kind != .full {
                let letter = String(UnicodeScalar(65 + variant)!)
                blueprint.title = "\(blueprint.title) · \(letter)"
            }

            let budget = PrescriptionRules.slotBudget(
                minutes: preferences.sessionMinutes,
                experience: summary.programmingExperience
            )
            let slots = slotPlan(for: kind, budget: budget, variant: variant)

            var chosen: [ChosenExercise] = []
            var usedToday = Set<String>()
            var patternsToday = Set<MovementPattern>()
            var groupsToday: [MuscleGroup: Int] = [:]

            func take(_ slot: SessionSlot) {
                guard chosen.count < 7 else { return }
                let picked = ExerciseSelectionEngine.pick(
                    slot: slot,
                    context: &context,
                    usedToday: usedToday,
                    patternsToday: patternsToday,
                    groupsToday: groupsToday,
                    maxExerciseCount: 7
                )
                guard let exercise = picked ?? ExerciseSelectionEngine.fallbackPick(
                    slot: slot,
                    focus: blueprint.focus,
                    context: context,
                    usedToday: usedToday,
                    // The weekly cap never leaves a scheduled day nearly empty.
                    respectCaps: chosen.count >= 2
                ) else { return }
                usedToday.insert(exercise.id)
                if let pattern = exercise.movementPattern { patternsToday.insert(pattern) }
                for group in exercise.primaryGroups { groupsToday[group, default: 0] += 1 }
                var prescription = PrescriptionRules.prescription(
                    role: slot.role,
                    group: slot.group,
                    goal: kind == .mobility ? .mobility : prescriptionGoal(summary, role: slot.role),
                    experience: summary.programmingExperience
                )
                if summary.programmingExperience == .beginner {
                    prescription.rir = max(prescription.rir, 2)
                }
                if summary.isReturning {
                    prescription.sets = min(prescription.sets, 3)
                    prescription.rir = min(4, prescription.rir + 1)
                }
                for group in exercise.primaryGroups {
                    context.weeklySets[group, default: 0] += Double(prescription.sets)
                }
                chosen.append(ChosenExercise(exercise: exercise, slot: slot, prescription: prescription))
            }

            slots.essential.forEach(take)

            func estimatedNow() -> Int {
                PrescriptionRules.estimatedMinutes(exercises: chosen.map { ($0.prescription, $0.slot.role) })
            }
            let maximum = min(7, max(3, min(slots.essential.count + 2, PrescriptionRules.maxExercises(summary.programmingExperience))))
            // A priority muscle that fits this session gets first claim on spare room.
            let prioritySlots = MuscleGroup.trainingGroups
                .filter { summary.priority.contains($0) && priorityFits($0, kind: kind) }
                .map { SessionSlot(group: $0, pattern: nil, role: .accessory) }
            let extras = prioritySlots + slots.extras
            func isPriority(_ item: ChosenExercise) -> Bool {
                item.exercise.primaryGroups.contains { summary.priority.contains($0) }
            }
            var extraIndex = 0
            while estimatedNow() < preferences.sessionMinutes - 8,
                  extraIndex < extras.count,
                  chosen.count < maximum {
                let before = chosen.count
                take(extras[extraIndex])
                extraIndex += 1
                if chosen.count == before { continue }
            }
            // One extra set for priority muscles, before any general filler.
            if !summary.isReturning, kind != .mobility {
                let priorityCap = summary.programmingExperience == .beginner ? 3 : 5
                for index in chosen.indices where isPriority(chosen[index]) && chosen[index].prescription.sets < priorityCap {
                    chosen[index].prescription.sets += 1
                    for group in chosen[index].exercise.primaryGroups {
                        context.weeklySets[group, default: 0] += 1
                    }
                }
            }
            var guards = 0
            let fillerCap = summary.programmingExperience == .beginner ? 3 : 4
            while !summary.isReturning, estimatedNow() < preferences.sessionMinutes - 8, guards < 8 {
                guard let index = chosen.firstIndex(where: {
                    guard ExerciseShape.isCompound($0.exercise) && $0.prescription.sets < fillerCap else { return false }
                    // Extra sets must respect the same weekly cap as exercise choice.
                    return $0.exercise.primaryGroups.allSatisfy { group in
                        (context.weeklySets[group] ?? 0) < (context.volumeCaps[group] ?? .infinity)
                    }
                }) else { break }
                chosen[index].prescription.sets += 1
                for group in chosen[index].exercise.primaryGroups {
                    context.weeklySets[group, default: 0] += 1
                }
                guards += 1
            }
            guards = 0
            while estimatedNow() > preferences.sessionMinutes, guards < 40 {
                // Time is taken from non-priority work first.
                if chosen.count > 4 {
                    chosen.remove(at: chosen.lastIndex { !isPriority($0) } ?? chosen.count - 1)
                } else if let index = chosen.lastIndex(where: {
                    !isPriority($0) && $0.slot.role != .primaryCompound && $0.prescription.sets > 2
                }) {
                    chosen[index].prescription.sets -= 1
                } else if let index = chosen.lastIndex(where: { !isPriority($0) && $0.prescription.sets > 2 }) {
                    chosen[index].prescription.sets -= 1
                } else if let index = chosen.lastIndex(where: { $0.prescription.sets > 2 }) {
                    chosen[index].prescription.sets -= 1
                } else if chosen.count > 2 {
                    chosen.remove(at: chosen.lastIndex { !isPriority($0) } ?? chosen.count - 1)
                } else {
                    break
                }
                guards += 1
            }

            // Compounds first, core last: a stable order with a purpose.
            let ranked = chosen.enumerated().sorted { lhs, rhs in
                let lhsRank = orderRank(lhs.element)
                let rhsRank = orderRank(rhs.element)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                return lhs.offset < rhs.offset
            }.map(\.element)

            chosen = ranked
            guard !chosen.isEmpty else { return nil }

            let dayId = IDs.uuid()
            let exercises = chosen.enumerated().map { position, item -> WorkoutExercise in
                let notes: String
                if kind == .mobility {
                    notes = "Move slowly and breathe. Hold or flow through a comfortable range."
                } else if ExerciseShape.holds.contains(item.exercise.id) {
                    notes = "Timed hold: keep the position for 20–40 seconds each set and stop when form slips. Target \(item.prescription.rir) reps in reserve."
                } else if item.slot.role == .core {
                    notes = "Stop the set when you cannot keep the position. Target \(item.prescription.rir) reps in reserve."
                } else {
                    notes = "Target \(item.prescription.rir) reps in reserve. Add load only when every set reaches \(item.prescription.repsMax) reps with clean form."
                }
                return WorkoutExercise(
                    id: IDs.uuid(),
                    dayId: dayId,
                    exerciseId: item.exercise.id,
                    position: position,
                    sets: item.prescription.sets,
                    repsMin: item.prescription.repsMin,
                    repsMax: item.prescription.repsMax,
                    restSeconds: item.prescription.restSeconds,
                    notes: notes
                )
            }

            let focus = uniqueGroups(chosen.map(\.exercise), limit: 5)
            let minutes = PrescriptionRules.estimatedMinutes(
                exercises: chosen.map { ($0.prescription, $0.slot.role) }
            )

            days.append(WorkoutDay(
                id: dayId,
                planId: planId,
                dayIndex: weekday - 1,
                weekday: weekday,
                title: blueprint.title,
                focus: focus,
                estimatedMinutes: minutes,
                warmup: SessionBlueprints.warmup(kind),
                cooldown: SessionBlueprints.cooldown(kind),
                isRestDay: false,
                restNote: nil,
                exercises: exercises
            ))
        }

        guard days.contains(where: { !$0.isRestDay }) else { return nil }
        relieveRecoveryConflicts(&days, catalog: catalog)

        let block = ProgressionPlanner.block(goal: summary.goal, experience: summary.programmingExperience)
        let baseName: String
        switch profile.experience {
        case .beginner: baseName = "Foundation"
        case .intermediate: baseName = "Momentum"
        case .advanced: baseName = "Apex"
        }

        let createdAt = StoredTimestamp.now()
        let plan = WorkoutPlan(
            id: planId,
            userId: userId,
            name: "\(baseName) · \(split.name)",
            goal: summary.goal,
            experience: profile.experience,
            daysPerWeek: summary.trainingDays,
            sessionMinutes: preferences.sessionMinutes,
            equipment: preferences.equipment,
            source: .onDevice,
            createdAt: createdAt,
            days: days,
            algorithmVersion: algorithmVersion,
            generatedAt: createdAt,
            status: .active
        )

        let volume = VolumeModel.weeklyReport(days: days, catalog: catalog, summary: summary)
        let issues = ProgrammeValidator.issues(
            plan: plan,
            profile: profile,
            preferences: preferences,
            catalog: catalog,
            summary: summary
        )

        return GeneratedProgramme(
            plan: plan,
            split: split,
            volume: volume,
            block: block,
            issues: issues
        )
    }

    // MARK: Slot plans

    /// Essential slots guarantee movement coverage at small session budgets;
    /// extras are added only when time allows.
    static func slotPlan(for kind: PlanKind, budget: Int, variant: Int) -> (essential: [SessionSlot], extras: [SessionSlot]) {
        func slot(_ group: MuscleGroup, _ pattern: MovementPattern?, _ role: SlotRole) -> SessionSlot {
            SessionSlot(group: group, pattern: pattern, role: role)
        }
        switch kind {
        case .full:
            let squat = slot(.quads, .squat, .primaryCompound)
            let hinge = slot(.hamstrings, .hinge, .primaryCompound)
            let push = slot(.chest, .horizontalPush, .primaryCompound)
            let pull = slot(.back, .horizontalPull, .secondaryCompound)
            let core = slot(.core, .antiExtension, .core)
            var essential: [SessionSlot]
            switch budget {
            case 2: essential = [squat, push]
            case 3: essential = variant % 2 == 0 ? [squat, push, pull] : [pull, squat, push]
            case 4: essential = variant % 2 == 0 ? [squat, hinge, push, pull] : [pull, squat, push, hinge]
            default: essential = variant % 2 == 0 ? [squat, hinge, push, pull, core] : [pull, squat, push, hinge, core]
            }
            // Rotate which extra comes first so none is always crowded out.
            let extras = [
                slot(.shoulders, .verticalPush, .accessory),
                slot(.arms, nil, .isolation),
                slot(.calves, .plantarFlexion, .isolation),
            ]
            let shift = variant % extras.count
            return (essential, Array(extras[shift...] + extras[..<shift]))
        case .upper:
            let push = slot(.chest, .horizontalPush, .primaryCompound)
            let vPull = slot(.back, .verticalPull, .primaryCompound)
            let hPull = slot(.back, .horizontalPull, .secondaryCompound)
            let vPush = slot(.shoulders, .verticalPush, .accessory)
            let core = slot(.core, .antiExtension, .core)
            let essential: [SessionSlot]
            switch budget {
            case 2: essential = [push, vPull]
            case 3: essential = [push, vPull, hPull]
            case 4: essential = [push, vPull, hPull, vPush]
            default: essential = [push, vPull, hPull, vPush, core]
            }
            let extras = [slot(.shoulders, .shoulderAbduction, .isolation), slot(.arms, nil, .isolation)]
            return (essential, variant % 2 == 0 ? extras : Array(extras.reversed()))
        case .lower, .legs:
            let squat = slot(.quads, .squat, .primaryCompound)
            let hinge = slot(.hamstrings, .hinge, .primaryCompound)
            let lunge = slot(.glutes, .lunge, .accessory)
            let knee = slot(.hamstrings, .kneeFlexion, .isolation)
            let calves = slot(.calves, .plantarFlexion, .isolation)
            let core = slot(.core, .antiExtension, .core)
            let essential: [SessionSlot]
            switch budget {
            case 2: essential = [squat, hinge]
            case 3: essential = [squat, hinge, lunge]
            case 4: essential = [squat, hinge, lunge, core]
            default: essential = [squat, hinge, lunge, calves, core]
            }
            return (essential, [knee])
        case .push:
            let hPush = slot(.chest, .horizontalPush, .primaryCompound)
            let vPush = slot(.shoulders, .verticalPush, .primaryCompound)
            let triceps = slot(.arms, .elbowExtension, .isolation)
            let delts = slot(.shoulders, .shoulderAbduction, .isolation)
            let core = slot(.core, .antiExtension, .core)
            let essential: [SessionSlot]
            switch budget {
            case 2: essential = [hPush, vPush]
            case 3: essential = [hPush, vPush, triceps]
            case 4: essential = [hPush, vPush, triceps, delts]
            default: essential = [hPush, vPush, triceps, delts, core]
            }
            return (essential, [slot(.chest, .horizontalPush, .accessory)])
        case .pull:
            let vPull = slot(.back, .verticalPull, .primaryCompound)
            let hPull = slot(.back, .horizontalPull, .primaryCompound)
            let biceps = slot(.arms, .elbowFlexion, .isolation)
            let rear = slot(.shoulders, .shoulderAbduction, .isolation)
            let core = slot(.core, .antiRotation, .core)
            let essential: [SessionSlot]
            switch budget {
            case 2: essential = [vPull, hPull]
            case 3: essential = [vPull, hPull, biceps]
            case 4: essential = [vPull, hPull, biceps, rear]
            default: essential = [vPull, hPull, biceps, rear, core]
            }
            return (essential, [slot(.back, .horizontalPull, .secondaryCompound)])
        case .mobility:
            return (
                [
                    slot(.hips, .mobility, .accessory),
                    slot(.back, .mobility, .accessory),
                    slot(.shoulders, .mobility, .accessory),
                ],
                [slot(.hamstrings, .mobility, .accessory)]
            )
        }
    }

    // MARK: Helpers

    /// Compounds always lead the session; the role only breaks ties.
    private static func orderRank(_ item: ChosenExercise) -> Int {
        let base = ExerciseShape.isCompound(item.exercise) ? 0 : 10
        switch item.slot.role {
        case .primaryCompound: return base + 0
        case .secondaryCompound: return base + 1
        case .accessory: return base + 2
        case .isolation: return base + 3
        case .core: return base + 4
        }
    }

    private static func uniqueGroups(_ exercises: [Exercise], limit: Int) -> [MuscleGroup] {
        var seen = Set<MuscleGroup>()
        var result: [MuscleGroup] = []
        for exercise in exercises {
            for group in exercise.primaryGroups where !seen.contains(group) && group != .fullBody && group != .cardio && group != .mobility {
                seen.insert(group)
                result.append(group)
            }
        }
        return result.sorted { $0.displayOrder < $1.displayOrder }.prefix(limit).map { $0 }
    }

    /// Back-to-back days never both load a large muscle heavily: sets come off
    /// the heavier day until the validator's limit holds.
    private static func relieveRecoveryConflicts(_ days: inout [WorkoutDay], catalog: [Exercise]) {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for _ in 0..<40 {
            guard let conflict = RecoveryModel.conflicts(days: days, catalog: catalog).first(where: {
                $0.firstSets >= RecoveryModel.heavyThreshold && $0.secondSets >= RecoveryModel.heavyThreshold
            }) else { return }
            let weekday = conflict.firstSets > conflict.secondSets ? conflict.firstDay : conflict.secondDay
            guard let day = days.firstIndex(where: { $0.weekday == weekday }) else { return }
            func loads(_ item: WorkoutExercise) -> Bool {
                guard let exercise = byID[item.exerciseId] else { return false }
                return exercise.primaryGroups.contains(conflict.group)
                    || exercise.secondaryMuscles.contains { $0.group == conflict.group }
            }
            if let index = days[day].exercises.lastIndex(where: { loads($0) && $0.sets > 2 }) {
                days[day].exercises[index].sets -= 1
            } else if days[day].exercises.count > 2, let index = days[day].exercises.lastIndex(where: loads) {
                days[day].exercises.remove(at: index)
                for position in days[day].exercises.indices { days[day].exercises[position].position = position }
            } else {
                return
            }
            days[day].estimatedMinutes = PrescriptionRules.estimatedMinutes(exercises: days[day].exercises.map {
                (ProgrammePrescription(sets: $0.sets, repsMin: $0.repsMin, repsMax: $0.repsMax,
                                       restSeconds: $0.restSeconds, rir: 0), SlotRole.accessory)
            })
        }
    }

    private static func priorityFits(_ group: MuscleGroup, kind: PlanKind) -> Bool {
        switch kind {
        case .full: true
        case .upper: [.chest, .back, .shoulders, .arms].contains(group)
        case .lower, .legs: [.quads, .hamstrings, .glutes, .calves].contains(group)
        case .push: [.chest, .shoulders, .arms].contains(group)
        case .pull: [.back, .shoulders, .arms].contains(group)
        case .mobility: false
        }
    }

    /// Accessory and isolation slots may follow the secondary goal; the main
    /// lifts always follow the primary one.
    private static func prescriptionGoal(_ summary: TrainingProfileSummary, role: SlotRole) -> Goal {
        guard role == .accessory || role == .isolation,
              let secondary = summary.secondaryGoal,
              [.strength, .muscleDevelopment, .endurance, .athleticConditioning].contains(secondary)
        else { return summary.goal }
        return secondary
    }

    private static func recentExerciseIDs(sessions: [WorkoutSession], now: Date) -> Set<String> {
        let cutoff = now.addingTimeInterval(-28 * 86_400)
        let recent = sessions.filter { $0.isCompleted && ($0.endedAt ?? $0.startedAt) >= cutoff }
        return Set(recent.flatMap { session in session.sets.filter { !$0.isWarmupSet }.map(\.exerciseId) })
    }

    private static func restDay(planId: String, weekday: Int) -> WorkoutDay {
        let notes = [
            "A planned rest day is part of the programme. Walk, stretch gently, or simply recover.",
            "Recovery day — prioritize sleep, food, and easy movement. Training adapts when you rest.",
            "Keep today light. Your next session will be better for it.",
            "Rest is productive. A short walk and some easy mobility is plenty.",
        ]
        return WorkoutDay(
            id: IDs.uuid(),
            planId: planId,
            dayIndex: weekday - 1,
            weekday: weekday,
            title: "Recovery",
            focus: [],
            estimatedMinutes: 0,
            warmup: [],
            cooldown: [],
            isRestDay: true,
            restNote: notes[(weekday - 1) % notes.count],
            exercises: []
        )
    }
}
