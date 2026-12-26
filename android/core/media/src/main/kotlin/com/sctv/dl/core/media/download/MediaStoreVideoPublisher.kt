package com.sctv.dl.core.media.download

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import com.sctv.dl.core.model.MAXIMUM_FILENAME_UTF8_BYTES
import com.sctv.dl.core.model.clampToUtf8Bytes
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

/**
 * Publishes completed staging `.part` video files into shared device storage.
 */
interface VideoPublisher {

    /**
     * Commits [stagingFile] under [sanitizedFilename] and returns the published MediaStore URI.
     *
     * Implementations must delete [stagingFile] only after the commit succeeds and roll back any
     * pending destination entry on failure or cancellation.
     */
    suspend fun publish(stagingFile: File, sanitizedFilename: String): String

    /**
     * Deletes a previously published MediaStore video entry, returning `true` if a row was removed.
     */
    suspend fun deletePublished(mediaStoreUri: String): Boolean = false
}

/**
 * Scoped-storage [VideoPublisher] writing completed MP4 files into `Movies/SCTV` via `MediaStore`.
 *
 * Uses the `IS_PENDING = 1 -> 0` transaction protocol so partially copied files never appear in
 * Gallery apps, checks coroutine cancellation on every 64 KiB copy chunk so user cancellation
 * aborts and rolls back immediately, relies on Android 12+ (`minSdk = 31`) `MediaProvider`
 * atomic display-name deduplication, and deletes the staging `.part` file strictly after commit.
 */
@Singleton
class MediaStoreVideoPublisher internal constructor(
    private val context: Context,
    private val ioDispatcher: CoroutineDispatcher,
) : VideoPublisher {

    @Inject
    constructor(
        @ApplicationContext context: Context,
    ) : this(
        context = context,
        ioDispatcher = Dispatchers.IO,
    )

    override suspend fun publish(stagingFile: File, sanitizedFilename: String): String =
        withContext(ioDispatcher) {
            if (!stagingFile.exists()) {
                throw IOException("离线缓存文件不存在，无法保存到相册")
            }

            val resolver = context.contentResolver
            val boundedName = normalizeDisplayName(sanitizedFilename)
            val pendingUri = insertPendingEntry(resolver, boundedName)

            try {
                stagingFile.inputStream().use { input ->
                    val outputStream = resolver.openOutputStream(pendingUri, WRITE_MODE)
                        ?: throw IOException("无法写入系统媒体库：$pendingUri")
                    outputStream.use { output ->
                        copyCancellably(input, output)
                        output.flush()
                    }
                }

                currentCoroutineContext().ensureActive()

                val commitValues = ContentValues().apply {
                    put(MediaStore.Video.Media.IS_PENDING, 0)
                }
                val updatedRows = resolver.update(pendingUri, commitValues, null, null)
                if (updatedRows <= 0) {
                    throw IOException("保存视频到系统媒体库失败")
                }
            } catch (throwable: Throwable) {
                // Roll back the incomplete MediaStore row while keeping the staging .part intact
                // (or allowing the caller's cancellation handler to delete it).
                try {
                    resolver.delete(pendingUri, null, null)
                } catch (_: RuntimeException) {
                    // Best-effort rollback; preserve the original failure.
                }
                throw throwable
            }

            // Delete the staging file strictly after MediaStore commit succeeds; failure here
            // must not roll back an already-published video.
            try {
                stagingFile.delete()
            } catch (_: SecurityException) {
                // Best-effort cleanup; the MediaStore video is already committed.
            }

            pendingUri.toString()
        }

    override suspend fun deletePublished(mediaStoreUri: String): Boolean =
        withContext(ioDispatcher) {
            val parsed = try {
                Uri.parse(mediaStoreUri)
            } catch (_: IllegalArgumentException) {
                return@withContext false
            }

            if (parsed.scheme != CONTENT_SCHEME) {
                return@withContext false
            }

            try {
                context.contentResolver.delete(parsed, null, null) > 0
            } catch (_: SecurityException) {
                false
            } catch (_: IllegalArgumentException) {
                false
            }
        }

    /**
     * Copies [input] to [output] in 64 KiB chunks while checking coroutine cancellation between
     * reads so cancelling a large file publish aborts promptly before `IS_PENDING = 0`.
     */
    private suspend fun copyCancellably(input: InputStream, output: OutputStream) {
        val buffer = ByteArray(COPY_BUFFER_SIZE_BYTES)
        while (true) {
            currentCoroutineContext().ensureActive()

            val bytesRead = input.read(buffer)
            if (bytesRead == -1) {
                break
            }
            if (bytesRead > 0) {
                output.write(buffer, 0, bytesRead)
            }
        }
    }

    /**
     * Inserts a pending `Movies/SCTV` video entry; Android 12+ `MediaProvider` atomically appends
     * deduplication suffixes (for example ` (1)`) when a file with the same display name exists.
     */
    private fun insertPendingEntry(
        resolver: ContentResolver,
        displayName: String,
    ): Uri {
        val nowSeconds = System.currentTimeMillis() / 1_000L
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Video.Media.MIME_TYPE, VIDEO_MIME_TYPE)
            put(MediaStore.Video.Media.RELATIVE_PATH, RELATIVE_DIRECTORY)
            put(MediaStore.Video.Media.IS_PENDING, 1)
            put(MediaStore.Video.Media.DATE_ADDED, nowSeconds)
            put(MediaStore.Video.Media.DATE_MODIFIED, nowSeconds)
        }

        val inserted = try {
            resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
        } catch (error: IllegalArgumentException) {
            throw IOException("无法在 $RELATIVE_DIRECTORY 中创建媒体记录", error)
        } catch (error: IllegalStateException) {
            throw IOException("无法在 $RELATIVE_DIRECTORY 中创建媒体记录", error)
        }

        return inserted
            ?: throw IOException("无法在 $RELATIVE_DIRECTORY 中创建媒体记录")
    }

    /**
     * Guarantees [filename] ends with `.mp4` and fits within [MAXIMUM_FILENAME_UTF8_BYTES],
     * reusing `:core:model`'s UTF-8 code-point clamping utility.
     */
    private fun normalizeDisplayName(filename: String): String {
        val hasExtension = filename.endsWith(MP4_EXTENSION, ignoreCase = true)
        val extension = if (hasExtension) {
            filename.substring(filename.length - MP4_EXTENSION.length)
        } else {
            MP4_EXTENSION
        }
        val stem = if (hasExtension) {
            filename.substring(0, filename.length - MP4_EXTENSION.length)
        } else {
            filename
        }

        val stemBudget = (
            MAXIMUM_FILENAME_UTF8_BYTES - extension.toByteArray(Charsets.UTF_8).size
            ).coerceAtLeast(0)
        val boundedStem = clampToUtf8Bytes(stem, stemBudget).ifEmpty { FALLBACK_STEM }
        return "$boundedStem$extension"
    }

    companion object {
        val RELATIVE_DIRECTORY: String = "${Environment.DIRECTORY_MOVIES}/SCTV"
        const val VIDEO_MIME_TYPE = "video/mp4"

        private const val MP4_EXTENSION = ".mp4"
        private const val FALLBACK_STEM = "video"
        private const val WRITE_MODE = "w"
        private const val CONTENT_SCHEME = "content"
        private const val COPY_BUFFER_SIZE_BYTES = 64 * 1024
    }
}
