package com.gymapp.android.domain

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.gymapp.android.data.local.FormaDatabase
import com.gymapp.android.data.local.MIGRATION_1_2
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class PreferencesMigrationTest {
    @Test
    fun `version 1 preferences survive the upgrade`() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val name = "migration-test.db"
        // Build the current schema, then take it back to version 1.
        Room.databaseBuilder(context, FormaDatabase::class.java, name).build().apply {
            openHelper.writableDatabase
            close()
        }
        context.openOrCreateDatabase(name, Context.MODE_PRIVATE, null).use { db ->
            db.execSQL("DROP TABLE user_preferences")
            db.execSQL(
                "CREATE TABLE user_preferences (userId TEXT NOT NULL, workoutDays TEXT NOT NULL, " +
                    "sessionMinutes INTEGER NOT NULL, equipment TEXT NOT NULL, avoidExercises TEXT NOT NULL, " +
                    "preferredExercises TEXT, reminderTime TEXT NOT NULL, units TEXT NOT NULL, PRIMARY KEY(userId))",
            )
            db.execSQL("INSERT INTO user_preferences VALUES ('u','[1,3]',45,'[]','[]',NULL,'18:00','KG')")
            db.execSQL("DROP TABLE room_master_table")
            db.version = 1
        }
        val database = Room.databaseBuilder(context, FormaDatabase::class.java, name)
            .addMigrations(MIGRATION_1_2)
            .build()
        val row = database.preferencesDao().byUser("u")!!
        assertEquals(45, row.sessionMinutes)
        assertEquals("[1,3]", row.workoutDays)
        assertEquals("[]", row.priorityMuscles)
        assertNull(row.returningSince)
        database.close()
    }
}
