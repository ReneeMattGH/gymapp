package com.gymapp.android.domain

import com.gymapp.android.core.FormaDate
import com.gymapp.android.core.Formatters
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

object TrainingStats {
    data class WeekCount(val start: LocalDate, val value: Int) {
        val label: String get() = start.format(DateTimeFormatter.ofPattern("d MMM", Locale.getDefault()))
    }

    data class DayCount(val start: LocalDate, val value: Int) {
        val label: String get() = start.format(DateTimeFormatter.ofPattern("EEEEE", Locale.getDefault()))
    }

    data class MonthCount(val start: YearMonth, val value: Int) {
        val label: String get() = start.format(DateTimeFormatter.ofPattern("MMM", Locale.getDefault()))
    }

    fun startOfWeek(date: LocalDate = LocalDate.now()): LocalDate = FormaDate.startOfWeek(date)

    fun completedSessions(sessions: List<WorkoutSession>): List<WorkoutSession> =
        sessions.filter { it.status == SessionStatus.COMPLETED && it.endedAt != null }

    fun sessionsOnDay(sessions: List<WorkoutSession>, date: LocalDate): List<WorkoutSession> =
        completedSessions(sessions).filter { FormaDate.date(it.startedAt) == date }

    fun activeDayKeys(sessions: List<WorkoutSession>): Set<LocalDate> =
        completedSessions(sessions).map { FormaDate.date(it.startedAt) }.toSet()

    fun currentWeekCount(sessions: List<WorkoutSession>, reference: LocalDate = LocalDate.now()): Int {
        val start = startOfWeek(reference)
        val end = start.plusDays(7)
        return completedSessions(sessions).count {
            val day = FormaDate.date(it.startedAt)
            !day.isBefore(start) && day.isBefore(end)
        }
    }

    fun lastWeeksCounts(
        sessions: List<WorkoutSession>,
        weeks: Int,
        reference: LocalDate = LocalDate.now(),
    ): List<WeekCount> {
        val currentStart = startOfWeek(reference)
        return (0 until weeks).map { index ->
            val start = currentStart.minusWeeks((weeks - 1 - index).toLong())
            val end = start.plusDays(7)
            val value = completedSessions(sessions).count {
                val day = FormaDate.date(it.startedAt)
                !day.isBefore(start) && day.isBefore(end)
            }
            WeekCount(start, value)
        }
    }

    /** What was actually logged on one calendar day. */
    data class DayActivity(
        val date: LocalDate,
        val workouts: Int = 0,
        val seconds: Int = 0,
        val sets: Int = 0,
        val reps: Int = 0,
        val volumeKg: Double = 0.0,
    ) {
        operator fun plus(other: DayActivity) = copy(
            workouts = workouts + other.workouts,
            seconds = seconds + other.seconds,
            sets = sets + other.sets,
            reps = reps + other.reps,
            volumeKg = volumeKg + other.volumeKg,
        )
    }

    /** Weight times reps over every set logged with a weight. */
    fun sessionVolume(session: WorkoutSession): Double = session.sets.sumOf { (it.weightKg ?: 0.0) * it.reps }

    /** One entry per day, oldest first, including days without training. */
    fun activity(sessions: List<WorkoutSession>, from: LocalDate, days: Int): List<DayActivity> {
        val byDay = completedSessions(sessions).groupBy { FormaDate.date(it.startedAt) }
        return (0 until days).map { offset ->
            val date = from.plusDays(offset.toLong())
            byDay[date].orEmpty().fold(DayActivity(date)) { total, session ->
                total + DayActivity(date, 1, session.durationSeconds, session.sets.size, sessionReps(session), sessionVolume(session))
            }
        }
    }

    fun weekActivity(sessions: List<WorkoutSession>, containing: LocalDate): List<DayActivity> =
        activity(sessions, startOfWeek(containing), 7)

    /**
     * This week so far minus the same number of days of last week, in seconds.
     * Null when last week had no training, because there is nothing to compare with.
     */
    fun secondsAheadOfLastWeek(sessions: List<WorkoutSession>, today: LocalDate): Int? {
        val start = startOfWeek(today)
        val elapsed = java.time.temporal.ChronoUnit.DAYS.between(start, today).toInt() + 1
        val lastWeek = activity(sessions, start.minusDays(7), 7)
        if (total(lastWeek).workouts == 0) return null
        return total(activity(sessions, start, elapsed)).seconds - total(lastWeek.take(elapsed)).seconds
    }

    fun total(days: List<DayActivity>): DayActivity = days.reduce { a, b -> a + b }

    data class MuscleSets(val group: MuscleGroup, val sets: Int)

    /** Logged working sets per primary muscle group for sessions started from [since] and before [until]. */
    fun muscleSets(sessions: List<WorkoutSession>, catalog: List<Exercise>, since: Long, until: Long = Long.MAX_VALUE): List<MuscleSets> {
        val byId = catalog.associateBy { it.id }
        return completedSessions(sessions)
            .filter { it.startedAt >= since && it.startedAt < until }
            .flatMap { it.sets }
            .filter { !it.isWarmupSet }
            .flatMap { byId[it.exerciseId]?.primaryGroups?.distinct().orEmpty() }
            .groupingBy { it }
            .eachCount()
            .map { MuscleSets(it.key, it.value) }
            .sortedWith(compareByDescending<MuscleSets> { it.sets }.thenBy { it.group.ordinal })
    }

    data class PersonalRecord(
        val exerciseId: String,
        val weightKg: Double,
        val reps: Int,
        val achievedAt: Long,
        /** Top weight of the latest session minus the one before it; null with one session. */
        val changeKg: Double?,
    )

    /** Heaviest logged set per exercise, most recently achieved first. */
    fun personalRecords(sessions: List<WorkoutSession>): List<PersonalRecord> {
        val perExercise = mutableMapOf<String, MutableList<CompletedSet>>()
        val tops = mutableMapOf<String, MutableList<Double>>()
        completedSessions(sessions).sortedBy { it.startedAt }.forEach { session ->
            session.sets
                .filter { !it.isWarmupSet && (it.weightKg ?: 0.0) > 0 && it.reps > 0 }
                .groupBy { it.exerciseId }
                .forEach { (id, sets) ->
                    perExercise.getOrPut(id) { mutableListOf() }.addAll(sets)
                    tops.getOrPut(id) { mutableListOf() }.add(sets.maxOf { it.weightKg!! })
                }
        }
        return perExercise.map { (id, sets) ->
            val best = sets.sortedWith(
                compareByDescending<CompletedSet> { it.weightKg!! }.thenByDescending { it.reps }.thenBy { it.completedAt },
            ).first()
            val history = tops.getValue(id)
            val change = if (history.size > 1) history.last() - history[history.size - 2] else null
            PersonalRecord(id, best.weightKg!!, best.reps, best.completedAt, change)
        }.sortedByDescending { it.achievedAt }
    }

    fun lastDaysCounts(
        sessions: List<WorkoutSession>,
        days: Int,
        reference: LocalDate = LocalDate.now(),
    ): List<DayCount> {
        return (0 until days).map { index ->
            val start = reference.minusDays((days - 1 - index).toLong())
            val value = completedSessions(sessions).count {
                FormaDate.date(it.startedAt) == start
            }
            DayCount(start, value)
        }
    }

    fun lastMonthsCounts(
        sessions: List<WorkoutSession>,
        months: Int,
        reference: LocalDate = LocalDate.now(),
    ): List<MonthCount> {
        val current = YearMonth.from(reference)
        return (0 until months).map { index ->
            val start = current.minusMonths((months - 1 - index).toLong())
            val value = completedSessions(sessions).count {
                YearMonth.from(FormaDate.date(it.startedAt)) == start
            }
            MonthCount(start, value)
        }
    }

    fun currentStreak(sessions: List<WorkoutSession>, reference: LocalDate = LocalDate.now()): Int {
        val days = activeDayKeys(sessions)
        var day = reference
        if (!days.contains(day)) {
            val yesterday = day.minusDays(1)
            if (!days.contains(yesterday)) return 0
            day = yesterday
        }
        var streak = 0
        while (days.contains(day)) {
            streak += 1
            day = day.minusDays(1)
        }
        return streak
    }

    fun totalReps(sets: List<CompletedSet>): Int = sets.sumOf { it.reps }

    fun sessionReps(session: WorkoutSession): Int = totalReps(session.sets)

    fun sessionSubtitle(session: WorkoutSession): String {
        val setCount = session.sets.size
        val setLabel = if (setCount == 1) "set" else "sets"
        return "${Formatters.shortDate(FormaDate.date(session.startedAt))} · " +
            "${Formatters.minutesLabel(session.durationSeconds)} · $setCount $setLabel"
    }
}
