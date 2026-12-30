package com.gymapp.android.data.local

import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase

@Database(
    entities = [
        ProfileEntity::class,
        PreferencesEntity::class,
        PlanEntity::class,
        DayEntity::class,
        ExerciseSlotEntity::class,
        SessionEntity::class,
        CompletedSetEntity::class,
        ProgressEntity::class,
        RemindersEntity::class,
        SettingEntity::class,
    ],
    version = 2,
    exportSchema = false,
)
abstract class FormaDatabase : RoomDatabase() {
    abstract fun profilesDao(): ProfilesDao
    abstract fun preferencesDao(): PreferencesDao
    abstract fun planDao(): PlanDao
    abstract fun sessionsDao(): SessionsDao
    abstract fun progressDao(): ProgressDao
    abstract fun remindersDao(): RemindersDao
    abstract fun settingsDao(): SettingsDao

    companion object {
        @Volatile
        private var instance: FormaDatabase? = null

        fun get(context: Context): FormaDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(
                context.applicationContext,
                FormaDatabase::class.java,
                "forma.db",
            ).addMigrations(MIGRATION_1_2).build().also { instance = it }
        }
    }
}

/** Adds muscle priority and the returning-after-a-break date. Existing rows are kept. */
val MIGRATION_1_2 = object : Migration(1, 2) {
    override fun migrate(db: SupportSQLiteDatabase) {
        db.execSQL("ALTER TABLE user_preferences ADD COLUMN priorityMuscles TEXT NOT NULL DEFAULT '[]'")
        db.execSQL("ALTER TABLE user_preferences ADD COLUMN returningSince INTEGER")
    }
}
