package com.sctv.dl.core.database

import androidx.room.Database
import androidx.room.RoomDatabase
import com.sctv.dl.core.database.dao.DownloadTaskDao
import com.sctv.dl.core.database.dao.WatchHistoryDao
import com.sctv.dl.core.database.entity.DownloadTaskEntity
import com.sctv.dl.core.database.entity.WatchHistoryEntity

/**
 * Primary Room database storing local playback history and resumable download task metadata.
 *
 * Schema JSONs are exported to `android/core/database/schemas/` via the `sctv.android.room`
 * convention plugin so future schema changes can be validated with explicit migrations.
 */
@Database(
    entities = [
        WatchHistoryEntity::class,
        DownloadTaskEntity::class,
    ],
    version = 1,
    exportSchema = true,
)
abstract class SctvDatabase : RoomDatabase() {

    /** Accesses playback history rows and transactional LRU trimming. */
    abstract fun watchHistoryDao(): WatchHistoryDao

    /** Accesses resumable offline MP4 download task records. */
    abstract fun downloadTaskDao(): DownloadTaskDao

    companion object {
        /** On-device SQLite database filename. */
        const val DATABASE_NAME = "sctv_dl.db"
    }
}
