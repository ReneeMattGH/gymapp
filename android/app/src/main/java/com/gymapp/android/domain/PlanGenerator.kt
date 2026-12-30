package com.gymapp.android.domain

import com.gymapp.android.core.FormaDate
import com.gymapp.android.core.IDs
import com.gymapp.android.core.StoredTimestamp
import com.gymapp.android.domain.programming.GeneratedProgramme
import com.gymapp.android.domain.programming.ProgrammeEngine

/**
 * Deterministic on-device programme generator. Ported rule-for-rule from the
 * iOS `PlanGenerator` (algorithm version 2) so both platforms produce the same
 * plan for the same profile, preferences and bundled catalog order.
 */
object PlanGenerator {
    const val ALGORITHM_VERSION = ProgrammeEngine.ALGORITHM_VERSION

    private data class DayMeta(val title: String, val focus: List<MuscleGroup>)

    private val restNotes = listOf(
        "A planned rest day is part of the programme. Walk, stretch gently, or simply recover.",
        "Recovery day — prioritize sleep, food, and easy movement. Training adapts when you rest.",
        "Keep today light. Your next session will be better for it.",
        "Rest is productive. A short walk and some easy mobility is plenty.",
    )

    fun templateSequence(trainingDays: Int): List<PlanKind> = when {
        trainingDays <= 1 -> listOf(PlanKind.FULL)
        trainingDays == 2 -> listOf(PlanKind.FULL, PlanKind.FULL)
        trainingDays == 3 -> listOf(PlanKind.FULL, PlanKind.FULL, PlanKind.FULL)
        trainingDays == 4 -> listOf(PlanKind.UPPER, PlanKind.LOWER, PlanKind.UPPER, PlanKind.LOWER)
        trainingDays == 5 -> listOf(PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS, PlanKind.UPPER, PlanKind.FULL)
        trainingDays == 6 -> listOf(
            PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS, PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS,
        )
        else -> listOf(
            PlanKind.PUSH, PlanKind.PULL, PlanKind.LEGS, PlanKind.UPPER,
            PlanKind.LOWER, PlanKind.FULL, PlanKind.MOBILITY,
        )
    }

    fun evenlySpacedWeekdays(count: Int): List<Int> {
        if (count <= 0) return emptyList()
        val gap = 7.0 / count
        val picks = (0 until count).map { index ->
            Math.round(1 + index * gap).toInt().coerceIn(1, 7)
        }
        return picks.distinct().take(count)
    }

    fun normaliseWeekdays(selected: List<Int>, count: Int): List<Int> {
        val valid = selected.filter { it in 1..7 }.distinct().sorted()
        if (valid.size >= count) return valid.take(count)
        val merged = (valid + evenlySpacedWeekdays(count)).toSortedSet()
        return merged.take(count)
    }

    fun exerciseCount(minutes: Int): Int = when {
        minutes <= 20 -> 3
        minutes <= 30 -> 4
        minutes <= 45 -> 5
        minutes <= 60 -> 6
        else -> 7
    }

    fun allowedDifficulties(experience: Experience): List<Difficulty> = when (experience) {
        Experience.BEGINNER -> listOf(Difficulty.BEGINNER)
        Experience.INTERMEDIATE -> listOf(Difficulty.BEGINNER, Difficulty.INTERMEDIATE)
        Experience.ADVANCED -> listOf(Difficulty.BEGINNER, Difficulty.INTERMEDIATE, Difficulty.ADVANCED)
    }

    fun equipmentAvailable(exercise: Exercise, equipment: List<Equipment>): Boolean =
        com.gymapp.android.domain.programming.ExerciseSelectionEngine.isAvailable(exercise, equipment)

    data class RepRange(val min: Int, val max: Int, val rest: Int)

    fun repRange(goal: Goal, experience: Experience): RepRange = when (goal) {
        Goal.STRENGTH -> if (experience == Experience.BEGINNER) RepRange(8, 10, 90) else RepRange(5, 8, 120)
        Goal.MUSCLE -> RepRange(8, 12, 90)
        Goal.ENDURANCE -> RepRange(12, 15, 60)
        Goal.ATHLETIC -> if (experience == Experience.BEGINNER) RepRange(8, 12, 75) else RepRange(6, 10, 75)
        Goal.MOBILITY -> RepRange(8, 12, 45)
        Goal.CONSISTENCY -> RepRange(8, 12, 75)
        Goal.GENERAL -> RepRange(8, 12, 90)
    }

    fun setCount(experience: Experience, index: Int): Int {
        val base = if (experience == Experience.BEGINNER) 2 else 3
        return if (index == 0) base + if (experience == Experience.ADVANCED) 1 else 0 else base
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

    fun generateLocalPlan(
        userId: String,
        profile: Profile,
        preferences: Preferences,
        catalog: List<Exercise> = ExerciseCatalog.all,
        sessions: List<WorkoutSession> = emptyList(),
    ): WorkoutPlan? = generateProgramme(userId, profile, preferences, catalog, sessions)?.plan

    /**
     * Full engine output: validated plan, split choice, weekly volume and the
     * multi-week progression block. A programme that fails validation is never
     * returned to the caller.
     */
    fun generateProgramme(
        userId: String,
        profile: Profile,
        preferences: Preferences,
        catalog: List<Exercise> = ExerciseCatalog.all,
        sessions: List<WorkoutSession> = emptyList(),
        now: Long = System.currentTimeMillis(),
    ): GeneratedProgramme? {
        val programme = ProgrammeEngine.build(userId, profile, preferences, catalog, sessions, now) ?: return null
        return if (programme.errors.isEmpty()) programme else null
    }

    private fun clamp(value: Int?, minimum: Int, maximum: Int, fallback: Int): Int =
        (value ?: fallback).coerceIn(minimum, maximum)

    fun planFromAIPayload(
        payload: AIPlanPayload,
        userId: String,
        profile: Profile,
        preferences: Preferences,
        catalog: List<Exercise> = ExerciseCatalog.all,
    ): WorkoutPlan? {
        if (payload.days.isEmpty()) return null
        val planId = IDs.uuid()
        val byWeekday = payload.days.associateBy { it.weekday.coerceIn(1, 7) }
        val validFocus = MuscleGroup.entries.toSet()
        val days = mutableListOf<WorkoutDay>()

        for (weekday in 1..7) {
            val dayId = IDs.uuid()
            val raw = byWeekday[weekday]
            if (raw == null || raw.isRestDay == true) {
                val note = raw?.restNote?.trim()?.takeIf { it.isNotEmpty() }
                days.add(
                    WorkoutDay(
                        id = dayId, planId = planId, dayIndex = weekday - 1, weekday = weekday,
                        title = "Recovery", focus = emptyList(), estimatedMinutes = 0,
                        warmup = emptyList(), cooldown = emptyList(), isRestDay = true,
                        restNote = note ?: restNotes[weekday % restNotes.size], exercises = emptyList(),
                    ),
                )
                continue
            }

            val exercises = mutableListOf<WorkoutExercise>()
            for (item in raw.exercises.orEmpty()) {
                val libraryExercise = catalog.firstOrNull { it.id == item.exerciseId }
                    ?: ExerciseCatalog.exercise(item.exerciseId)
                    ?: continue
                val notes = item.notes?.let { if (it.length > 240) it.take(240) else it }
                exercises.add(
                    WorkoutExercise(
                        id = IDs.uuid(),
                        dayId = dayId,
                        exerciseId = libraryExercise.id,
                        position = exercises.size,
                        sets = clamp(item.sets, 1, 5, 3),
                        repsMin = clamp(item.repsMin, 3, 30, 8),
                        repsMax = clamp(item.repsMax, 3, 40, 12),
                        restSeconds = clamp(item.restSeconds, 15, 300, 90),
                        notes = notes,
                    ),
                )
            }

            if (exercises.isEmpty()) {
                days.add(
                    WorkoutDay(
                        id = dayId, planId = planId, dayIndex = weekday - 1, weekday = weekday,
                        title = "Recovery", focus = emptyList(), estimatedMinutes = 0,
                        warmup = emptyList(), cooldown = emptyList(), isRestDay = true,
                        restNote = "Recovery day. The AI plan did not include a safe session here.",
                        exercises = emptyList(),
                    ),
                )
                continue
            }

            val title = raw.title?.trim()?.takeIf { it.isNotEmpty() }
            val focus = raw.focus.orEmpty()
                .mapNotNull { rawValue -> MuscleGroup.entries.firstOrNull { it.name.lowercase().replace('_', '-') == rawValue || serialName(it) == rawValue } }
                .filter { validFocus.contains(it) }
                .take(5)
            days.add(
                WorkoutDay(
                    id = dayId, planId = planId, dayIndex = weekday - 1, weekday = weekday,
                    title = (title ?: "Training day").take(60),
                    focus = focus,
                    estimatedMinutes = clamp(raw.estimatedMinutes, 10, 120, preferences.sessionMinutes),
                    warmup = (raw.warmup ?: warmup(PlanKind.FULL)).take(5),
                    cooldown = (raw.cooldown ?: cooldown(PlanKind.FULL)).take(5),
                    isRestDay = false, restNote = null, exercises = exercises,
                ),
            )
        }

        val trainingDays = days.count { !it.isRestDay }
        if (trainingDays == 0) return null

        val trimmedName = payload.name?.trim()
        val name = if (!trimmedName.isNullOrEmpty()) trimmedName.take(60)
        else "${if (profile.experience == Experience.BEGINNER) "Foundation" else "Momentum"} · $trainingDays days"

        val createdAt = StoredTimestamp.now()
        return WorkoutPlan(
            id = planId, userId = userId, name = name,
            goal = profile.goals.firstOrNull() ?: Goal.GENERAL,
            experience = profile.experience, daysPerWeek = trainingDays,
            sessionMinutes = preferences.sessionMinutes, equipment = preferences.equipment,
            source = PlanSource.AI, createdAt = createdAt, days = days,
            algorithmVersion = ALGORITHM_VERSION, generatedAt = createdAt, status = PlanStatus.ACTIVE,
        )
    }

    private fun serialName(group: MuscleGroup): String = group.name.lowercase().replace('_', '-')

    fun planForDate(plan: WorkoutPlan, epochMillis: Long): WorkoutDay? {
        val weekday = FormaDate.isoWeekday(epochMillis)
        return plan.days.firstOrNull { it.weekday == weekday }
    }

    fun nextTrainingDay(plan: WorkoutPlan, from: Long): WorkoutDay? {
        val todayIndex = FormaDate.isoWeekday(from) - 1
        for (offset in 1..7) {
            val index = ((todayIndex + offset) % 7 + 7) % 7
            val day = plan.days.getOrNull(index) ?: continue
            if (!day.isRestDay) return day
        }
        return null
    }

    fun exerciseName(id: String): String = ExerciseCatalog.name(id)
}
