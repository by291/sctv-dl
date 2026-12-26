package com.sctv.dl.core.database

import androidx.room.Database
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import com.sctv.dl.core.database.dao.DownloadTaskDao
import com.sctv.dl.core.database.dao.SavedVideoDao
import com.sctv.dl.core.database.dao.WatchHistoryDao
import com.sctv.dl.core.database.entity.DownloadTaskEntity
import com.sctv.dl.core.database.entity.SavedVideoEntity
import com.sctv.dl.core.database.entity.WatchHistoryEntity

/**
 * Primary Room database storing local playback history, bookmarked videos, and resumable
 * download task metadata.
 *
 * Schema JSONs are exported to `android/core/database/schemas/` via the `sctv.android.room`
 * convention plugin so future schema changes can be validated with explicit migrations.
 */
@Database(
    entities = [
        WatchHistoryEntity::class,
        DownloadTaskEntity::class,
        SavedVideoEntity::class,
    ],
    version = 2,
    exportSchema = true,
)
abstract class SctvDatabase : RoomDatabase() {

    /** Accesses playback history rows and transactional LRU trimming. */
    abstract fun watchHistoryDao(): WatchHistoryDao

    /** Accesses resumable offline MP4 download task records. */
    abstract fun downloadTaskDao(): DownloadTaskDao

    /** Accesses locally bookmarked single video entries. */
    abstract fun savedVideoDao(): SavedVideoDao

    companion object {
        /** On-device SQLite database filename. */
        const val DATABASE_NAME = "sctv_dl.db"

        /**
         * Explicit non-destructive migration adding the `saved_videos` table while preserving
         * existing `watch_history` and `download_tasks` rows verbatim.
         */
        val MIGRATION_1_2: Migration = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS `saved_videos` (
                        `content_id` TEXT NOT NULL,
                        `programme_id` TEXT NOT NULL,
                        `programme_name` TEXT NOT NULL,
                        `date_id` TEXT NOT NULL,
                        `broadcast_date` TEXT,
                        `title` TEXT NOT NULL,
                        `cover_url` TEXT,
                        `saved_at_epoch_ms` INTEGER NOT NULL,
                        PRIMARY KEY(`content_id`)
                    )
                    """.trimIndent(),
                )
                db.execSQL(
                    """
                    CREATE INDEX IF NOT EXISTS `index_saved_videos_saved_at_epoch_ms`
                    ON `saved_videos` (`saved_at_epoch_ms`)
                    """.trimIndent(),
                )
            }
        }
    }
}
