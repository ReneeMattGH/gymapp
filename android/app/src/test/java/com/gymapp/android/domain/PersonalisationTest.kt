package com.gymapp.android.domain

import com.gymapp.android.domain.programming.ProgrammeEngine
import com.gymapp.android.domain.programming.ProgrammeGroups
import com.gymapp.android.domain.programming.ProgressionAdvisor
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/**
 * Runs the real engine over the shared synthetic profiles and compares with the
 * golden output produced by the Swift engine, line for line.
 */
class PersonalisationTest {
    private fun shared(name: String): File =
        generateSequence(File(".").absoluteFile) { it.parentFile }
            .map { File(it, "shared/$name") }
            .first { it.exists() }

    private val catalog: List<Exercise> by lazy {
        val file = generateSequence(File(".").absoluteFile) { it.parentFile }
            .map { File(it, "android/app/src/main/assets/exercises.json") }
            .first { it.exists() }
        Json { ignoreUnknownKeys = true }.decodeFromString(file.readText())
    }

    private fun JsonObject.strings(key: String) = getValue(key).jsonArray.map { it.jsonPrimitive.content }

    private inline fun <reified T> decode(value: String): T = Json.decodeFromString("\"$value\"")

    private fun render(person: JsonObject, now: Long): List<String> {
        val key = person.getValue("key").jsonPrimitive.content
        val profile = Profile(
            id = "fixture-$key",
            name = key,
            age = person.getValue("age").jsonPrimitive.int,
            experience = decode(person.getValue("experience").jsonPrimitive.content),
            environment = TrainingEnvironment.GYM,
            goals = person.strings("goals").map { decode<Goal>(it) },
            secondaryGoals = person.strings("secondaryGoals").map { decode<Goal>(it) },
            limitations = (person["limitations"] as? JsonPrimitive)?.contentOrNull,
            onboardingCompleted = true,
            createdAt = now,
        )
        val preferences = Preferences(
            userId = profile.id,
            workoutDays = person.getValue("weekdays").jsonArray.map { it.jsonPrimitive.int },
            sessionMinutes = person.getValue("minutes").jsonPrimitive.int,
            equipment = person.strings("equipment").map { decode<Equipment>(it) },
            avoidExercises = person.strings("avoid"),
            priorityMuscles = person.strings("priority").map { decode<MuscleGroup>(it) },
            returningSince = (person["returningDaysAgo"] as? JsonPrimitive)?.contentOrNull
                ?.let { now - it.toLong() * 86_400_000L },
        )
        val sessions = person.getValue("history").jsonArray.mapIndexed { index, element ->
            val past = element.jsonObject
            val start = now - past.getValue("daysAgo").jsonPrimitive.int * 86_400_000L
            val sets = past.getValue("sets").jsonArray.flatMap { raw ->
                val entry = raw.jsonObject
                val exercise = entry.getValue("exercise").jsonPrimitive.content
                (1..entry.getValue("count").jsonPrimitive.int).map { number ->
                    CompletedSet(
                        id = "s$index-$exercise-$number",
                        sessionId = "s$index",
                        exerciseId = exercise,
                        setNumber = number,
                        reps = entry.getValue("reps").jsonPrimitive.int,
                        weightKg = entry.getValue("kg").jsonPrimitive.double,
                        completedAt = start,
                    )
                }
            }
            WorkoutSession(
                id = "s$index", userId = profile.id, title = "Past", startedAt = start,
                endedAt = start + 3_600_000, durationSeconds = 3600, status = SessionStatus.COMPLETED, sets = sets,
            )
        }
        val built = ProgrammeEngine.build(profile.id, profile, preferences, catalog, sessions, now)
            ?: return listOf("NO PROGRAMME")
        val lines = mutableListOf("split ${built.split.identifier}")
        for (day in built.plan.days.filter { !it.isRestDay }) {
            lines.add("day ${day.weekday} ${day.title} | ${day.estimatedMinutes} min")
            for (item in day.exercises) {
                val rir = item.notes?.substringAfter("Target ", "")?.take(1)?.ifEmpty { "-" } ?: "-"
                lines.add("  ${item.exerciseId} ${item.sets}x${item.repsMin}-${item.repsMax} rest ${item.restSeconds} rir $rir")
            }
        }
        built.issues.map { "${it.severity.name.lowercase()} ${it.message}" }.sorted().forEach { lines.add("issue $it") }
        return lines
    }

    private val now = 1_800_000_000_000L

    private fun session(daysAgo: Int, reps: Int, sets: Int): WorkoutSession {
        val start = now - daysAgo * 86_400_000L
        return WorkoutSession(
            id = "p$daysAgo", userId = "u", title = "Past", startedAt = start, endedAt = start + 1,
            durationSeconds = 1, status = SessionStatus.COMPLETED,
            sets = (1..sets).map {
                CompletedSet(id = "p$daysAgo-$it", sessionId = "p$daysAgo", exerciseId = "leg-press",
                    setNumber = it, reps = reps, weightKg = 100.0, completedAt = start)
            },
        )
    }

    private fun advise(vararg sessions: WorkoutSession) =
        ProgressionAdvisor.advice("leg-press", 3, 8, 12, sessions.toList(), 2.5, now)

    @Test
    fun `load only rises when every set reaches the top of the range`() {
        assertEquals(ProgressionAdvisor.Advice(ProgressionAdvisor.Kind.INCREASE, 102.5), advise(session(2, 12, 3)))
        assertEquals(ProgressionAdvisor.Advice(ProgressionAdvisor.Kind.ADD_REPS, 100.0), advise(session(2, 12, 2)))
        assertEquals(ProgressionAdvisor.Advice(ProgressionAdvisor.Kind.HOLD, 100.0), advise(session(2, 6, 3)))
        assertEquals(ProgressionAdvisor.Advice(ProgressionAdvisor.Kind.RETURNING, 90.0), advise(session(40, 12, 3)))
        assertEquals(null, advise())
    }

    private fun build(
        experience: Experience, goal: Goal, days: List<Int>,
        priority: List<MuscleGroup> = emptyList(), returningSince: Long? = null,
    ) = ProgrammeEngine.build(
        "u",
        Profile(
            id = "u", name = "u", age = 30, experience = experience, environment = TrainingEnvironment.GYM,
            goals = listOf(goal), onboardingCompleted = true, createdAt = now,
        ),
        Preferences(
            userId = "u", workoutDays = days, sessionMinutes = 60, equipment = Equipment.entries.toList(),
            priorityMuscles = priority, returningSince = returningSince,
        ),
        catalog, emptyList(), now,
    )

    @Test
    fun `no priority pair breaks a programme`() {
        val groups = ProgrammeGroups.training
        val failures = mutableListOf<String>()
        for (experience in Experience.entries) {
            for (goal in listOf(Goal.MUSCLE, Goal.STRENGTH, Goal.GENERAL, Goal.ENDURANCE)) {
                for (days in listOf(listOf(1, 3, 5), listOf(1, 2, 4, 5), listOf(1, 2, 3, 4, 5, 6))) {
                    groups.forEachIndexed { i, first ->
                        groups.drop(i + 1).forEach { second ->
                            val built = build(experience, goal, days, listOf(first, second))
                            if (built == null || built.errors.isNotEmpty()) {
                                failures.add("$experience $goal ${days.size}d $first+$second")
                            }
                        }
                    }
                }
            }
        }
        assertEquals(emptyList<String>(), failures)
    }

    @Test
    fun `a declared return lasts four weeks`() {
        fun sets(daysAgo: Int?) = build(
            Experience.ADVANCED, Goal.MUSCLE, listOf(1, 3, 5),
            returningSince = daysAgo?.let { now - it * 86_400_000L },
        )!!.plan.days.flatMap { it.exercises }.maxOf { it.sets }
        assertEquals(3, sets(1))
        assertEquals(3, sets(27))
        assertEquals(sets(null), sets(29))
        assert(sets(null) > 3)
    }

    @Test
    fun `programmes match the golden output shared with iOS`() {
        val fixtures = Json.parseToJsonElement(shared("personalisation-profiles.json").readText()).jsonObject
        val golden = Json.parseToJsonElement(shared("personalisation-golden.json").readText()).jsonObject
        val now = fixtures.getValue("now").jsonPrimitive.double.toLong() * 1000
        val people = fixtures.getValue("profiles").jsonArray.map { it.jsonObject }
        assertEquals(golden.size, people.size)
        for (person in people) {
            val key = person.getValue("key").jsonPrimitive.content
            val expected = golden.getValue(key).jsonArray.map { it.jsonPrimitive.content }
            assertEquals("Profile $key", expected.joinToString("\n"), render(person, now).joinToString("\n"))
        }
    }
}
