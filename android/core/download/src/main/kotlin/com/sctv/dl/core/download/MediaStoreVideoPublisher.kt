package com.sctv.dl.core.download

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import com.sctv.dl.core.model.MAXIMUM_FILENAME_UTF8_BYTES
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Publishes completed staging `.part` video files into shared device storage.
 */
interface VideoPublisher {

    /**
     * Commits [stagingFile] under [sanitizedFilename] and returns the published MediaStore URI.
     *
     * Implementations must delete [stagingFile] only after the commit succeeds and roll back any
     * pending destination entry on failure.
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
 * Gallery apps, handles display-name collisions cleanly, deletes orphaned pending rows on any error,
 * and deletes the staging `.part` file only after commit succeeds.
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
                throw IOException("Staging file does not exist: ${stagingFile.absolutePath}")
            }

            val resolver = context.contentResolver
            val pendingUri = insertPendingEntry(resolver, sanitizedFilename)

            try {
                stagingFile.inputStream().use { input ->
                    val outputStream = resolver.openOutputStream(pendingUri, WRITE_MODE)
                        ?: throw IOException("Failed to open MediaStore output stream for $pendingUri")
                    outputStream.use { output ->
                        input.copyTo(output, bufferSize = COPY_BUFFER_SIZE_BYTES)
                        output.flush()
                    }
                }

                val commitValues = ContentValues().apply {
                    put(MediaStore.Video.Media.IS_PENDING, 0)
                }
                val updatedRows = resolver.update(pendingUri, commitValues, null, null)
                if (updatedRows <= 0) {
                    throw IOException("Failed to clear IS_PENDING on MediaStore row $pendingUri")
                }
            } catch (throwable: Throwable) {
                // Roll back the incomplete MediaStore row while keeping the staging .part intact.
                try {
                    resolver.delete(pendingUri, null, null)
                } catch (_: Exception) {
                    // Best-effort rollback; preserve the original transfer failure.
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

    private fun insertPendingEntry(
        resolver: ContentResolver,
        baseFilename: String,
    ): Uri {
        val existingNames = queryExistingNames(resolver)
        var lastError: Throwable? = null

        for (attempt in 0..MAX_COLLISION_ATTEMPTS) {
            val candidateName = if (attempt == 0) {
                baseFilename
            } else {
                appendCollisionSuffix(baseFilename, attempt)
            }

            if (candidateName in existingNames) {
                continue
            }

            val nowSeconds = System.currentTimeMillis() / 1_000L
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, candidateName)
                put(MediaStore.Video.Media.MIME_TYPE, VIDEO_MIME_TYPE)
                put(MediaStore.Video.Media.RELATIVE_PATH, RELATIVE_DIRECTORY)
                put(MediaStore.Video.Media.IS_PENDING, 1)
                put(MediaStore.Video.Media.DATE_ADDED, nowSeconds)
                put(MediaStore.Video.Media.DATE_MODIFIED, nowSeconds)
            }

            try {
                val inserted = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
                if (inserted != null) {
                    return inserted
                }
            } catch (error: IllegalArgumentException) {
                lastError = error
            } catch (error: IllegalStateException) {
                lastError = error
            }
        }

        throw IOException(
            "Unable to allocate MediaStore entry in $RELATIVE_DIRECTORY for $baseFilename",
            lastError,
        )
    }

    private fun queryExistingNames(resolver: ContentResolver): Set<String> {
        val projection = arrayOf(MediaStore.Video.Media.DISPLAY_NAME)
        val queryArgs = Bundle().apply {
            putString(
                ContentResolver.QUERY_ARG_SQL_SELECTION,
                "${MediaStore.Video.Media.RELATIVE_PATH} IN (?, ?)",
            )
            putStringArray(
                ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                arrayOf(RELATIVE_DIRECTORY, "$RELATIVE_DIRECTORY/"),
            )
            // Include pending rows so concurrent completions do not race on the same name.
            putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE)
        }

        return try {
            val names = mutableSetOf<String>()
            resolver.query(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                projection,
                queryArgs,
                null,
            )?.use { cursor ->
                val nameColumn = cursor.getColumnIndex(MediaStore.Video.Media.DISPLAY_NAME)
                if (nameColumn >= 0) {
                    while (cursor.moveToNext()) {
                        cursor.getString(nameColumn)?.let(names::add)
                    }
                }
            }
            names
        } catch (_: RuntimeException) {
            emptySet()
        }
    }

    private fun appendCollisionSuffix(filename: String, index: Int): String {
        val extension = if (filename.endsWith(MP4_EXTENSION, ignoreCase = true)) {
            filename.substring(filename.length - MP4_EXTENSION.length)
        } else {
            MP4_EXTENSION
        }
        val stem = if (filename.endsWith(MP4_EXTENSION, ignoreCase = true)) {
            filename.substring(0, filename.length - MP4_EXTENSION.length)
        } else {
            filename
        }

        val suffix = " ($index)"
        val stemBudget = (
            MAXIMUM_FILENAME_UTF8_BYTES -
                suffix.toByteArray(Charsets.UTF_8).size -
                extension.toByteArray(Charsets.UTF_8).size
            ).coerceAtLeast(0)

        val boundedStem = clampUtf8(stem, stemBudget).ifEmpty { "video" }
        return "$boundedStem$suffix$extension"
    }

    private fun clampUtf8(text: String, maxBytes: Int): String {
        var used = 0
        return buildString(text.length.coerceAtMost(maxBytes)) {
            var index = 0
            while (index < text.length) {
                val codePoint = text.codePointAt(index)
                val charCount = Character.charCount(codePoint)
                val byteLength = when {
                    codePoint <= 0x7F -> 1
                    codePoint <= 0x7FF -> 2
                    codePoint <= 0xFFFF -> 3
                    else -> 4
                }
                if (used + byteLength > maxBytes) {
                    break
                }
                appendCodePoint(codePoint)
                used += byteLength
                index += charCount
            }
        }.trimEnd('.', ' ')
    }

    companion object {
        val RELATIVE_DIRECTORY: String = "${Environment.DIRECTORY_MOVIES}/SCTV"
        const val VIDEO_MIME_TYPE = "video/mp4"
        private const val MP4_EXTENSION = ".mp4"
        private const val WRITE_MODE = "w"
        private const val CONTENT_SCHEME = "content"
        private const val COPY_BUFFER_SIZE_BYTES = 64 * 1024
        private const val MAX_COLLISION_ATTEMPTS = 50
    }
}
