package com.sctv.dl.core.data.database

import androidx.room.Database
import androidx.room.RoomDatabase
import com.sctv.dl.core.data.database.dao.DownloadTaskDao
import com.sctv.dl.core.data.database.dao.SavedVideoDao
import com.sctv.dl.core.data.database.dao.WatchHistoryDao
import com.sctv.dl.core.data.database.entity.DownloadTaskEntity
import com.sctv.dl.core.data.database.entity.SavedVideoEntity
import com.sctv.dl.core.data.database.entity.WatchHistoryEntity

/**
 * Primary Room v1 database storing local playback history, bookmarked videos, and resumable
 * download task metadata.
 */
@Database(
    entities = [
        WatchHistoryEntity::class,
        DownloadTaskEntity::class,
        SavedVideoEntity::class,
    ],
    version = 1,
    exportSchema = false,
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
    }
}
