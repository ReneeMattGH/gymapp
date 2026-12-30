package com.gymapp.android.domain.programming

import com.gymapp.android.core.IDs
import com.gymapp.android.core.StoredTimestamp
import com.gymapp.android.domain.Exercise
import com.gymapp.android.domain.Goal
import com.gymapp.android.domain.MovementPattern
import com.gymapp.android.domain.MuscleGroup
import com.gymapp.android.domain.PlanGenerator
import com.gymapp.android.domain.PlanIssue
import com.gymapp.android.domain.PlanKind
import com.gymapp.android.domain.PlanSource
import com.gymapp.android.domain.PlanStatus
import com.gymapp.android.domain.Preferences
import com.gymapp.android.domain.Profile
import com.gymapp.android.domain.WorkoutDay
import com.gymapp.android.domain.WorkoutExercise
import com.gymapp.android.domain.WorkoutPlan
import com.gymapp.android.domain.WorkoutSession
import kotlin.math.abs

object ProgrammeValidator {
    fun issues(
        plan: WorkoutPlan,
        profile: Profile,
        preferences: Preferences,
        catalog: List<Exercise>,
        summary: TrainingProfileSummary? = null,
    ): List<PlanIssue> {
        val effectiveSummary = summary ?: TrainingProfileSummary.make(profile, preferences)
        val issues = com.gymapp.android.domain.PlanValidator.structureIssues(plan, catalog).toMutableList()
        val byId = catalog.associateBy { it.id }
        val training = plan.days.filter { !it.isRestDay }
        val selected = preferences.workoutDays.filter { it in 1..7 }.toSet()

        if (selected.isNotEmpty()) {
            val scheduled = training.mapNotNull { it.weekday }.toSet()
            if (scheduled != selected || training.size != selected.size) {
                issues.add(PlanIssue(PlanIssue.Severity.ERROR, "The plan does not match your selected training days."))
            }
        }

        val volume = VolumeModel.weeklyReport(plan.days, catalog, effectiveSummary)
        volume.byGroup.toSortedMap(compareBy { it.name }).forEach { (group, value) ->
            if (value.direct == 0.0 && value.indirect == 0.0 && effectiveSummary.trainingDays >= 3 && group != MuscleGroup.CORE) {
                issues.add(PlanIssue(PlanIssue.Severity.WARNING, "${group.label} is not trained at all in this week."))
            } else if (value.direct > 26.0) {
                issues.add(PlanIssue(PlanIssue.Severity.WARNING, "${group.label} gets far more weekly volume than the plan needs."))
            } else if (value.direct > value.targetMax * 1.6) {
                // Indirect work from compound lifts must not trigger this.
                issues.add(PlanIssue(PlanIssue.Severity.WARNING, "${group.label} gets more weekly volume than the target range."))
            } else if (value.total < value.targetMin) {
                issues.add(PlanIssue(PlanIssue.Severity.WARNING, "${group.label} gets less weekly volume than the target range."))
            }
        }

        RecoveryModel.conflicts(plan.days, catalog).forEach { conflict ->
            val message = "${conflict.group.label} is trained hard on consecutive days (${conflict.firstDay} and ${conflict.secondDay})."
            val severity = if (conflict.firstSets >= RecoveryModel.HEAVY_THRESHOLD && conflict.secondSets >= RecoveryModel.HEAVY_THRESHOLD) {
                PlanIssue.Severity.ERROR
            } else {
                PlanIssue.Severity.WARNING
            }
            issues.add(PlanIssue(severity, message))
        }

        for (day in training) {
            val label = day.weekday?.let { "day $it" } ?: "day ${day.dayIndex + 1}"
            // A session shorter than the window is safe; filler sets are never
            // invented to fill a clock. Overrunning the window is the error.
            if (day.estimatedMinutes > preferences.sessionMinutes + 5) {
                issues.add(
                    PlanIssue(
                        PlanIssue.Severity.ERROR,
                        "The session on $label does not fit your ${preferences.sessionMinutes}-minute window.",
                    ),
                )
            }
            if (day.exercises.size > 7) {
                issues.add(PlanIssue(PlanIssue.Severity.ERROR, "The session on $label has too many exercises for one visit."))
            }

            val patterns = mutableMapOf<MovementPattern, Int>()
            var seenCompound = false
            var warnedOrder = false
            for (item in day.exercises) {
                val exercise = byId[item.exerciseId] ?: continue
                if (!ExerciseSelectionEngine.isAvailable(exercise, preferences.equipment)) {
                    issues.add(PlanIssue(PlanIssue.Severity.ERROR, "“${exercise.name}” needs equipment you have not selected."))
                }
                if (preferences.avoidExercises.contains(item.exerciseId)) {
                    issues.add(PlanIssue(PlanIssue.Severity.ERROR, "“${exercise.name}” is on your avoid list."))
                }
                exercise.movementPattern?.let { patterns[it] = (patterns[it] ?: 0) + 1 }
                val compound = ExerciseShape.isCompound(exercise)
                if (!compound && !seenCompound && !warnedOrder && day.exercises.size > 2) {
                    warnedOrder = true
                    issues.add(
                        PlanIssue(
                            PlanIssue.Severity.WARNING,
                            "The session on $label starts with isolation work before a compound movement.",
                        ),
                    )
                }
                if (compound) seenCompound = true
            }
            patterns.entries.firstOrNull { it.value > 2 }?.let { repeated ->
                issues.add(
                    PlanIssue(
                        PlanIssue.Severity.WARNING,
                        "The session on $label repeats the ${repeated.key.label.lowercase()} pattern ${repeated.value} times.",
                    ),
                )
            }
        }
        return issues
    }
}

object ProgrammeEngine {
    const val ALGORITHM_VERSION = 4

    private data class Chosen(
        val exercise: Exercise,
        val slot: SessionSlot,
        var prescription: ProgrammePrescription,
    )

    fun build(
        userId: String,
        profile: Profile,
        preferences: Preferences,
        catalog: List<Exercise>,
        sessions: List<WorkoutSession> = emptyList(),
        now: Long = System.currentTimeMillis(),
    ): GeneratedProgramme? {
        if (catalog.isEmpty()) return null

        val summary = TrainingProfileSummary.make(profile, preferences, sessions, now)

        var split = TrainingSplitSelector.select(summary)
        if (summary.goal == Goal.MOBILITY) {
            split = ProgrammeSplit(
                identifier = "mobility-${summary.trainingDays}",
                name = "Mobility · ${summary.trainingDays} day${if (summary.trainingDays == 1) "" else "s"}",
                rationale = "Your goal is to move better, so every session is a mobility and recovery session rather than a strength session.",
                dayKinds = List(summary.trainingDays) { PlanKind.MOBILITY },
            )
        }

        val context = SelectionContext(
            summary = summary,
            profile = profile,
            preferences = preferences,
            catalog = catalog,
            recentUsage = recentExerciseIds(sessions, now),
        )
        for (group in ProgrammeGroups.training) {
            val target = VolumeModel.target(
                group, summary.programmingExperience, summary.goal, summary.volumeFactor, group in summary.priority,
            )
            context.volumeCaps[group] = target.second
        }

        val planId = IDs.uuid()
        val days = mutableListOf<WorkoutDay>()
        val occurrences = mutableMapOf<PlanKind, Int>()
        val repeatedKinds = split.dayKinds.filter { kind -> split.dayKinds.count { it == kind } > 1 }.toSet()

        for (weekday in 1..7) {
            val index = summary.weekdays.indexOf(weekday)
            if (index < 0) {
                days.add(restDay(planId, weekday))
                continue
            }
            val kind = split.dayKinds.getOrNull(index) ?: PlanKind.FULL
            val variant = occurrences[kind] ?: 0
            occurrences[kind] = variant + 1

            var blueprint = SessionBlueprints.blueprint(kind, variant)
            if (repeatedKinds.contains(kind) && kind != PlanKind.FULL) {
                blueprint = blueprint.copy(title = "${blueprint.title} · ${('A' + variant)}")
            }

            val budget = PrescriptionRules.slotBudget(preferences.sessionMinutes, summary.programmingExperience)
            val slotPlan = slotPlan(kind, budget, variant)
            val chosen = mutableListOf<Chosen>()
            val usedToday = mutableSetOf<String>()
            val patternsToday = mutableSetOf<MovementPattern>()
            val groupsToday = mutableMapOf<MuscleGroup, Int>()

            fun take(slot: SessionSlot) {
                if (chosen.size >= 7) return
                val exercise = ExerciseSelectionEngine.pick(
                    slot = slot,
                    context = context,
                    usedToday = usedToday,
                    patternsToday = patternsToday,
                    groupsToday = groupsToday,
                ) ?: ExerciseSelectionEngine.fallbackPick(
                    slot = slot,
                    focus = blueprint.focus,
                    context = context,
                    usedToday = usedToday,
                    // The weekly cap never leaves a scheduled day nearly empty.
                    respectCaps = chosen.size >= 2,
                ) ?: return
                usedToday.add(exercise.id)
                exercise.movementPattern?.let { patternsToday.add(it) }
                exercise.primaryGroups.forEach { group -> groupsToday[group] = (groupsToday[group] ?: 0) + 1 }
                var prescription = PrescriptionRules.prescription(
                    role = slot.role,
                    group = slot.group,
                    goal = if (kind == PlanKind.MOBILITY) Goal.MOBILITY else prescriptionGoal(summary, slot.role),
                    experience = summary.programmingExperience,
                )
                if (summary.programmingExperience == com.gymapp.android.domain.Experience.BEGINNER) {
                    prescription = prescription.copy(rir = maxOf(prescription.rir, 2))
                }
                if (summary.isReturning) {
                    prescription = prescription.copy(
                        sets = minOf(prescription.sets, 3),
                        rir = minOf(4, prescription.rir + 1),
                    )
                }
                exercise.primaryGroups.forEach { group ->
                    context.weeklySets[group] = (context.weeklySets[group] ?: 0.0) + prescription.sets
                }
                chosen.add(Chosen(exercise, slot, prescription))
            }

            slotPlan.first.forEach { take(it) }
            // A priority muscle that fits this session gets first claim on spare room.
            val prioritySlots = ProgrammeGroups.training
                .filter { it in summary.priority && priorityFits(it, kind) }
                .map { SessionSlot(it, null, SlotRole.ACCESSORY) }
            fit(
                chosen = chosen,
                kind = kind,
                extras = prioritySlots + slotPlan.second,
                take = { take(it) },
                context = context,
                targetMinutes = preferences.sessionMinutes,
                summary = summary,
                maximum = minOf(7, maxOf(3, minOf(slotPlan.first.size + 2, PrescriptionRules.maxExercises(summary.programmingExperience)))),
            )
            if (chosen.isEmpty()) return null

            val ordered = chosen.withIndex()
                .sortedWith(compareBy({ orderRank(it.value) }, { it.index }))
                .map { it.value }
            chosen.clear()
            chosen.addAll(ordered)

            val dayId = IDs.uuid()
            val exercises = chosen.mapIndexed { position, item ->
                val notes = when {
                    kind == PlanKind.MOBILITY -> "Move slowly and breathe. Hold or flow through a comfortable range."
                    item.exercise.id in ExerciseShape.HOLDS ->
                        "Timed hold: keep the position for 20–40 seconds each set and stop when form slips. Target ${item.prescription.rir} reps in reserve."
                    item.slot.role == SlotRole.CORE ->
                        "Stop the set when you cannot keep the position. Target ${item.prescription.rir} reps in reserve."
                    else ->
                        "Target ${item.prescription.rir} reps in reserve. Add load only when every set reaches ${item.prescription.repsMax} reps with clean form."
                }
                WorkoutExercise(
                    id = IDs.uuid(),
                    dayId = dayId,
                    exerciseId = item.exercise.id,
                    position = position,
                    sets = item.prescription.sets,
                    repsMin = item.prescription.repsMin,
                    repsMax = item.prescription.repsMax,
                    restSeconds = item.prescription.restSeconds,
                    notes = notes,
                )
            }

            val focus = uniqueGroups(chosen.map { it.exercise }, 5)
            val minutes = PrescriptionRules.estimatedMinutes(chosen.map { it.prescription })

            days.add(
                WorkoutDay(
                    id = dayId,
                    planId = planId,
                    dayIndex = weekday - 1,
                    weekday = weekday,
                    title = blueprint.title,
                    focus = focus,
                    estimatedMinutes = minutes,
                    warmup = SessionBlueprints.warmup(kind),
                    cooldown = SessionBlueprints.cooldown(kind),
                    isRestDay = false,
                    restNote = null,
                    exercises = exercises,
                ),
            )
        }

        if (days.none { !it.isRestDay }) return null
        relieveRecoveryConflicts(days, catalog)

        val block = ProgressionPlanner.block(summary.goal, summary.programmingExperience)
        val baseName = when (profile.experience) {
            com.gymapp.android.domain.Experience.BEGINNER -> "Foundation"
            com.gymapp.android.domain.Experience.INTERMEDIATE -> "Momentum"
            com.gymapp.android.domain.Experience.ADVANCED -> "Apex"
        }
        val createdAt = StoredTimestamp.now()
        val plan = WorkoutPlan(
            id = planId,
            userId = userId,
            name = "$baseName · ${split.name}",
            goal = summary.goal,
            experience = profile.experience,
            daysPerWeek = summary.trainingDays,
            sessionMinutes = preferences.sessionMinutes,
            equipment = preferences.equipment,
            source = PlanSource.ON_DEVICE,
            createdAt = createdAt,
            days = days,
            algorithmVersion = ALGORITHM_VERSION,
            generatedAt = createdAt,
            status = PlanStatus.ACTIVE,
        )

        val volume = VolumeModel.weeklyReport(days, catalog, summary)
        val issues = ProgrammeValidator.issues(plan, profile, preferences, catalog, summary)
        return GeneratedProgramme(plan, split, volume, block, issues)
    }

    fun slotPlan(kind: PlanKind, budget: Int, variant: Int): Pair<List<SessionSlot>, List<SessionSlot>> {
        fun slot(group: MuscleGroup, pattern: MovementPattern?, role: SlotRole) = SessionSlot(group, pattern, role)
        return when (kind) {
            PlanKind.FULL -> {
                val squat = slot(MuscleGroup.QUADS, MovementPattern.SQUAT, SlotRole.PRIMARY_COMPOUND)
                val hinge = slot(MuscleGroup.HAMSTRINGS, MovementPattern.HINGE, SlotRole.PRIMARY_COMPOUND)
                val push = slot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.PRIMARY_COMPOUND)
                val pull = slot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.SECONDARY_COMPOUND)
                val core = slot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE)
                val essential = when (budget) {
                    2 -> listOf(squat, push)
                    3 -> if (variant % 2 == 0) listOf(squat, push, pull) else listOf(pull, squat, push)
                    4 -> if (variant % 2 == 0) listOf(squat, hinge, push, pull) else listOf(pull, squat, push, hinge)
                    else -> if (variant % 2 == 0) listOf(squat, hinge, push, pull, core) else listOf(pull, squat, push, hinge, core)
                }
                // Rotate which extra comes first so none is always crowded out.
                val extras = listOf(
                    slot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.ACCESSORY),
                    slot(MuscleGroup.ARMS, null, SlotRole.ISOLATION),
                    slot(MuscleGroup.CALVES, MovementPattern.PLANTAR_FLEXION, SlotRole.ISOLATION),
                )
                val shift = variant % extras.size
                essential to extras.drop(shift) + extras.take(shift)
            }
            PlanKind.UPPER -> {
                val push = slot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.PRIMARY_COMPOUND)
                val vPull = slot(MuscleGroup.BACK, MovementPattern.VERTICAL_PULL, SlotRole.PRIMARY_COMPOUND)
                val hPull = slot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.SECONDARY_COMPOUND)
                val vPush = slot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.ACCESSORY)
                val core = slot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE)
                val essential = when (budget) {
                    2 -> listOf(push, vPull)
                    3 -> listOf(push, vPull, hPull)
                    4 -> listOf(push, vPull, hPull, vPush)
                    else -> listOf(push, vPull, hPull, vPush, core)
                }
                val extras = listOf(
                    slot(MuscleGroup.SHOULDERS, MovementPattern.SHOULDER_ABDUCTION, SlotRole.ISOLATION),
                    slot(MuscleGroup.ARMS, null, SlotRole.ISOLATION),
                )
                essential to if (variant % 2 == 0) extras else extras.reversed()
            }
            PlanKind.LOWER, PlanKind.LEGS -> {
                val squat = slot(MuscleGroup.QUADS, MovementPattern.SQUAT, SlotRole.PRIMARY_COMPOUND)
                val hinge = slot(MuscleGroup.HAMSTRINGS, MovementPattern.HINGE, SlotRole.PRIMARY_COMPOUND)
                val lunge = slot(MuscleGroup.GLUTES, MovementPattern.LUNGE, SlotRole.ACCESSORY)
                val knee = slot(MuscleGroup.HAMSTRINGS, MovementPattern.KNEE_FLEXION, SlotRole.ISOLATION)
                val calves = slot(MuscleGroup.CALVES, MovementPattern.PLANTAR_FLEXION, SlotRole.ISOLATION)
                val core = slot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE)
                val essential = when (budget) {
                    2 -> listOf(squat, hinge)
                    3 -> listOf(squat, hinge, lunge)
                    4 -> listOf(squat, hinge, lunge, core)
                    else -> listOf(squat, hinge, lunge, calves, core)
                }
                essential to listOf(knee)
            }
            PlanKind.PUSH -> {
                val hPush = slot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.PRIMARY_COMPOUND)
                val vPush = slot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.PRIMARY_COMPOUND)
                val triceps = slot(MuscleGroup.ARMS, MovementPattern.ELBOW_EXTENSION, SlotRole.ISOLATION)
                val delts = slot(MuscleGroup.SHOULDERS, MovementPattern.SHOULDER_ABDUCTION, SlotRole.ISOLATION)
                val core = slot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE)
                val essential = when (budget) {
                    2 -> listOf(hPush, vPush)
                    3 -> listOf(hPush, vPush, triceps)
                    4 -> listOf(hPush, vPush, triceps, delts)
                    else -> listOf(hPush, vPush, triceps, delts, core)
                }
                essential to listOf(slot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.ACCESSORY))
            }
            PlanKind.PULL -> {
                val vPull = slot(MuscleGroup.BACK, MovementPattern.VERTICAL_PULL, SlotRole.PRIMARY_COMPOUND)
                val hPull = slot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.PRIMARY_COMPOUND)
                val biceps = slot(MuscleGroup.ARMS, MovementPattern.ELBOW_FLEXION, SlotRole.ISOLATION)
                val rear = slot(MuscleGroup.SHOULDERS, MovementPattern.SHOULDER_ABDUCTION, SlotRole.ISOLATION)
                val core = slot(MuscleGroup.CORE, MovementPattern.ANTI_ROTATION, SlotRole.CORE)
                val essential = when (budget) {
                    2 -> listOf(vPull, hPull)
                    3 -> listOf(vPull, hPull, biceps)
                    4 -> listOf(vPull, hPull, biceps, rear)
                    else -> listOf(vPull, hPull, biceps, rear, core)
                }
                essential to listOf(slot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.SECONDARY_COMPOUND))
            }
            PlanKind.MOBILITY -> listOf(
                slot(MuscleGroup.HIPS, MovementPattern.MOBILITY, SlotRole.ACCESSORY),
                slot(MuscleGroup.BACK, MovementPattern.MOBILITY, SlotRole.ACCESSORY),
                slot(MuscleGroup.SHOULDERS, MovementPattern.MOBILITY, SlotRole.ACCESSORY),
            ) to listOf(slot(MuscleGroup.HAMSTRINGS, MovementPattern.MOBILITY, SlotRole.ACCESSORY))
        }
    }

    private fun fit(
        chosen: MutableList<Chosen>,
        kind: PlanKind,
        extras: List<SessionSlot>,
        take: (SessionSlot) -> Unit,
        context: SelectionContext,
        targetMinutes: Int,
        summary: TrainingProfileSummary,
        maximum: Int,
    ) {
        fun total() = PrescriptionRules.estimatedMinutes(chosen.map { it.prescription })

        var extraIndex = 0
        while (total() < targetMinutes - 8 && extraIndex < extras.size && chosen.size < maximum) {
            val before = chosen.size
            take(extras[extraIndex])
            extraIndex += 1
            if (chosen.size == before) continue
        }

        fun isPriority(item: Chosen) = item.exercise.primaryGroups.any { it in summary.priority }
        fun addSet(index: Int) {
            chosen[index].prescription = chosen[index].prescription.copy(sets = chosen[index].prescription.sets + 1)
            chosen[index].exercise.primaryGroups.forEach { group ->
                context.weeklySets[group] = (context.weeklySets[group] ?: 0.0) + 1
            }
        }
        // One extra set for priority muscles, before any general filler.
        if (!summary.isReturning && kind != PlanKind.MOBILITY) {
            val priorityCap = if (summary.programmingExperience == com.gymapp.android.domain.Experience.BEGINNER) 3 else 5
            chosen.indices.forEach { index ->
                if (isPriority(chosen[index]) && chosen[index].prescription.sets < priorityCap) addSet(index)
            }
        }

        var guardCount = 0
        val fillerCap = if (summary.programmingExperience == com.gymapp.android.domain.Experience.BEGINNER) 3 else 4
        while (!summary.isReturning && total() < targetMinutes - 8 && guardCount < 8) {
            val index = chosen.indexOfFirst {
                if (!ExerciseShape.isCompound(it.exercise) || it.prescription.sets >= fillerCap) return@indexOfFirst false
                // Extra sets must respect the same weekly cap as exercise choice.
                it.exercise.primaryGroups.all {
                    (context.weeklySets[it] ?: 0.0) < (context.volumeCaps[it] ?: Double.MAX_VALUE)
                }
            }
            if (index < 0) break
            chosen[index].prescription = chosen[index].prescription.copy(sets = chosen[index].prescription.sets + 1)
            chosen[index].exercise.primaryGroups.forEach { group ->
                context.weeklySets[group] = (context.weeklySets[group] ?: 0.0) + 1
            }
            guardCount += 1
        }

        guardCount = 0
        fun dropSet(index: Int) {
            chosen[index].prescription = chosen[index].prescription.copy(sets = chosen[index].prescription.sets - 1)
        }
        while (total() > targetMinutes && guardCount < 40) {
            // Time is taken from non-priority work first.
            val accessory = chosen.indexOfLast {
                !isPriority(it) && it.slot.role != SlotRole.PRIMARY_COMPOUND && it.prescription.sets > 2
            }
            val other = chosen.indexOfLast { !isPriority(it) && it.prescription.sets > 2 }
            val any = chosen.indexOfLast { it.prescription.sets > 2 }
            val removable = chosen.indexOfLast { !isPriority(it) }.let { if (it < 0) chosen.lastIndex else it }
            when {
                chosen.size > 4 -> chosen.removeAt(removable)
                accessory >= 0 -> dropSet(accessory)
                other >= 0 -> dropSet(other)
                any >= 0 -> dropSet(any)
                chosen.size > 2 -> chosen.removeAt(removable)
                else -> break
            }
            guardCount += 1
        }
    }

    /// Compounds always lead the session; the role only breaks ties.
    private fun orderRank(item: Chosen): Int {
        val base = if (ExerciseShape.isCompound(item.exercise)) 0 else 10
        return base + when (item.slot.role) {
            SlotRole.PRIMARY_COMPOUND -> 0
            SlotRole.SECONDARY_COMPOUND -> 1
            SlotRole.ACCESSORY -> 2
            SlotRole.ISOLATION -> 3
            SlotRole.CORE -> 4
        }
    }

    private fun uniqueGroups(exercises: List<Exercise>, limit: Int): List<MuscleGroup> {
        val seen = mutableSetOf<MuscleGroup>()
        val result = mutableListOf<MuscleGroup>()
        for (exercise in exercises) {
            for (group in exercise.primaryGroups) {
                if (group == MuscleGroup.FULL_BODY || group == MuscleGroup.CARDIO || group == MuscleGroup.MOBILITY) continue
                if (seen.add(group)) result.add(group)
            }
        }
        return result.sortedBy { it.programmeOrder }.take(limit)
    }

    /**
     * Back-to-back days never both load a large muscle heavily: sets come off
     * the heavier day until the validator's limit holds.
     */
    private fun relieveRecoveryConflicts(days: MutableList<WorkoutDay>, catalog: List<Exercise>) {
        val byId = catalog.associateBy { it.id }
        repeat(40) {
            val conflict = RecoveryModel.conflicts(days, catalog).firstOrNull {
                it.firstSets >= RecoveryModel.HEAVY_THRESHOLD && it.secondSets >= RecoveryModel.HEAVY_THRESHOLD
            } ?: return
            val weekday = if (conflict.firstSets > conflict.secondSets) conflict.firstDay else conflict.secondDay
            val day = days.indexOfFirst { it.weekday == weekday }
            if (day < 0) return
            fun loads(item: WorkoutExercise): Boolean {
                val exercise = byId[item.exerciseId] ?: return false
                return conflict.group in exercise.primaryGroups ||
                    exercise.secondaryMuscles.any { it.group == conflict.group }
            }
            val exercises = days[day].exercises.toMutableList()
            val index = exercises.indexOfLast { loads(it) && it.sets > 2 }
            val removable = exercises.indexOfLast { loads(it) }
            when {
                index >= 0 -> exercises[index] = exercises[index].copy(sets = exercises[index].sets - 1)
                exercises.size > 2 && removable >= 0 -> exercises.removeAt(removable)
                else -> return
            }
            val numbered = exercises.mapIndexed { position, item -> item.copy(position = position) }
            days[day] = days[day].copy(
                exercises = numbered,
                estimatedMinutes = PrescriptionRules.estimatedMinutes(
                    numbered.map { ProgrammePrescription(it.sets, it.repsMin, it.repsMax, it.restSeconds, 0) },
                ),
            )
        }
    }

    private fun priorityFits(group: MuscleGroup, kind: PlanKind): Boolean = when (kind) {
        PlanKind.FULL -> true
        PlanKind.UPPER -> group in setOf(MuscleGroup.CHEST, MuscleGroup.BACK, MuscleGroup.SHOULDERS, MuscleGroup.ARMS)
        PlanKind.LOWER, PlanKind.LEGS ->
            group in setOf(MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS, MuscleGroup.GLUTES, MuscleGroup.CALVES)
        PlanKind.PUSH -> group in setOf(MuscleGroup.CHEST, MuscleGroup.SHOULDERS, MuscleGroup.ARMS)
        PlanKind.PULL -> group in setOf(MuscleGroup.BACK, MuscleGroup.SHOULDERS, MuscleGroup.ARMS)
        PlanKind.MOBILITY -> false
    }

    /** Accessory and isolation slots may follow the secondary goal; main lifts never do. */
    private fun prescriptionGoal(summary: TrainingProfileSummary, role: SlotRole): Goal {
        val secondary = summary.secondaryGoal
        val eligible = setOf(Goal.STRENGTH, Goal.MUSCLE, Goal.ENDURANCE, Goal.ATHLETIC)
        return if ((role == SlotRole.ACCESSORY || role == SlotRole.ISOLATION) && secondary != null && secondary in eligible) {
            secondary
        } else {
            summary.goal
        }
    }

    private fun recentExerciseIds(sessions: List<WorkoutSession>, now: Long): Set<String> = sessions
        .filter { it.isCompleted && (it.endedAt ?: it.startedAt) >= now - 28 * 86_400_000L }
        .flatMap { session -> session.sets.filter { !it.isWarmupSet }.map { it.exerciseId } }
        .toSet()

    private fun restDay(planId: String, weekday: Int): WorkoutDay {
        val notes = listOf(
            "A planned rest day is part of the programme. Walk, stretch gently, or simply recover.",
            "Recovery day — prioritize sleep, food, and easy movement. Training adapts when you rest.",
            "Keep today light. Your next session will be better for it.",
            "Rest is productive. A short walk and some easy mobility is plenty.",
        )
        return WorkoutDay(
            id = IDs.uuid(),
            planId = planId,
            dayIndex = weekday - 1,
            weekday = weekday,
            title = "Recovery",
            focus = emptyList(),
            estimatedMinutes = 0,
            warmup = emptyList(),
            cooldown = emptyList(),
            isRestDay = true,
            restNote = notes[(weekday - 1) % notes.size],
            exercises = emptyList(),
        )
    }
}
