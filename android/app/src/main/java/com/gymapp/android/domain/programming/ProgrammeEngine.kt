package com.gymapp.android.domain.programming

import com.gymapp.android.core.FormaDate
import com.gymapp.android.core.IDs
import com.gymapp.android.core.StoredTimestamp
import com.gymapp.android.domain.CompletedSet
import com.gymapp.android.domain.Difficulty
import com.gymapp.android.domain.Equipment
import com.gymapp.android.domain.Exercise
import com.gymapp.android.domain.ExerciseCategory
import com.gymapp.android.domain.Experience
import com.gymapp.android.domain.Goal
import com.gymapp.android.domain.MovementPattern
import com.gymapp.android.domain.Muscle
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
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// Deterministic, rule-based programming engine. Ported rule-for-rule from the
// iOS `ProgrammeEngine` and pinned by shared/programming-parity.json.

enum class SlotRole { PRIMARY_COMPOUND, SECONDARY_COMPOUND, ACCESSORY, ISOLATION, CORE }

data class SessionSlot(
    val group: MuscleGroup,
    val pattern: MovementPattern?,
    val role: SlotRole,
    val optional: Boolean = false,
)

data class SessionBlueprint(
    val kind: PlanKind,
    val title: String,
    val focus: List<MuscleGroup>,
    val purpose: String,
    val slots: List<SessionSlot>,
)

data class ProgrammeSplit(
    val identifier: String,
    val name: String,
    val rationale: String,
    val dayKinds: List<PlanKind>,
)

data class ProgrammePrescription(
    val sets: Int,
    val repsMin: Int,
    val repsMax: Int,
    val restSeconds: Int,
    val rir: Int,
)

data class MuscleVolume(
    val direct: Double,
    val indirect: Double,
    val targetMin: Double,
    val targetMax: Double,
) {
    /** `indirect` is already weighted at half a set per secondary contribution. */
    val total: Double get() = direct + indirect
    val isDeficient: Boolean get() = total < targetMin
    val isExcessive: Boolean get() = total > targetMax
}

data class WeeklyVolumeReport(
    val byGroup: Map<MuscleGroup, MuscleVolume>,
    val notes: List<String> = emptyList(),
)

data class ProgrammeWeekPlan(
    val index: Int,
    val label: String,
    val setAdjustment: Int,
    val rirTarget: Int,
    val repAdjustment: Int,
    val note: String,
)

data class ProgrammeBlock(
    val weeks: Int,
    val weekPlans: List<ProgrammeWeekPlan>,
    val deloadWeek: Int?,
    val rationale: String,
)

data class GeneratedProgramme(
    val plan: WorkoutPlan,
    val split: ProgrammeSplit,
    val volume: WeeklyVolumeReport,
    val block: ProgrammeBlock,
    val issues: List<PlanIssue>,
) {
    val errors: List<PlanIssue> get() = issues.filter { it.severity == PlanIssue.Severity.ERROR }
}

object ProgrammeGroups {
    val training: List<MuscleGroup> = listOf(
        MuscleGroup.CHEST, MuscleGroup.BACK, MuscleGroup.SHOULDERS, MuscleGroup.ARMS,
        MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS, MuscleGroup.GLUTES, MuscleGroup.CALVES,
        MuscleGroup.CORE,
    )
}

val MuscleGroup.isSmallMuscle: Boolean get() = this == MuscleGroup.CALVES || this == MuscleGroup.ARMS

val MuscleGroup.programmeOrder: Int
    get() = ProgrammeGroups.training.indexOf(this).let { if (it < 0) 99 else it }

object ExerciseShape {
    /** The library marks these as compound, but they are not loaded lifts. */
    val HOLDS = setOf("plank", "side-plank", "hollow-hold", "wall-sit")
    private val CARRIES = setOf("farmer-carry")
    private val NOT_MAIN_LIFTS = HOLDS + CARRIES + setOf("face-pull", "pallof-press", "mountain-climber")

    fun suits(exercise: Exercise, role: SlotRole): Boolean = when (role) {
        SlotRole.PRIMARY_COMPOUND, SlotRole.SECONDARY_COMPOUND -> exercise.id !in NOT_MAIN_LIFTS
        SlotRole.ACCESSORY, SlotRole.ISOLATION -> exercise.id !in HOLDS && exercise.id !in CARRIES
        SlotRole.CORE -> true
    }

    /** Resistance can be added in small steps. */
    fun isLoadable(exercise: Exercise): Boolean = exercise.equipment.any {
        it == Equipment.BARBELL || it == Equipment.DUMBBELLS || it == Equipment.MACHINE ||
            it == Equipment.CABLE || it == Equipment.KETTLEBELL
    }

    fun isCompound(exercise: Exercise): Boolean {
        exercise.compoundClass?.let { return it == com.gymapp.android.domain.CompoundClass.COMPOUND }
        if (exercise.primaryMuscles.size > 1) return true
        return when (exercise.movementPattern) {
            MovementPattern.HORIZONTAL_PUSH, MovementPattern.VERTICAL_PUSH,
            MovementPattern.HORIZONTAL_PULL, MovementPattern.VERTICAL_PULL,
            MovementPattern.SQUAT, MovementPattern.HINGE, MovementPattern.LUNGE,
            MovementPattern.CARRY, MovementPattern.LOCOMOTION, MovementPattern.JUMP,
            -> true
            else -> false
        }
    }

    fun patternFamily(pattern: MovementPattern?): String = when (pattern) {
        null -> "none"
        MovementPattern.HORIZONTAL_PUSH, MovementPattern.VERTICAL_PUSH -> "push"
        MovementPattern.HORIZONTAL_PULL, MovementPattern.VERTICAL_PULL -> "pull"
        MovementPattern.SQUAT, MovementPattern.LUNGE, MovementPattern.KNEE_FLEXION -> "squat"
        MovementPattern.HINGE, MovementPattern.PLANTAR_FLEXION -> "hinge"
        MovementPattern.SHOULDER_ABDUCTION, MovementPattern.ELBOW_FLEXION, MovementPattern.ELBOW_EXTENSION -> "isolation"
        MovementPattern.ANTI_EXTENSION, MovementPattern.ANTI_ROTATION,
        MovementPattern.LATERAL_STABILITY, MovementPattern.CORE_FLEXION, MovementPattern.ROTATION -> "core"
        else -> pattern.name.lowercase().replace('_', '-')
    }
}

// MARK: Profile analysis

data class TrainingProfileSummary(
    val trainingDays: Int,
    val weekdays: List<Int>,
    val goal: Goal,
    val secondaryGoal: Goal?,
    val experience: Experience,
    val programmingExperience: Experience,
    val volumeFactor: Double,
    val maxDifficulty: Difficulty,
    val supervisionNote: String?,
    /** Recorded history ends more than four weeks ago. */
    val isReturning: Boolean = false,
    val priority: Set<MuscleGroup> = emptySet(),
) {
    companion object {
        fun make(
            profile: Profile,
            preferences: Preferences,
            sessions: List<WorkoutSession> = emptyList(),
            now: Long = System.currentTimeMillis(),
        ): TrainingProfileSummary {
            val goal = profile.goals.firstOrNull() ?: Goal.GENERAL
            val secondary = profile.secondaryGoals?.firstOrNull()
            var experience = profile.experience
            var note: String? = null
            var factor = 1.0

            profile.age?.let { age ->
                when {
                    age >= 65 -> {
                        if (experience == Experience.ADVANCED) experience = Experience.INTERMEDIATE
                        factor *= 0.8
                        note = "Training loads and volume start conservatively for your age. Progress only while technique and recovery hold."
                    }
                    age < 18 -> {
                        if (experience != Experience.BEGINNER) experience = Experience.BEGINNER
                        factor *= 0.75
                        note = "Sessions are kept conservative. Train with qualified supervision and never lift to failure."
                    }
                    age >= 55 -> factor *= 0.9
                }
            }
            val limitations = profile.limitations?.trim().orEmpty()
            if (limitations.isNotEmpty()) {
                if (experience == Experience.ADVANCED) experience = Experience.INTERMEDIATE
                val filtered = ExerciseSelectionEngine.limitationExclusions(limitations).isNotEmpty() ||
                    TrainingHistoryAnalyzer.reportedUnavailable(profile).isNotEmpty()
                note = note ?: if (filtered) {
                    "Some movements are left out because of your recorded limitation. This is not a medical assessment. Stop anything that hurts and see a qualified professional."
                } else {
                    "Elha could not filter exercises automatically for your recorded limitation. Add the movements to skip in your training profile and ask a qualified professional what is safe."
                }
            }

            val selected = preferences.workoutDays.filter { it in 1..7 }
            val days = (if (selected.isEmpty()) 3 else selected.size).coerceIn(1, 7)
            val weekdays = PlanGenerator.normaliseWeekdays(preferences.workoutDays, days)

            val history = TrainingHistoryAnalyzer.history(sessions, days, now)
            val declared = TrainingHistoryAnalyzer.isDeclaredReturning(preferences.returningSince, now)
            val returning = history.isReturning || declared
            if (returning) {
                factor *= 0.7
                note = note ?: if (history.isReturning) {
                    "Your last recorded session was more than four weeks ago, so volume and effort start lower. Build back over two or three weeks."
                } else {
                    "You said you are coming back after a break, so volume and effort start lower. Rebuild your plan after four weeks."
                }
            } else if (history.isInconsistent) {
                factor *= 0.85
            }
            val maxDifficulty = when (experience) {
                Experience.BEGINNER -> Difficulty.BEGINNER
                Experience.INTERMEDIATE -> Difficulty.INTERMEDIATE
                Experience.ADVANCED -> Difficulty.ADVANCED
            }
            return TrainingProfileSummary(
                trainingDays = days,
                weekdays = weekdays,
                goal = goal,
                secondaryGoal = secondary,
                experience = profile.experience,
                programmingExperience = experience,
                volumeFactor = factor,
                maxDifficulty = maxDifficulty,
                supervisionNote = note,
                isReturning = returning,
                priority = if (goal == Goal.MOBILITY) emptySet() else preferences.priorityMuscles
                    .filter { it in ProgrammeGroups.training }.take(2).toSet(),
            )
        }
    }
}

object GoalStyle {
    fun volumeFactor(goal: Goal): Double = when (goal) {
        Goal.MUSCLE -> 1.0
        Goal.STRENGTH -> 0.9
        Goal.GENERAL -> 0.85
        Goal.ATHLETIC -> 0.85
        Goal.ENDURANCE -> 0.75
        Goal.CONSISTENCY -> 0.8
        Goal.MOBILITY -> 0.55
    }

    fun isolationShare(goal: Goal): Int = if (goal == Goal.MUSCLE) 2 else if (goal == Goal.MOBILITY) 0 else 1
}

// MARK: Split selection

object TrainingSplitSelector {
    fun select(summary: TrainingProfileSummary): ProgrammeSplit {
        val days = summary.trainingDays
        val beginner = summary.programmingExperience == Experience.BEGINNER
        return when {
            days == 1 -> ProgrammeSplit(
                "full-body-1", "Full body · 1 day",
                "One session a week works best as a whole-body session: one compound for each major movement pattern, plus core work.",
                listOf(PlanKind.FULL),
            )
            days == 2 -> ProgrammeSplit(
                "full-body-2", "Full body · 2 days",
                "With two sessions, full body beats a split: every major muscle group gets trained twice a week, which is the strongest driver of progress at this frequency.",
                listOf(PlanKind.FULL, PlanKind.FULL),
            )
            days == 3 -> ProgrammeSplit(
                "full-body-3", "Full body · 3 days",
                "Three full-body sessions give every major muscle group three weekly exposures with at least one rest day between sessions. Isolation work is added only where the goal needs it.",
                listOf(PlanKind.FULL, PlanKind.FULL, PlanKind.FULL),
            )
            days == 4 -> ProgrammeSplit(
                "upper-lower-4", "Upper / lower · 4 days",
                "Upper / lower alternates regions, so each muscle group is trained twice a week with two full days of recovery built into the rotation. It also keeps sessions short enough to fit a busy week.",
                listOf(PlanKind.UPPER, PlanKind.LOWER, PlanKind.UPPER, PlanKind.LOWER),
            )
            days == 5 -> ProgrammeSplit(
                "upper-lower-full-5", "Upper / lower + full body · 5 days",
                "Five days fits an upper / lower rotation plus one balanced full-body session. The full-body day adds frequency without stacking the same region on back-to-back days.",
                listOf(PlanKind.UPPER, PlanKind.LOWER, PlanKind.UPPER, PlanKind.LOWER, PlanKind.FULL),
            )
            days == 6 && beginner -> ProgrammeSplit(
                "upper-lower-6", "Upper / lower · 6 days",
                "Six sessions is a lot for a beginner, so the engine keeps the simpler upper / lower rotation rather than a body-part split. Each region is trained three times with lighter sessions.",
                listOf(PlanKind.UPPER, PlanKind.LOWER, PlanKind.UPPER, PlanKind.LOWER, PlanKind.UPPER, PlanKind.LOWER),
            )
            days == 6 -> ProgrammeSplit(
                "push-pull-legs-6", "Push / pull / legs · 6 days",
                "Six days suits a push / pull / legs rotation run twice. Each session is smaller, every muscle group is trained twice a week, and the sequence keeps pressing away from pulling.",
                listOf(PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS, PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS),
            )
            summary.goal == Goal.MOBILITY -> ProgrammeSplit(
                "full-body-mobility-7", "Full body + mobility · 7 days",
                "Daily availability with a mobility goal keeps six strength sessions short and adds one mobility and recovery day.",
                listOf(PlanKind.FULL, PlanKind.UPPER, PlanKind.LOWER, PlanKind.FULL, PlanKind.UPPER, PlanKind.LOWER, PlanKind.MOBILITY),
            )
            else -> ProgrammeSplit(
                "push-pull-legs-7", "Push / pull / legs + recovery · 7 days",
                "Seven available days are capped at six strength sessions plus one mobility day. Training hard every single day leaves no recovery window.",
                listOf(PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS, PlanKind.UPPER, PlanKind.LOWER, PlanKind.MOBILITY, PlanKind.MOBILITY),
            )
        }
    }
}

// MARK: Session blueprints

object SessionBlueprints {
    fun blueprint(kind: PlanKind, variant: Int): SessionBlueprint = when (kind) {
        PlanKind.FULL -> {
            val lowerFirst = variant % 2 == 0
            val slots = if (lowerFirst) listOf(
                SessionSlot(MuscleGroup.QUADS, MovementPattern.SQUAT, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.HAMSTRINGS, MovementPattern.HINGE, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.SECONDARY_COMPOUND),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.ACCESSORY, optional = true),
                SessionSlot(MuscleGroup.ARMS, null, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.CALVES, MovementPattern.PLANTAR_FLEXION, SlotRole.ISOLATION, optional = true),
            ) else listOf(
                SessionSlot(MuscleGroup.BACK, MovementPattern.VERTICAL_PULL, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.QUADS, MovementPattern.SQUAT, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.SECONDARY_COMPOUND),
                SessionSlot(MuscleGroup.HAMSTRINGS, MovementPattern.HINGE, SlotRole.SECONDARY_COMPOUND),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE),
                SessionSlot(MuscleGroup.ARMS, null, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.CALVES, MovementPattern.PLANTAR_FLEXION, SlotRole.ISOLATION, optional = true),
            )
            SessionBlueprint(
                PlanKind.FULL,
                if (lowerFirst) "Full body · Squat focus" else "Full body · Pull focus",
                listOf(MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS, MuscleGroup.CHEST, MuscleGroup.BACK, MuscleGroup.SHOULDERS, MuscleGroup.CORE),
                if (lowerFirst) "Lower-body compounds first, then push and pull, so the largest movements get your freshest sets."
                else "A pulling compound opens the session, then a squat, a press and a hinge cover every pattern in one visit.",
                slots,
            )
        }
        PlanKind.UPPER -> SessionBlueprint(
            PlanKind.UPPER, "Upper body",
            listOf(MuscleGroup.CHEST, MuscleGroup.BACK, MuscleGroup.SHOULDERS, MuscleGroup.ARMS, MuscleGroup.CORE),
            "Balanced pressing and pulling so the shoulders stay healthy and every upper-body muscle gets direct work.",
            listOf(
                SessionSlot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.BACK, MovementPattern.VERTICAL_PULL, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.SECONDARY_COMPOUND),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.SHOULDER_ABDUCTION, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.ARMS, null, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE),
            ),
        )
        PlanKind.LOWER -> SessionBlueprint(
            PlanKind.LOWER, "Lower body",
            listOf(MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS, MuscleGroup.GLUTES, MuscleGroup.CALVES, MuscleGroup.CORE),
            "A squat and a hinge cover the two main lower-body patterns, then single-leg, calf and core work finish the session.",
            listOf(
                SessionSlot(MuscleGroup.QUADS, MovementPattern.SQUAT, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.HAMSTRINGS, MovementPattern.HINGE, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.GLUTES, MovementPattern.LUNGE, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.HAMSTRINGS, MovementPattern.KNEE_FLEXION, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.CALVES, MovementPattern.PLANTAR_FLEXION, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_ROTATION, SlotRole.CORE),
            ),
        )
        PlanKind.PUSH -> SessionBlueprint(
            PlanKind.PUSH, "Push",
            listOf(MuscleGroup.CHEST, MuscleGroup.SHOULDERS, MuscleGroup.ARMS, MuscleGroup.CORE),
            "Horizontal and vertical pressing with direct deltoid and triceps work, and no pulling overlap from the previous day.",
            listOf(
                SessionSlot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.VERTICAL_PUSH, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.CHEST, MovementPattern.HORIZONTAL_PUSH, SlotRole.ACCESSORY, optional = true),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.SHOULDER_ABDUCTION, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.ARMS, MovementPattern.ELBOW_EXTENSION, SlotRole.ISOLATION),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE),
            ),
        )
        PlanKind.PULL -> SessionBlueprint(
            PlanKind.PULL, "Pull",
            listOf(MuscleGroup.BACK, MuscleGroup.SHOULDERS, MuscleGroup.ARMS, MuscleGroup.CORE),
            "Vertical and horizontal pulling for the whole back, plus rear deltoids, biceps and core.",
            listOf(
                SessionSlot(MuscleGroup.BACK, MovementPattern.VERTICAL_PULL, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.BACK, MovementPattern.HORIZONTAL_PULL, SlotRole.SECONDARY_COMPOUND, optional = true),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.SHOULDER_ABDUCTION, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.ARMS, MovementPattern.ELBOW_FLEXION, SlotRole.ISOLATION),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_ROTATION, SlotRole.CORE),
            ),
        )
        PlanKind.LEGS -> SessionBlueprint(
            PlanKind.LEGS, "Legs",
            listOf(MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS, MuscleGroup.GLUTES, MuscleGroup.CALVES, MuscleGroup.CORE),
            "A squat and hinge lead, then single-leg, hamstring, calf and core work cover the rest without repeating a pattern.",
            listOf(
                SessionSlot(MuscleGroup.QUADS, MovementPattern.SQUAT, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.GLUTES, MovementPattern.HINGE, SlotRole.PRIMARY_COMPOUND),
                SessionSlot(MuscleGroup.QUADS, MovementPattern.LUNGE, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.HAMSTRINGS, MovementPattern.KNEE_FLEXION, SlotRole.ISOLATION),
                SessionSlot(MuscleGroup.CALVES, MovementPattern.PLANTAR_FLEXION, SlotRole.ISOLATION, optional = true),
                SessionSlot(MuscleGroup.CORE, MovementPattern.ANTI_EXTENSION, SlotRole.CORE),
            ),
        )
        PlanKind.MOBILITY -> SessionBlueprint(
            PlanKind.MOBILITY, "Mobility & recovery",
            listOf(MuscleGroup.HIPS, MuscleGroup.BACK, MuscleGroup.SHOULDERS),
            "Gentle mobility and easy movement. This day supports recovery instead of adding training stress.",
            listOf(
                SessionSlot(MuscleGroup.HIPS, MovementPattern.MOBILITY, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.BACK, MovementPattern.MOBILITY, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.SHOULDERS, MovementPattern.MOBILITY, SlotRole.ACCESSORY),
                SessionSlot(MuscleGroup.HAMSTRINGS, MovementPattern.MOBILITY, SlotRole.ACCESSORY, optional = true),
            ),
        )
    }

    fun warmup(kind: PlanKind): List<String> {
        if (kind == PlanKind.MOBILITY) {
            return listOf(
                "2–3 minutes of easy walking or gentle marching",
                "Move through each mobility drill slowly; stay well below pain",
            )
        }
        val lower = kind == PlanKind.LOWER || kind == PlanKind.LEGS
        val upper = kind == PlanKind.UPPER || kind == PlanKind.PUSH || kind == PlanKind.PULL
        return listOf(
            "5 minutes of easy cardio — walk, bike, or row",
            if (lower) "10 leg swings each side and 10 bodyweight squats"
            else "10 arm circles each direction and 10 shoulder rolls",
            if (upper) "One light set of your first exercise"
            else "10 slow hip hinges and 10 glute bridges",
        )
    }

    fun cooldown(kind: PlanKind): List<String> {
        if (kind == PlanKind.MOBILITY) {
            return listOf(
                "Finish with 3 slow breaths in a comfortable seated position",
                "Drink some water and note how your body feels",
            )
        }
        return listOf(
            "3–5 minutes of easy walking to bring your heart rate down",
            if (kind == PlanKind.LOWER || kind == PlanKind.LEGS)
                "Hold a gentle hamstring and hip flexor stretch for 30 seconds each side"
            else "Hold a gentle chest and lat stretch for 30 seconds each side",
            "Take a few slow breaths and note your effort for next time",
        )
    }
}

// MARK: Exercise selection

class SelectionContext(
    val summary: TrainingProfileSummary,
    val profile: Profile,
    val preferences: Preferences,
    val catalog: List<Exercise>,
    val recentUsage: Set<String> = emptySet(),
) {
    val weekUsage: MutableMap<String, Int> = mutableMapOf()
    val avoided: Set<String> = preferences.avoidExercises.toSet() + TrainingHistoryAnalyzer.reportedUnavailable(profile)
    /** Weekly direct-set caps per muscle group, from the volume model. */
    val volumeCaps: MutableMap<MuscleGroup, Double> = mutableMapOf()
    val weeklySets: MutableMap<MuscleGroup, Double> = mutableMapOf()
}

object ExerciseSelectionEngine {
    fun allowedDifficulties(experience: Experience): Set<Difficulty> = when (experience) {
        Experience.BEGINNER -> setOf(Difficulty.BEGINNER)
        Experience.INTERMEDIATE -> setOf(Difficulty.BEGINNER, Difficulty.INTERMEDIATE)
        Experience.ADVANCED -> setOf(Difficulty.BEGINNER, Difficulty.INTERMEDIATE, Difficulty.ADVANCED)
    }

    /** Records whose equipment list means "any one of these". */
    private val ANY_EQUIPMENT = setOf(
        "goblet-squat", "romanian-deadlift", "face-pull", "pallof-press",
        "lat-pulldown", "seated-cable-row", "farmer-carry",
    )

    /** Listed equipment that only adds load or comfort and is not required. */
    private val OPTIONAL_EQUIPMENT: Map<String, Set<Equipment>> = mapOf(
        "split-squat" to setOf(Equipment.DUMBBELLS),
        "walking-lunge" to setOf(Equipment.DUMBBELLS),
        "standing-calf-raise" to setOf(Equipment.DUMBBELLS),
        "step-up" to setOf(Equipment.DUMBBELLS),
        "hip-thrust" to setOf(Equipment.BARBELL),
        "glute-bridge" to setOf(Equipment.BENCH),
    )

    fun isAvailable(exercise: Exercise, equipment: List<Equipment>): Boolean {
        val optional = OPTIONAL_EQUIPMENT[exercise.id].orEmpty()
        val required = exercise.equipment.filter { it != Equipment.BODYWEIGHT && it !in optional }
        return if (exercise.id in ANY_EQUIPMENT) {
            required.isEmpty() || required.any { it in equipment }
        } else {
            required.all { it in equipment }
        }
    }

    fun describesProblem(text: String): Boolean = listOf(
        "pain", "injur", "hurt", "operat", "surgery", "sore", "discomfort", "strain", "sprain", "torn", "tear", "arthritis",
    ).any { text.contains(it) }

    fun limitationExclusions(limitations: String?): Set<MovementPattern> {
        val text = limitations?.lowercase().orEmpty()
        if (text.isEmpty()) return emptySet()
        if (!describesProblem(text)) return emptySet()
        val excluded = mutableSetOf<MovementPattern>()
        if (text.contains("knee")) excluded.add(MovementPattern.JUMP)
        if (text.contains("shoulder")) excluded.add(MovementPattern.VERTICAL_PUSH)
        if (text.contains("ankle")) {
            excluded.add(MovementPattern.JUMP)
            excluded.add(MovementPattern.PLANTAR_FLEXION)
        }
        return excluded
    }

    fun pick(
        slot: SessionSlot,
        context: SelectionContext,
        usedToday: Set<String>,
        patternsToday: Set<MovementPattern>,
        groupsToday: Map<MuscleGroup, Int>,
    ): Exercise? {
        val allowed = allowedDifficulties(context.summary.programmingExperience)
        val excludedPatterns = limitationExclusions(context.profile.limitations)
        val category = if (slot.pattern == MovementPattern.MOBILITY) ExerciseCategory.MOBILITY else ExerciseCategory.STRENGTH
        val group = slot.group
        val goal = context.summary.goal

        fun eligible(exercise: Exercise): Boolean {
            if (!exercise.isActive) return false
            if (exercise.category != category) return false
            if (exercise.difficulty !in allowed) return false
            if (!isAvailable(exercise, context.preferences.equipment)) return false
            if (context.avoided.contains(exercise.id)) return false
            if (usedToday.contains(exercise.id)) return false
            exercise.movementPattern?.let { if (excludedPatterns.contains(it)) return false }
            if (category == ExerciseCategory.MOBILITY) return true
            if (!ExerciseShape.suits(exercise, slot.role)) return false
            // Volume guard: never stack a muscle group far past its weekly cap.
            for (primary in exercise.primaryGroups) {
                val projected = context.weeklySets[primary] ?: 0.0
                // Leave headroom for at least a two-set prescription so a single
                // pick cannot overshoot the cap.
                if (projected + 2 >= (context.volumeCaps[primary] ?: Double.MAX_VALUE)) return false
            }
            return exercise.primaryGroups.contains(group) ||
                exercise.secondaryGroups.contains(group) ||
                group == MuscleGroup.FULL_BODY
        }

        fun score(exercise: Exercise): Int {
            var value = 100
            val primaryHit = exercise.primaryGroups.contains(group)
            value += if (primaryHit) 30 else 5
            val slotPattern = slot.pattern
            if (slotPattern != null) {
                value += when {
                    exercise.movementPattern == slotPattern -> 25
                    ExerciseShape.patternFamily(exercise.movementPattern) == ExerciseShape.patternFamily(slotPattern) -> 10
                    else -> -12
                }
            }
            when (slot.role) {
                SlotRole.PRIMARY_COMPOUND, SlotRole.SECONDARY_COMPOUND ->
                    value += if (ExerciseShape.isCompound(exercise)) 18 else -30
                SlotRole.ISOLATION ->
                    value += if (ExerciseShape.isCompound(exercise)) -18 else 16
                SlotRole.ACCESSORY ->
                    value += if (ExerciseShape.isCompound(exercise)) 8 else 2
                SlotRole.CORE ->
                    value += if (group == MuscleGroup.CORE) 8 else 0
            }
            if (exercise.supportedGoals.contains(goal)) value += 8
            if (exercise.experienceLevel == context.profile.experience) value += 6
            if (exercise.experienceLevel == context.summary.programmingExperience) value += 4
            if (context.preferences.preferredExercises?.contains(exercise.id) == true) value += 20
            val weekCount = context.weekUsage[exercise.id] ?: 0
            value -= weekCount * 22
            // Keep the lifts already being trained so progress can be measured.
            if (context.recentUsage.contains(exercise.id)) value += 18
            val mainLift = slot.role == SlotRole.PRIMARY_COMPOUND || slot.role == SlotRole.SECONDARY_COMPOUND
            if (mainLift && (goal == Goal.STRENGTH || goal == Goal.MUSCLE || goal == Goal.GENERAL) &&
                ExerciseShape.isLoadable(exercise)
            ) {
                value += if (context.summary.programmingExperience == Experience.BEGINNER) 10 else 20
                if (goal == Goal.STRENGTH && Equipment.BARBELL in exercise.equipment) value += 8
            }
            if (exercise.id in ExerciseShape.HOLDS) value -= 30
            context.summary.secondaryGoal?.let { if (exercise.supportedGoals.contains(it)) value += 4 }
            exercise.movementPattern?.let { if (patternsToday.contains(it)) value -= 40 }
            if (exercise.primaryGroups.any { (groupsToday[it] ?: 0) >= 2 }) value -= 12
            if (exercise.primaryGroups.contains(MuscleGroup.CORE) && groupsToday.containsKey(MuscleGroup.CORE)) value -= 35
            if (context.summary.experience == Experience.BEGINNER && ExerciseShape.isCompound(exercise)) value += 5
            return value
        }

        val best = context.catalog
            .filter { eligible(it) }
            .map { it to score(it) }
            .sortedWith(compareByDescending<Pair<Exercise, Int>> { it.second }.thenBy { it.first.id })
            .firstOrNull() ?: return null
        context.weekUsage[best.first.id] = (context.weekUsage[best.first.id] ?: 0) + 1
        return best.first
    }

    /** Last-resort choice when no exercise matches a slot's group and pattern. */
    fun fallbackPick(
        slot: SessionSlot,
        focus: List<MuscleGroup>,
        context: SelectionContext,
        usedToday: Set<String>,
        respectCaps: Boolean,
    ): Exercise? {
        val mobility = slot.pattern == MovementPattern.MOBILITY
        val allowed = allowedDifficulties(context.summary.programmingExperience)
        val excluded = limitationExclusions(context.profile.limitations)
        return context.catalog
            .filter { exercise ->
                exercise.isActive &&
                    exercise.category == (if (mobility) ExerciseCategory.MOBILITY else ExerciseCategory.STRENGTH) &&
                    (mobility || exercise.primaryGroups.any { it in focus }) &&
                    ExerciseShape.suits(exercise, slot.role) &&
                    (!respectCaps || mobility || exercise.primaryGroups.all {
                        (context.weeklySets[it] ?: 0.0) + 2 < (context.volumeCaps[it] ?: Double.MAX_VALUE)
                    }) &&
                    allowed.contains(exercise.difficulty) &&
                    isAvailable(exercise, context.preferences.equipment) &&
                    !context.avoided.contains(exercise.id) &&
                    !usedToday.contains(exercise.id) &&
                    (exercise.movementPattern == null || !excluded.contains(exercise.movementPattern))
            }
            .sortedWith(
                compareByDescending<Exercise> { if (ExerciseShape.isCompound(it)) 1 else 0 }
                    .thenBy { it.id },
            )
            .firstOrNull()
    }

    fun substitute(forExercise: Exercise, context: SelectionContext, excluding: Set<String>): Exercise? {
        val allowed = allowedDifficulties(context.summary.programmingExperience)
        val banned = limitationExclusions(context.profile.limitations)
        return context.catalog
            .filter { candidate ->
                candidate.id != forExercise.id &&
                    !excluding.contains(candidate.id) &&
                    !context.avoided.contains(candidate.id) &&
                    candidate.isActive &&
                    candidate.category == forExercise.category &&
                    allowed.contains(candidate.difficulty) &&
                    isAvailable(candidate, context.preferences.equipment) &&
                    candidate.primaryGroups.any { forExercise.primaryGroups.contains(it) } &&
                    (forExercise.movementPattern == null ||
                        ExerciseShape.patternFamily(candidate.movementPattern) == ExerciseShape.patternFamily(forExercise.movementPattern)) &&
                    (candidate.movementPattern == null || !banned.contains(candidate.movementPattern))
            }
            .sortedWith(
                compareByDescending<Exercise> { if (it.movementPattern == forExercise.movementPattern) 1 else 0 }
                    .thenByDescending { if (ExerciseShape.isCompound(it) == ExerciseShape.isCompound(forExercise)) 1 else 0 }
                    .thenBy { it.id },
            )
            .firstOrNull()
    }
}

// MARK: Prescription

object PrescriptionRules {
    fun slotBudget(minutes: Int, experience: Experience): Int {
        var count = when {
            minutes < 20 -> 2
            minutes < 30 -> 3
            minutes < 45 -> 4
            minutes < 60 -> 5
            minutes < 80 -> 6
            else -> 7
        }
        count = minOf(count, maxExercises(experience))
        return maxOf(2, count)
    }

    /** Weekly volume stays sustainable by capping exercises per session. */
    fun maxExercises(experience: Experience): Int = when (experience) {
        Experience.BEGINNER -> 4
        Experience.INTERMEDIATE -> 5
        Experience.ADVANCED -> 6
    }

    fun prescription(role: SlotRole, group: MuscleGroup, goal: Goal, experience: Experience): ProgrammePrescription {
        var sets: Int
        var repsMin: Int
        var repsMax: Int
        var rest: Int
        var rir: Int

        when (goal) {
            Goal.STRENGTH -> when (role) {
                SlotRole.PRIMARY_COMPOUND, SlotRole.SECONDARY_COMPOUND -> {
                    sets = if (experience == Experience.ADVANCED) 4 else 3
                    val reps = if (experience == Experience.BEGINNER) 6 to 8 else 4 to 6
                    repsMin = reps.first; repsMax = reps.second
                    rest = 150
                    rir = if (experience == Experience.BEGINNER) 3 else 2
                }
                else -> { sets = 2; repsMin = 8; repsMax = 12; rest = 90; rir = 2 }
            }
            Goal.MUSCLE -> when (role) {
                SlotRole.PRIMARY_COMPOUND, SlotRole.SECONDARY_COMPOUND -> {
                    sets = if (experience == Experience.BEGINNER) 3 else 4
                    repsMin = 6; repsMax = 10; rest = 120
                    rir = if (experience == Experience.BEGINNER) 2 else 1
                }
                else -> {
                    sets = if (experience == Experience.BEGINNER) 2 else 3
                    repsMin = 10; repsMax = 15; rest = 75; rir = 1
                }
            }
            Goal.ENDURANCE -> { sets = 2; repsMin = 12; repsMax = 20; rest = 45; rir = 3 }
            Goal.ATHLETIC -> {
                sets = if (experience == Experience.BEGINNER) 2 else 3
                repsMin = 8; repsMax = 15; rest = 60; rir = 2
            }
            Goal.MOBILITY -> { sets = 2; repsMin = 5; repsMax = 8; rest = 30; rir = 4 }
            else -> when (role) {
                SlotRole.CORE -> { sets = 3; repsMin = 10; repsMax = 15; rest = 45; rir = 2 }
                SlotRole.ISOLATION -> {
                    sets = if (experience == Experience.BEGINNER) 2 else 3
                    repsMin = 10; repsMax = 15; rest = 60; rir = 1
                }
                SlotRole.ACCESSORY -> { sets = 3; repsMin = 8; repsMax = 12; rest = 75; rir = 2 }
                else -> {
                    sets = if (experience == Experience.BEGINNER) 3 else if (experience == Experience.ADVANCED) 4 else 3
                    repsMin = 8; repsMax = 12; rest = 90; rir = 2
                }
            }
        }
        if (group.isSmallMuscle) sets = minOf(sets, 3)
        if (experience == Experience.BEGINNER) sets = minOf(sets, 3)
        return ProgrammePrescription(
            sets = maxOf(2, minOf(5, sets)),
            repsMin = repsMin,
            repsMax = repsMax,
            restSeconds = rest,
            rir = rir,
        )
    }

    fun estimatedMinutes(exercises: List<ProgrammePrescription>): Int {
        val work = exercises.sumOf { item ->
            val perSet = maxOf(20, item.repsMax * 3) + item.restSeconds
            item.sets * perSet - item.restSeconds
        }
        // Warm-up, transitions between exercises and cool-down all take time.
        val seconds = 480 + work + 60 * maxOf(0, exercises.size - 1) + 240
        return maxOf(10, Math.round(seconds / 60.0).toInt())
    }
}

// MARK: Volume and recovery

object VolumeModel {
    fun target(
        group: MuscleGroup,
        experience: Experience,
        goal: Goal,
        volumeFactor: Double,
        priority: Boolean = false,
    ): Pair<Double, Double> {
        val base = when (experience) {
            Experience.BEGINNER -> 8.0 to 14.0
            Experience.INTERMEDIATE -> 10.0 to 18.0
            Experience.ADVANCED -> 12.0 to 22.0
        }
        var factor = GoalStyle.volumeFactor(goal) * volumeFactor
        if (group.isSmallMuscle) factor *= 0.7
        if (priority) factor *= 1.25
        val minimum = maxOf(3.0, Math.round(base.first * factor).toDouble())
        val maximum = maxOf(minimum + 4, minOf(26.0, Math.round(base.second * factor).toDouble()))
        return minimum to maximum
    }

    fun weeklyReport(days: List<WorkoutDay>, catalog: List<Exercise>, summary: TrainingProfileSummary): WeeklyVolumeReport {
        val byId = catalog.associateBy { it.id }
        val direct = mutableMapOf<MuscleGroup, Double>()
        val indirect = mutableMapOf<MuscleGroup, Double>()
        for (day in days.filter { !it.isRestDay }) {
            for (item in day.exercises) {
                val exercise = byId[item.exerciseId] ?: continue
                val sets = item.sets.toDouble()
                exercise.primaryGroups.distinct().forEach { group ->
                    direct[group] = (direct[group] ?: 0.0) + sets
                }
                // One fractional contribution per group, not per muscle within
                // the group, so a wide secondary list cannot inflate volume.
                exercise.secondaryMuscles.map { it.group }.distinct()
                    .filter { !exercise.primaryGroups.contains(it) }
                    .forEach { group -> indirect[group] = (indirect[group] ?: 0.0) + sets * 0.5 }
            }
        }
        val report = mutableMapOf<MuscleGroup, MuscleVolume>()
        for (group in ProgrammeGroups.training) {
            val target = target(
                group, summary.programmingExperience, summary.goal, summary.volumeFactor, group in summary.priority,
            )
            report[group] = MuscleVolume(
                direct = direct[group] ?: 0.0,
                indirect = indirect[group] ?: 0.0,
                targetMin = target.first,
                targetMax = target.second,
            )
        }
        return WeeklyVolumeReport(report)
    }

    fun dayGroups(day: WorkoutDay, catalog: List<Exercise>): Map<MuscleGroup, Double> {
        val byId = catalog.associateBy { it.id }
        val result = mutableMapOf<MuscleGroup, Double>()
        for (item in day.exercises) {
            val exercise = byId[item.exerciseId] ?: continue
            val sets = item.sets.toDouble()
            exercise.primaryGroups.distinct().filter { it != MuscleGroup.FULL_BODY }.forEach { group ->
                result[group] = (result[group] ?: 0.0) + sets
            }
            exercise.secondaryMuscles.map { it.group }.distinct().forEach { group ->
                if (group == MuscleGroup.FULL_BODY || exercise.primaryGroups.contains(group)) return@forEach
                result[group] = (result[group] ?: 0.0) + sets * 0.5
            }
        }
        return result
    }
}

object RecoveryModel {
    /** Only large muscle groups drive the consecutive-day rule. */
    val MAJOR_GROUPS = setOf(
        MuscleGroup.CHEST, MuscleGroup.BACK, MuscleGroup.SHOULDERS,
        MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS, MuscleGroup.GLUTES,
    )
    const val HEAVY_THRESHOLD = 12.0
    const val MODERATE_THRESHOLD = 8.0

    data class Conflict(
        val group: MuscleGroup,
        val firstDay: Int,
        val secondDay: Int,
        val firstSets: Double,
        val secondSets: Double,
    )

    fun conflicts(days: List<WorkoutDay>, catalog: List<Exercise>): List<Conflict> {
        val training = days.filter { !it.isRestDay }.sortedBy { it.dayIndex }
        if (training.size < 2) return emptyList()
        val perDay = training.map { (it.weekday ?: (it.dayIndex + 1)) to VolumeModel.dayGroups(it, catalog) }
        val result = mutableListOf<Conflict>()
        perDay.indices.forEach { index ->
            val next = (index + 1) % perDay.size
            val (dayA, groupsA) = perDay[index]
            val (dayB, groupsB) = perDay[next]
            val adjacent = dayB == dayA + 1 || (dayA == 7 && dayB == 1)
            if (!adjacent) return@forEach
            groupsA.toSortedMap(compareBy { it.name }).forEach { (group, setsA) ->
                val setsB = groupsB[group] ?: return@forEach
                if (!MAJOR_GROUPS.contains(group)) return@forEach
                if (setsA >= MODERATE_THRESHOLD && setsB >= MODERATE_THRESHOLD) {
                    result.add(Conflict(group, dayA, dayB, setsA, setsB))
                }
            }
        }
        return result
    }
}

// MARK: Progression

object ProgressionPlanner {
    fun programmeWeeks(goal: Goal, experience: Experience): Int = when (goal) {
        Goal.STRENGTH -> if (experience == Experience.ADVANCED) 12 else 8
        Goal.MOBILITY -> 6
        Goal.ENDURANCE, Goal.ATHLETIC, Goal.MUSCLE, Goal.GENERAL, Goal.CONSISTENCY -> 8
    }

    fun block(goal: Goal, experience: Experience): ProgrammeBlock {
        val weeks = programmeWeeks(goal, experience)
        val baseRIR = if (experience == Experience.BEGINNER) 3 else if (goal == Goal.STRENGTH) 2 else 1
        val deloadWeek = if (weeks >= 8 && experience != Experience.BEGINNER) weeks else null
        val plans = (1..weeks).map { index ->
            if (deloadWeek == index) {
                ProgrammeWeekPlan(
                    index, "Deload", -1, baseRIR + 2, 0,
                    "Reduce the working sets by one per exercise and stop every set two reps short. This week lets fatigue drop so the next block starts fresh.",
                )
            } else {
                val cycle = (index - 1) % 4
                val setAdjustment = if (cycle == 2) 1 else 0
                val repAdjustment = when (cycle) {
                    1 -> 1
                    3 -> 2
                    else -> 0
                }
                val label = when (cycle) {
                    0 -> if (index == 1) "Baseline" else "Reload"
                    1 -> "Reps build"
                    2 -> "Set added"
                    else -> "Peak reps"
                }
                ProgrammeWeekPlan(
                    index, label, setAdjustment,
                    maxOf(1, baseRIR - if (cycle == 3) 1 else 0),
                    repAdjustment,
                    note(label),
                )
            }
        }
        val deloadText = deloadWeek?.let { " Week $it is a planned deload." } ?: ""
        return ProgrammeBlock(
            weeks = weeks,
            weekPlans = plans,
            deloadWeek = deloadWeek,
            rationale = "Exercise selection stays stable so you can measure progress. Repetitions move first inside the prescribed range; resistance increases only when every set reaches the top of the range with the target effort.$deloadText",
        )
    }

    private fun note(label: String): String = when (label) {
        "Baseline" -> "Start at a load you can control for every prescribed rep. Stop each set with reps in reserve."
        "Reps build" -> "Add one repetition per set where you can keep clean technique."
        "Set added" -> "Add one working set to the main compound movements only."
        "Peak reps" -> "Push repetitions toward the top of the range. Do not add load until you own the range."
        else -> "Reset to the prescribed reps at the same load and rebuild."
    }
}

/**
 * Next-load guidance for one exercise, from the last session that included it.
 * Double progression: add weight only after every set reaches the top of the range.
 */
object ProgressionAdvisor {
    enum class Kind { INCREASE, ADD_REPS, HOLD, RETURNING }

    data class Advice(val kind: Kind, val weightKg: Double)

    fun advice(
        exerciseId: String,
        sets: Int,
        repsMin: Int,
        repsMax: Int,
        sessions: List<WorkoutSession>,
        incrementKg: Double,
        now: Long = System.currentTimeMillis(),
    ): Advice? {
        val latest = sessions.filter { it.isCompleted }
            .sortedByDescending { it.startedAt }
            .asSequence()
            .map { session ->
                session to session.sets.filter { it.exerciseId == exerciseId && !it.isWarmupSet && (it.weightKg ?: 0.0) > 0 }
            }
            .firstOrNull { it.second.isNotEmpty() } ?: return null
        val top = latest.second.maxOf { it.weightKg!! }
        if (now - latest.first.startedAt > 28 * 86_400_000L) {
            val reduced = kotlin.math.floor(top * 0.9 / incrementKg) * incrementKg
            return Advice(Kind.RETURNING, maxOf(incrementKg, reduced))
        }
        val working = latest.second.filter { it.weightKg == top }
        if (working.any { it.reps < repsMin }) return Advice(Kind.HOLD, top)
        val earned = working.size >= sets && working.all { it.reps >= repsMax && (it.rir ?: 1.0) >= 1 }
        return if (earned) Advice(Kind.INCREASE, top + incrementKg) else Advice(Kind.ADD_REPS, top)
    }
}

// MARK: History and adaptation

data class TrainingSignals(
    val completedSessionsLast28: Int = 0,
    val plannedSessionsLast28: Int = 0,
    val completedThisWeek: Int = 0,
    val missedThisWeek: Int = 0,
    val extraSessionsThisWeek: Int = 0,
    val consistency: Double = 1.0,
    val progressingExercises: Set<String> = emptySet(),
    val stallingExercises: Set<String> = emptySet(),
) {
    companion object {
        val EMPTY = TrainingSignals()
    }
}

data class TrainingRecommendation(val kind: Kind, val exerciseId: String?, val message: String) {
    enum class Kind { PROGRESS, HOLD, REDUCE_VOLUME, RESCHEDULE, SKIP_MISSED, SUBSTITUTE, CONSISTENCY }
}

data class TrainingAdaptation(
    val signals: TrainingSignals,
    val recommendations: List<TrainingRecommendation>,
    val summary: String,
) {
    companion object {
        val NONE = TrainingAdaptation(TrainingSignals.EMPTY, emptyList(), "")
    }
}

object TrainingHistoryAnalyzer {
    /**
     * Exercises left out for a recorded limitation. A deliberately small,
     * conservative heuristic that needs expert review; it diagnoses nothing.
     */
    fun reportedUnavailable(profile: Profile): Set<String> {
        val text = profile.limitations?.lowercase() ?: return emptySet()
        val back = listOf("lower back", "back pain", "spine", "disc").any { text.contains(it) }
        if (!back || !ExerciseSelectionEngine.describesProblem(text)) return emptySet()
        return setOf("barbell-back-squat", "romanian-deadlift", "single-leg-rdl", "kettlebell-swing")
    }

    private const val RETURN_WINDOW = 28 * 86_400_000L

    /** A declared return counts for four weeks from the day it was set. */
    fun isDeclaredReturning(since: Long?, now: Long): Boolean = since != null && now - since < RETURN_WINDOW

    /** The date to store: an active one is kept so saving again does not extend it. */
    fun returningSince(previous: Long?, selected: Boolean, now: Long): Long? = when {
        !selected -> null
        isDeclaredReturning(previous, now) -> previous
        else -> now
    }

    data class History(val isReturning: Boolean = false, val isInconsistent: Boolean = false)

    /** What recorded sessions say about readiness. No history means no signal. */
    fun history(sessions: List<WorkoutSession>, trainingDays: Int, now: Long): History {
        val dates = sessions.filter { it.isCompleted }.map { it.endedAt ?: it.startedAt }
        if (dates.isEmpty()) return History()
        val day = 86_400_000L
        if (now - dates.max() > 28 * day) return History(isReturning = true)
        val recent = dates.count { now - it <= 28 * day }
        // Only judge consistency once there are three weeks of records.
        val inconsistent = now - dates.min() >= 21 * day && recent >= 4 &&
            recent.toDouble() / (trainingDays * 4) < 0.6
        return History(isInconsistent = inconsistent)
    }

    fun signals(sessions: List<WorkoutSession>, plan: WorkoutPlan?, profile: Profile, now: Long): TrainingSignals {
        val completed = sessions.filter { it.isCompleted }
        if (completed.isEmpty() && plan == null) return TrainingSignals.EMPTY
        val zone = ZoneId.systemDefault()
        val today = LocalDate.ofInstant(Instant.ofEpochMilli(now), zone)
        val monthAgo = today.minusDays(28)
        fun sessionDate(session: WorkoutSession): LocalDate =
            LocalDate.ofInstant(Instant.ofEpochMilli(session.endedAt ?: session.startedAt), zone)

        val recent = completed.filter { !sessionDate(it).isBefore(monthAgo) }
        var signals = TrainingSignals(completedSessionsLast28 = recent.size)
        val weekStart = today.with(DayOfWeek.MONDAY)
        val thisWeek = completed.filter { !sessionDate(it).isBefore(weekStart) }

        val extra = thisWeek.count { session ->
            val dayId = session.planDayId
            when {
                plan == null -> false
                dayId == null -> true
                else -> plan.days.none { it.id == dayId && !it.isRestDay }
            }
        }

        var missed = 0
        var planned = 0
        if (plan != null) {
            val plannedDays = plan.days.filter { !it.isRestDay }
            planned = plannedDays.size * 4
            missed = plannedDays.count { day ->
                val weekday = day.weekday ?: return@count false
                val date = weekStart.plusDays((weekday - 1).toLong())
                date < today && thisWeek.none { sessionDate(it) == date }
            }
        }

        signals = signals.copy(
            completedThisWeek = thisWeek.size,
            extraSessionsThisWeek = extra,
            missedThisWeek = missed,
            plannedSessionsLast28 = planned,
            consistency = if (planned > 0) minOf(1.0, recent.size.toDouble() / planned) else 1.0,
        )

        val byExercise = recent.flatMap { session -> session.sets.filter { !it.isWarmupSet }.map { session to it } }
            .groupBy { it.second.exerciseId }
        val progressing = mutableSetOf<String>()
        val stalling = mutableSetOf<String>()
        for ((exerciseId, entries) in byExercise) {
            if (entries.size < 4) continue
            val lastEight = entries.sortedByDescending { it.first.startedAt }.take(8)
            val averageReps = lastEight.sumOf { it.second.reps }.toDouble() / lastEight.size
            val rirs = lastEight.mapNotNull { it.second.rir }
            val averageRIR = if (rirs.isEmpty()) null else rirs.sum() / rirs.size
            val plannedExercise = plan?.days?.flatMap { it.exercises }?.firstOrNull { it.exerciseId == exerciseId } ?: continue
            if (averageReps >= plannedExercise.repsMax && (averageRIR ?: 2.0) <= 2.0) {
                progressing.add(exerciseId)
            } else if (averageReps < plannedExercise.repsMin) {
                stalling.add(exerciseId)
            }
        }
        return signals.copy(progressingExercises = progressing, stallingExercises = stalling)
    }

    fun adaptation(sessions: List<WorkoutSession>, plan: WorkoutPlan?, profile: Profile, now: Long): TrainingAdaptation {
        val signals = signals(sessions, plan, profile, now)
        val recommendations = mutableListOf<TrainingRecommendation>()
        if (signals.missedThisWeek >= 2) {
            recommendations.add(
                TrainingRecommendation(
                    TrainingRecommendation.Kind.SKIP_MISSED, null,
                    "You missed ${signals.missedThisWeek} planned sessions this week. Do not stack them into the days that are left. Continue with the next scheduled session and let the missed ones go.",
                ),
            )
        }
        if (signals.missedThisWeek >= 3 || signals.consistency < 0.6) {
            recommendations.add(
                TrainingRecommendation(
                    TrainingRecommendation.Kind.REDUCE_VOLUME, null,
                    "Recent consistency is below plan. Future sessions keep the same movements but drop one set from accessory work until you complete two full weeks.",
                ),
            )
        }
        if (signals.extraSessionsThisWeek > 0) {
            recommendations.add(
                TrainingRecommendation(
                    TrainingRecommendation.Kind.HOLD, null,
                    "You logged ${signals.extraSessionsThisWeek} extra session(s). They count as real volume, so the next planned session keeps its prescription instead of adding more.",
                ),
            )
        }
        signals.progressingExercises.sorted().forEach { id ->
            recommendations.add(
                TrainingRecommendation(
                    TrainingRecommendation.Kind.PROGRESS, id,
                    "You reached the top of the rep range on ${PlanGenerator.exerciseName(id)} with the target effort. Add the smallest available load increase next time and build back up the range.",
                ),
            )
        }
        signals.stallingExercises.sorted().forEach { id ->
            recommendations.add(
                TrainingRecommendation(
                    TrainingRecommendation.Kind.REDUCE_VOLUME, id,
                    "Repetitions on ${PlanGenerator.exerciseName(id)} are below the prescribed range. Drop one set, check sleep and food, and rebuild before adding load.",
                ),
            )
        }
        val summary = when {
            signals.completedThisWeek == 0 && signals.missedThisWeek == 0 -> "No sessions logged this week yet."
            signals.missedThisWeek == 0 -> "${signals.completedThisWeek} session(s) completed this week and no planned session missed."
            else -> "${signals.completedThisWeek} session(s) completed and ${signals.missedThisWeek} planned session(s) missed this week."
        }
        return TrainingAdaptation(signals, recommendations, summary)
    }

    fun volumePenalty(signals: TrainingSignals): Double {
        if (signals.completedSessionsLast28 < 4) return 1.0
        return if (signals.consistency < 0.6) 0.85 else 1.0
    }
}

// MARK: Narrative

object ProgrammeNarrative {
    fun splitSummary(profile: Profile, preferences: Preferences): ProgrammeSplit {
        val summary = TrainingProfileSummary.make(profile, preferences)
        return TrainingSplitSelector.select(summary)
    }

    fun volumeSummary(report: WeeklyVolumeReport): String = ProgrammeGroups.training
        .mapNotNull { group ->
            val value = report.byGroup[group] ?: return@mapNotNull null
            if (value.direct <= 0) null else "${group.label} ${value.direct.toInt()} sets"
        }
        .joinToString(" · ")

    fun progressionSummary(block: ProgrammeBlock): String {
        val list = block.weekPlans.joinToString(" · ") { "W${it.index} ${it.label}" }
        return "${block.weeks}-week plan: $list"
    }

    fun dayPurpose(day: WorkoutDay, catalog: List<Exercise>, splitName: String): String {
        if (day.isRestDay) return "A planned rest day. Recovery is where the training effect happens."
        val byId = catalog.associateBy { it.id }
        val exercises = day.exercises.mapNotNull { byId[it.exerciseId] }
        val groups = exercises.flatMap { it.primaryGroups }.distinct().sortedBy { it.programmeOrder }
        val compounds = exercises.count { ExerciseShape.isCompound(it) }
        val isolations = exercises.size - compounds
        val groupList = groups.joinToString(", ") { it.label }
        val verb = if (groups.size == 1) "is" else "are"
        val mix = listOfNotNull(
            if (compounds > 0) "$compounds compound" else null,
            if (isolations > 0) "$isolations isolation" else null,
        ).joinToString(" and ")
        return "$groupList $verb the target today. $mix exercises keep the session within about ${day.estimatedMinutes} minutes. This day is part of your $splitName structure."
    }
}
