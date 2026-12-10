package com.gymapp.android.domain

import com.gymapp.android.domain.programming.ExerciseSelectionEngine
import com.gymapp.android.domain.programming.ExerciseShape
import com.gymapp.android.domain.programming.PrescriptionRules
import com.gymapp.android.domain.programming.ProgrammeEngine
import com.gymapp.android.domain.programming.ProgrammeValidator
import com.gymapp.android.domain.programming.ProgressionPlanner
import com.gymapp.android.domain.programming.TrainingHistoryAnalyzer
import com.gymapp.android.domain.programming.VolumeModel
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.ZoneId

/** Scenario tests for the programming engine. Mirrors the iOS ProgrammeEngineTests. */
class ProgrammeEngineTest {
    @Before
    fun loadBundledCatalog() {
        if (ExerciseCatalog.all.isNotEmpty()) return
        val file = listOf(
            File("src/main/assets/exercises.json"),
            File("app/src/main/assets/exercises.json"),
        ).firstOrNull { it.exists() } ?: return
        ExerciseCatalog.initialize(com.gymapp.android.data.ExerciseCatalogLoader.parse(file.readText()))
    }

    private fun profile(
        experience: Experience = Experience.BEGINNER,
        goals: List<Goal> = listOf(Goal.GENERAL),
        secondary: List<Goal>? = null,
        age: Int? = 30,
        limitations: String? = null,
    ) = Profile(
        id = "user-1",
        name = "Test",
        age = age,
        experience = experience,
        environment = TrainingEnvironment.GYM,
        goals = goals,
        secondaryGoals = secondary,
        limitations = limitations,
        onboardingCompleted = true,
        createdAt = 0L,
    )

    private fun preferences(
        days: List<Int> = listOf(1, 3, 5),
        minutes: Int = 45,
        equipment: List<Equipment> = listOf(Equipment.BODYWEIGHT, Equipment.DUMBBELLS, Equipment.BENCH),
        avoid: List<String> = emptyList(),
    ) = Preferences(
        userId = "user-1",
        workoutDays = days,
        sessionMinutes = minutes,
        equipment = equipment,
        avoidExercises = avoid,
    )

    private val fullGym = Equipment.entries.toList()

    private fun build(
        profile: Profile,
        preferences: Preferences,
        catalog: List<Exercise> = ExerciseCatalog.all,
        sessions: List<WorkoutSession> = emptyList(),
        now: Long = 1_797_000_000_000L,
    ) = ProgrammeEngine.build(profile.id, profile, preferences, catalog, sessions, now)

    // MARK: Fixtures

    @Serializable
    private data class FixtureScenario(
        val name: String,
        val experience: String,
        val goals: List<String>,
        val weekdays: List<Int>,
        val minutes: Int,
        val equipment: List<String>,
        val expectedSplit: String,
        val expectedDayKinds: List<String>,
    )

    @Serializable
    private data class FixtureFile(val algorithmVersion: Int, val scenarios: List<FixtureScenario>)

    private fun fixtureFile(): File {
        val candidates = listOf(
            File("../../shared/programming-parity.json"),
            File("../shared/programming-parity.json"),
            File("shared/programming-parity.json"),
        )
        return candidates.firstOrNull { it.exists() }
            ?: error("shared/programming-parity.json not found from ${File(".").absolutePath}")
    }

    @Test
    fun `shared parity fixtures produce the same structure on both platforms`() {
        val fixtures = Json { ignoreUnknownKeys = true }
            .decodeFromString(FixtureFile.serializer(), fixtureFile().readText())
        assertEquals(ProgrammeEngine.ALGORITHM_VERSION, fixtures.algorithmVersion)
        assertTrue(fixtures.scenarios.isNotEmpty())

        for (scenario in fixtures.scenarios) {
            val prefs = preferences(
                days = scenario.weekdays,
                minutes = scenario.minutes,
                equipment = scenario.equipment.mapNotNull { raw -> equipmentFrom(raw) },
            )
            val userProfile = profile(
                experience = experienceFrom(scenario.experience),
                goals = scenario.goals.mapNotNull { raw -> goalFrom(raw) },
            )
            val programme = build(userProfile, prefs)
            assertNotNull("${scenario.name}: no programme", programme)
            programme!!
            assertTrue("${scenario.name}: ${programme.errors.map { it.message }}", programme.errors.isEmpty())
            assertEquals(scenario.name, scenario.expectedSplit, programme.split.identifier)
            assertEquals(scenario.name, scenario.expectedDayKinds, programme.split.dayKinds.map { serial(it) })
            assertEquals(scenario.name, scenario.weekdays.sorted(), programme.plan.trainingDays.mapNotNull { it.weekday })
        }
    }

    private fun equipmentFrom(raw: String): Equipment? = when (raw) {
        "bodyweight" -> Equipment.BODYWEIGHT
        "dumbbells" -> Equipment.DUMBBELLS
        "barbell" -> Equipment.BARBELL
        "kettlebell" -> Equipment.KETTLEBELL
        "resistance-band" -> Equipment.RESISTANCE_BAND
        "cable" -> Equipment.CABLE
        "machine" -> Equipment.MACHINE
        "bench" -> Equipment.BENCH
        "pull-up-bar" -> Equipment.PULL_UP_BAR
        "jump-rope" -> Equipment.JUMP_ROPE
        else -> null
    }

    private fun experienceFrom(raw: String): Experience = when (raw) {
        "intermediate" -> Experience.INTERMEDIATE
        "advanced" -> Experience.ADVANCED
        else -> Experience.BEGINNER
    }

    private fun goalFrom(raw: String): Goal? = when (raw) {
        "muscle-development" -> Goal.MUSCLE
        "athletic-conditioning" -> Goal.ATHLETIC
        "strength" -> Goal.STRENGTH
        "endurance" -> Goal.ENDURANCE
        "mobility" -> Goal.MOBILITY
        "general" -> Goal.GENERAL
        "consistency" -> Goal.CONSISTENCY
        else -> null
    }

    private fun serial(value: Any): String {
        val name = when (value) {
            is PlanKind -> value.name
            else -> value.toString()
        }
        return name.lowercase().replace('_', '-')
    }

    // MARK: Split selection

    @Test
    fun `split follows availability and experience`() {
        fun splitId(days: List<Int>, experience: Experience) =
            build(profile(experience = experience), preferences(days = days))?.split?.identifier

        assertEquals("full-body-2", splitId(listOf(1, 4), Experience.BEGINNER))
        assertEquals("full-body-3", splitId(listOf(1, 3, 5), Experience.BEGINNER))
        assertEquals("upper-lower-4", splitId(listOf(1, 2, 4, 5), Experience.INTERMEDIATE))
        assertEquals("upper-lower-full-5", splitId(listOf(1, 2, 4, 5, 6), Experience.ADVANCED))
        assertEquals("upper-lower-6", splitId(listOf(1, 2, 3, 4, 5, 6), Experience.BEGINNER))
        assertEquals("push-pull-legs-6", splitId(listOf(1, 2, 3, 4, 5, 6), Experience.ADVANCED))
        assertEquals("push-pull-legs-7", splitId((1..7).toList(), Experience.ADVANCED))
    }

    @Test
    fun `selected weekdays are never invented or dropped`() {
        val days = listOf(3, 6, 7)
        val programme = build(profile(), preferences(days = days))!!
        assertEquals(days, programme.plan.trainingDays.mapNotNull { it.weekday })
        assertEquals(4, programme.plan.days.count { it.isRestDay })
        assertEquals(3, programme.plan.daysPerWeek)
    }

    // MARK: Exercises

    @Test
    fun `beginners never receive advanced or unavailable exercises`() {
        val prefs = preferences(minutes = 60, equipment = listOf(Equipment.BODYWEIGHT, Equipment.DUMBBELLS))
        val programme = build(profile(), prefs)!!
        for (day in programme.plan.trainingDays) {
            for (item in day.exercises) {
                val exercise = ExerciseCatalog.all.first { it.id == item.exerciseId }
                assertEquals(Difficulty.BEGINNER, exercise.difficulty)
                assertTrue(PlanGenerator.equipmentAvailable(exercise, prefs.equipment))
            }
        }
    }

    @Test
    fun `avoid list is never scheduled`() {
        val prefs = preferences(avoid = listOf("push-up", "bodyweight-squat", "plank"))
        val programme = build(profile(), prefs)!!
        val scheduled = programme.plan.trainingDays.flatMap { day -> day.exercises.map { it.exerciseId } }.toSet()
        assertTrue(scheduled.intersect(prefs.avoidExercises.toSet()).isEmpty())
    }

    @Test
    fun `exercise selection is deterministic and catalog order independent`() {
        val prefs = preferences(days = listOf(1, 2, 4, 5), minutes = 60, equipment = fullGym)
        val user = profile(experience = Experience.INTERMEDIATE, goals = listOf(Goal.MUSCLE))
        val first = build(user, prefs)!!
        val second = build(user, prefs, catalog = ExerciseCatalog.all.reversed())!!
        assertEquals(
            first.plan.trainingDays.map { day -> day.exercises.map { it.exerciseId } },
            second.plan.trainingDays.map { day -> day.exercises.map { it.exerciseId } },
        )
    }

    @Test
    fun `compounds come before isolation work`() {
        val prefs = preferences(days = listOf(1, 2, 4, 5), minutes = 60, equipment = fullGym)
        val programme = build(profile(experience = Experience.ADVANCED, goals = listOf(Goal.MUSCLE)), prefs)!!
        for (day in programme.plan.trainingDays) {
            var sawIsolation = false
            for (item in day.exercises) {
                val exercise = ExerciseCatalog.all.first { it.id == item.exerciseId }
                if (ExerciseShape.isCompound(exercise)) {
                    assertFalse("${day.title} puts a compound after isolation work", sawIsolation)
                } else {
                    sawIsolation = true
                }
            }
        }
    }

    // MARK: Prescription, volume, progression

    @Test
    fun `prescriptions differ by goal and role`() {
        fun prescription(goal: Goal, role: com.gymapp.android.domain.programming.SlotRole) =
            PrescriptionRules.prescription(role, MuscleGroup.CHEST, goal, Experience.INTERMEDIATE)

        val strength = prescription(Goal.STRENGTH, com.gymapp.android.domain.programming.SlotRole.PRIMARY_COMPOUND)
        val muscle = prescription(Goal.MUSCLE, com.gymapp.android.domain.programming.SlotRole.PRIMARY_COMPOUND)
        val isolation = prescription(Goal.MUSCLE, com.gymapp.android.domain.programming.SlotRole.ISOLATION)
        val endurance = prescription(Goal.ENDURANCE, com.gymapp.android.domain.programming.SlotRole.PRIMARY_COMPOUND)

        assertTrue(strength.repsMax < muscle.repsMax)
        assertTrue(strength.restSeconds > isolation.restSeconds)
        assertTrue(muscle.sets >= isolation.sets)
        assertTrue(endurance.repsMax > muscle.repsMax)
        assertTrue(strength.rir < endurance.rir)
    }

    @Test
    fun `every session fits the selected duration`() {
        for (minutes in listOf(20, 30, 45, 60, 90)) {
            val prefs = preferences(days = listOf(1, 2, 4, 5), minutes = minutes, equipment = fullGym)
            val programme = build(profile(experience = Experience.INTERMEDIATE), prefs)
            assertNotNull("no programme for $minutes minutes", programme)
            for (day in programme!!.plan.trainingDays) {
                assertTrue(
                    "${minutes}-minute session estimated ${day.estimatedMinutes}",
                    day.estimatedMinutes <= minutes + 15 && day.estimatedMinutes >= 10,
                )
                assertTrue(day.exercises.size >= 2)
            }
        }
    }

    @Test
    fun `weekly volume covers the main muscle groups`() {
        val prefs = preferences(minutes = 60, equipment = fullGym)
        val programme = build(profile(experience = Experience.INTERMEDIATE, goals = listOf(Goal.MUSCLE)), prefs)!!
        for (group in listOf(MuscleGroup.CHEST, MuscleGroup.BACK, MuscleGroup.QUADS, MuscleGroup.HAMSTRINGS)) {
            val entry = programme.volume.byGroup[group]
            assertNotNull("$group missing from the volume report", entry)
            assertTrue("$group gets no weekly work", (entry?.total ?: 0.0) > 0)
        }
        assertTrue(programme.plan.trainingDays.all { it.exercises.isNotEmpty() })
    }

    @Test
    fun `secondary muscles receive fractional volume only`() {
        val pushUp = Exercise(
            id = "push-up", name = "Push-up", category = ExerciseCategory.STRENGTH,
            primaryMuscles = listOf(Muscle.MIDDLE_CHEST), secondaryMuscles = listOf(Muscle.TRICEPS),
            equipment = listOf(Equipment.BODYWEIGHT), difficulty = Difficulty.BEGINNER,
        )
        val day = WorkoutDay(
            id = "day-1", planId = "plan", dayIndex = 0, weekday = 1, title = "Full body",
            focus = listOf(MuscleGroup.CHEST), estimatedMinutes = 30, warmup = emptyList(),
            cooldown = emptyList(), isRestDay = false,
            exercises = listOf(
                WorkoutExercise("item", "day-1", pushUp.id, 0, 4, 8, 12, 90),
            ),
        )
        val report = VolumeModel.weeklyReport(
            listOf(day),
            listOf(pushUp),
            com.gymapp.android.domain.programming.TrainingProfileSummary.make(profile(), preferences()),
        )
        assertEquals(4.0, report.byGroup[MuscleGroup.CHEST]!!.direct, 0.001)
        assertEquals(2.0, report.byGroup[MuscleGroup.ARMS]!!.indirect, 0.001)
        assertEquals(0.0, report.byGroup[MuscleGroup.ARMS]!!.direct, 0.001)
    }

    @Test
    fun `progression block follows safe deload rules`() {
        val beginner = ProgressionPlanner.block(Goal.GENERAL, Experience.BEGINNER)
        assertEquals(8, beginner.weeks)
        assertNull(beginner.deloadWeek)
        assertEquals(8, beginner.weekPlans.size)

        val advanced = ProgressionPlanner.block(Goal.STRENGTH, Experience.ADVANCED)
        assertEquals(12, advanced.weeks)
        assertEquals(12, advanced.deloadWeek)
        assertEquals(-1, advanced.weekPlans.last().setAdjustment)
        assertTrue(beginner.weekPlans.all { it.repAdjustment in 0..2 })
    }

    // MARK: Adaptation

    @Test
    fun `missed sessions are not stacked`() {
        val programme = build(profile(), preferences(days = listOf(1, 2, 4)))!!
        val thursday = LocalDate.of(2026, 12, 10).atTime(12, 0)
            .atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val adaptation = TrainingHistoryAnalyzer.adaptation(emptyList(), programme.plan, profile(), thursday)
        assertTrue(adaptation.signals.missedThisWeek >= 2)
        assertTrue(adaptation.recommendations.any { it.kind == com.gymapp.android.domain.programming.TrainingRecommendation.Kind.SKIP_MISSED })
    }

    @Test
    fun `empty history produces no invented signals`() {
        val signals = TrainingHistoryAnalyzer.signals(emptyList(), null, profile(), 1_797_000_000_000L)
        assertEquals(com.gymapp.android.domain.programming.TrainingSignals.EMPTY, signals)
        val adaptation = TrainingHistoryAnalyzer.adaptation(emptyList(), null, profile(), 1_797_000_000_000L)
        assertTrue(adaptation.recommendations.isEmpty())
    }

    // MARK: Validation

    @Test
    fun `validator rejects consecutive heavy training of the same muscle`() {
        val pushUp = Exercise(
            id = "push-up", name = "Push-up", category = ExerciseCategory.STRENGTH,
            primaryMuscles = listOf(Muscle.MIDDLE_CHEST), secondaryMuscles = listOf(Muscle.TRICEPS),
            equipment = listOf(Equipment.BODYWEIGHT), difficulty = Difficulty.BEGINNER,
        )
        val item = WorkoutExercise("item", "day", pushUp.id, 0, 4, 8, 12, 90)
        val item2 = WorkoutExercise("item2", "day", pushUp.id, 1, 4, 8, 12, 90)
        val days = (1..7).map { weekday ->
            val training = weekday in listOf(1, 2)
            WorkoutDay(
                id = "day-$weekday", planId = "plan-1", dayIndex = weekday - 1, weekday = weekday,
                title = if (training) "Training" else "Rest", focus = emptyList(),
                estimatedMinutes = if (training) 45 else 0, warmup = emptyList(), cooldown = emptyList(),
                isRestDay = !training, restNote = if (training) null else "Rest",
                exercises = if (training) listOf(item, item2) else emptyList(),
            )
        }
        val plan = WorkoutPlan(
            id = "plan-1", userId = "user-1", name = "Test", goal = Goal.GENERAL,
            experience = Experience.BEGINNER, daysPerWeek = 2, sessionMinutes = 45,
            equipment = listOf(Equipment.BODYWEIGHT), source = PlanSource.ON_DEVICE,
            createdAt = 0L, days = days,
        )
        val issues = ProgrammeValidator.issues(plan, profile(), preferences(days = listOf(1, 2)), listOf(pushUp))
        assertTrue(issues.any { it.message.contains("consecutive days") })
    }

    @Test
    fun `engine never emits an invalid plan for realistic profiles`() {
        val goals = listOf(Goal.GENERAL, Goal.MUSCLE, Goal.STRENGTH, Goal.ENDURANCE, Goal.ATHLETIC, Goal.MOBILITY)
        val levels = Experience.entries.toList()
        val equipmentSets = listOf(
            listOf(Equipment.BODYWEIGHT),
            listOf(Equipment.BODYWEIGHT, Equipment.DUMBBELLS, Equipment.BENCH),
            listOf(Equipment.BODYWEIGHT, Equipment.DUMBBELLS, Equipment.RESISTANCE_BAND),
            fullGym,
        )
        val patterns = listOf(
            listOf(1, 4), listOf(1, 3, 5), listOf(1, 2, 4),
            listOf(1, 2, 4, 5), listOf(1, 2, 4, 5, 6), listOf(1, 2, 3, 4, 5, 6), listOf(6, 7),
        )
        val failures = mutableListOf<String>()
        for (goal in goals) {
            for (level in levels) {
                for (equipment in equipmentSets) {
                    for (days in patterns) {
                        val programme = build(profile(experience = level, goals = listOf(goal)), preferences(days = days, equipment = equipment))
                        if (programme == null) {
                            failures.add("$goal-$level-${days.size}d no plan")
                        } else if (programme.errors.isNotEmpty()) {
                            failures.add("$goal-$level-${days.size}d: ${programme.errors.map { it.message }}")
                        }
                    }
                }
            }
        }
        assertTrue(failures.take(8).toString(), failures.isEmpty())
    }

    @Test
    fun `substitution keeps the training stimulus`() {
        val prefs = preferences(minutes = 60, equipment = fullGym)
        val programme = build(profile(experience = Experience.INTERMEDIATE, goals = listOf(Goal.MUSCLE)), prefs)!!
        val item = programme.plan.trainingDays[0].exercises[0]
        val original = ExerciseCatalog.all.first { it.id == item.exerciseId }
        val context = com.gymapp.android.domain.programming.SelectionContext(
            summary = com.gymapp.android.domain.programming.TrainingProfileSummary.make(profile(), prefs),
            profile = profile(),
            preferences = prefs,
            catalog = ExerciseCatalog.all,
        )
        val replacement = ExerciseSelectionEngine.substitute(original, context, setOf(original.id))
        assertNotNull(replacement)
        replacement!!
        assertTrue(replacement.primaryGroups.any { original.primaryGroups.contains(it) })
        assertEquals(
            ExerciseShape.patternFamily(replacement.movementPattern),
            ExerciseShape.patternFamily(original.movementPattern),
        )
    }
}
