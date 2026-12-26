package com.sctv.dl.core.media.player

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import androidx.media3.common.Player
import androidx.media3.session.MediaSessionService
import dagger.hilt.android.qualifiers.ApplicationContext
import java.util.concurrent.atomic.AtomicBoolean
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeout

/**
 * Process-level connection bridge between [PlaybackCoordinator] and [SctvPlaybackService].
 *
 * Key lifecycle invariants:
 * - Resets [bindRequested] on bind failure or [TimeoutCancellationException] so a slow startup
 *   never permanently deadlocks subsequent playback attempts.
 * - Exposes [unbindIfBound] so `SctvPlaybackService.onTaskRemoved()` can release the
 *   `BIND_AUTO_CREATE` connection when stopping idle playback instead of keeping the service alive.
 */
@Singleton
class PlaybackServiceConnection internal constructor(
    private val bindServiceAction: (ServiceConnection) -> Boolean,
    private val startServiceAction: () -> Unit,
    private val unbindServiceAction: (ServiceConnection) -> Unit,
    private val bindTimeoutMs: Long = SERVICE_BIND_TIMEOUT_MS,
) {

    @Inject
    constructor(
        @ApplicationContext context: Context,
    ) : this(
        bindServiceAction = { conn ->
            val intent = Intent(context, SctvPlaybackService::class.java).apply {
                action = MediaSessionService.SERVICE_INTERFACE
            }
            runCatching {
                context.bindService(intent, conn, Context.BIND_AUTO_CREATE)
            }.getOrDefault(false)
        },
        startServiceAction = {
            val intent = Intent(context, SctvPlaybackService::class.java).apply {
                action = MediaSessionService.SERVICE_INTERFACE
            }
            try {
                context.startService(intent)
            } catch (_: IllegalStateException) {
                // Binding still hosts the engine when Android 12+ restricts background start.
            } catch (_: SecurityException) {
                // Ignore OEM background-start restrictions; bound connection keeps service alive.
            }
        },
        unbindServiceAction = { conn ->
            runCatching { context.unbindService(conn) }
        },
    )

    private val _playerFlow = MutableStateFlow<Player?>(null)
    val playerFlow: StateFlow<Player?> = _playerFlow.asStateFlow()

    private val engineFlow = MutableStateFlow<PlaybackEngine?>(null)
    private val bindRequested = AtomicBoolean(false)
    private val isBound = AtomicBoolean(false)

    private val serviceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) = Unit

        override fun onServiceDisconnected(name: ComponentName?) {
            isBound.set(false)
            bindRequested.set(false)
        }
    }

    internal suspend fun obtainEngine(): PlaybackEngine {
        engineFlow.value?.let { return it }

        if (bindRequested.compareAndSet(false, true)) {
            val bound = bindServiceAction(serviceConnection)
            if (bound) {
                isBound.set(true)
            } else {
                bindRequested.set(false)
            }
            startServiceAction()
        }

        return try {
            withTimeout(bindTimeoutMs) {
                engineFlow.filterNotNull().first()
            }
        } catch (timeout: TimeoutCancellationException) {
            // Reset so the next playback request can re-attempt binding instead of deadlocking.
            if (engineFlow.value == null) {
                unbindIfBound()
            }
            throw timeout
        }
    }

    internal fun attach(engine: PlaybackEngine, player: Player) {
        engineFlow.value = engine
        _playerFlow.value = player
    }

    internal fun detach(engine: PlaybackEngine) {
        if (engineFlow.value === engine) {
            engineFlow.value = null
            _playerFlow.value = null
            bindRequested.set(false)
            isBound.set(false)
        }
    }

    /** Releases the `BIND_AUTO_CREATE` binding so an idle `stopSelf()` can actually destroy the service. */
    internal fun unbindIfBound() {
        if (isBound.compareAndSet(true, false)) {
            unbindServiceAction(serviceConnection)
        }
        bindRequested.set(false)
    }

    private companion object {
        const val SERVICE_BIND_TIMEOUT_MS = 10_000L
    }
}
