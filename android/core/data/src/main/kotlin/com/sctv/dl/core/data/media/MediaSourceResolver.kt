package com.sctv.dl.core.data.media

import com.sctv.dl.core.data.repository.DownloadRepository
import com.sctv.dl.core.model.DownloadQuality
import com.sctv.dl.core.model.DownloadStatus
import com.sctv.dl.core.model.ProgrammeContent
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Resolved media source handed to the playback engine, carrying its actual [quality] and whether
 * it streams from an on-device local URI ([isLocal] = `true`) or remote upstream URL.
 */
data class ResolvedPlaybackSource(val uri: String, val quality: DownloadQuality, val isLocal: Boolean)

/**
 * Local-first playback source resolver ensuring offline downloads are preferred on initial load,
 * explicit quality switches never force a mismatched local file, and externally deleted Gallery
 * items fall back transparently to online URLs.
 */
interface MediaSourceResolver {

    /**
     * Resolves a playback source for [content].
     *
     * - When [preferredQuality] is `null` (initial load): returns a verified readable `COMPLETED`
     *   local download preserving its actual [DownloadQuality], or falls back to remote
     *   [ProgrammeContent.videoUrl] (`ORIGINAL`) then [ProgrammeContent.standardVideoUrl]
     *   (`STANDARD`).
     * - When [preferredQuality] is non-null (explicit quality switch): returns a verified readable
     *   `COMPLETED` local download only if its quality matches [preferredQuality]; otherwise
     *   returns the matching remote URL for that exact quality, or `null` if unavailable.
     */
    suspend fun resolvePlaybackSource(
        content: ProgrammeContent,
        preferredQuality: DownloadQuality? = null
    ): ResolvedPlaybackSource?

    /**
     * Resolves a verified local offline playback source for [contentId] without issuing any
     * network requests.
     */
    suspend fun resolveOfflineOnly(contentId: String): ResolvedPlaybackSource?
}

/**
 * Default [MediaSourceResolver] backed by [DownloadRepository].
 */
@Singleton
class DefaultMediaSourceResolver @Inject constructor(private val downloadRepository: DownloadRepository) :
    MediaSourceResolver {

    override suspend fun resolvePlaybackSource(
        content: ProgrammeContent,
        preferredQuality: DownloadQuality?
    ): ResolvedPlaybackSource? {
        // Check local storage first even if the upstream row later became unplayable online.
        val localSource = resolveVerifiedLocal(
            contentId = content.id,
            requiredQuality = preferredQuality
        )
        if (localSource != null) {
            return localSource
        }

        if (!content.playable) {
            return null
        }

        return when (preferredQuality) {
            null -> resolveDefaultRemote(content)

            DownloadQuality.ORIGINAL ->
                content.videoUrl
                    ?.takeIf { it.isNotBlank() }
                    ?.let { url ->
                        ResolvedPlaybackSource(
                            uri = url,
                            quality = DownloadQuality.ORIGINAL,
                            isLocal = false
                        )
                    }

            DownloadQuality.STANDARD ->
                content.standardVideoUrl
                    ?.takeIf { it.isNotBlank() }
                    ?.let { url ->
                        ResolvedPlaybackSource(
                            uri = url,
                            quality = DownloadQuality.STANDARD,
                            isLocal = false
                        )
                    }
        }
    }

    override suspend fun resolveOfflineOnly(contentId: String): ResolvedPlaybackSource? =
        resolveVerifiedLocal(contentId = contentId, requiredQuality = null)

    private suspend fun resolveVerifiedLocal(
        contentId: String,
        requiredQuality: DownloadQuality?
    ): ResolvedPlaybackSource? {
        val task = downloadRepository.getTask(contentId) ?: return null
        if (task.status != DownloadStatus.COMPLETED) {
            return null
        }

        // Skip ContentResolver IPC when an explicit quality switch does not match the local file.
        if (requiredQuality != null && task.quality != requiredQuality) {
            return null
        }

        val uri = task.mediaStoreUri?.takeIf { it.isNotBlank() } ?: return null
        if (!downloadRepository.isLocalFileReadable(uri)) {
            return null
        }

        return ResolvedPlaybackSource(
            uri = uri,
            quality = task.quality,
            isLocal = true
        )
    }

    private fun resolveDefaultRemote(content: ProgrammeContent): ResolvedPlaybackSource? {
        val originalUrl = content.videoUrl?.takeIf { it.isNotBlank() }
        if (originalUrl != null) {
            return ResolvedPlaybackSource(
                uri = originalUrl,
                quality = DownloadQuality.ORIGINAL,
                isLocal = false
            )
        }

        val standardUrl = content.standardVideoUrl?.takeIf { it.isNotBlank() }
        if (standardUrl != null) {
            return ResolvedPlaybackSource(
                uri = standardUrl,
                quality = DownloadQuality.STANDARD,
                isLocal = false
            )
        }

        return null
    }
}
