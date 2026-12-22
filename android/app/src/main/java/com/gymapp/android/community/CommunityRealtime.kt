package com.gymapp.android.community

import com.gymapp.android.data.remote.ApiException
import io.socket.client.IO
import io.socket.client.Socket
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/**
 * Authenticated Socket.IO v4 stream over WebSocket, matching the iOS client.
 *
 * The server joins each socket only to the signed-in user's own room. Every
 * event is a signal to refetch through REST; payloads are never applied as
 * state, so the database stays the source of truth. The socket is opened only
 * while Community is on screen and closed when the app leaves it.
 */
class CommunityRealtime(
    private val baseUrl: String,
    private val storedToken: suspend () -> String?,
    private val refreshToken: suspend () -> String?,
    private val onSignal: () -> Unit,
    private val onConnected: () -> Unit,
    private val onSessionExpired: () -> Unit,
) {
    private var job: Job? = null

    @Volatile
    private var socket: Socket? = null

    private val httpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .writeTimeout(15, TimeUnit.SECONDS)
        .build()

    fun start(scope: CoroutineScope) {
        if (job?.isActive == true) return
        job = scope.launch(Dispatchers.IO) { runLoop() }
    }

    fun stop() {
        job?.cancel()
        job = null
        closeSocket()
    }

    private fun closeSocket() {
        val current = socket
        socket = null
        if (current != null) {
            runCatching { current.off() }
            runCatching { current.disconnect() }
            runCatching { current.close() }
        }
    }

    private suspend fun runLoop() {
        var attempt = 0
        try {
            while (kotlin.coroutines.coroutineContext.isActive) {
                val token = tokenFor(attempt)
                if (token == null && attempt > 0) {
                    onSessionExpired()
                    return
                }
                if (token.isNullOrBlank()) {
                    attempt = 1
                    delay(1_000)
                    continue
                }

                val connected = CompletableDeferred<Boolean>()
                val ended = CompletableDeferred<Unit>()
                val client = try {
                    IO.socket(baseUrl, options(token))
                } catch (_: Throwable) {
                    null
                }
                if (client == null) {
                    attempt = (attempt + 1).coerceAtMost(6)
                    delay(backoffMs(attempt))
                    continue
                }

                socket = client
                client.on(Socket.EVENT_CONNECT) {
                    connected.complete(true)
                    onSignal()
                }
                client.on(Socket.EVENT_DISCONNECT) { ended.complete(Unit) }
                client.on(Socket.EVENT_CONNECT_ERROR) {
                    connected.complete(false)
                    ended.complete(Unit)
                }
                client.on("notification") { onSignal() }
                client.on("activity") { onSignal() }
                client.on("message") { onSignal() }

                try {
                    client.connect()
                    val ok = withTimeoutOrNull(CONNECT_TIMEOUT_MS) { connected.await() } == true
                    if (ok && kotlin.coroutines.coroutineContext.isActive) {
                        attempt = 0
                        onConnected()
                        ended.await()
                    } else {
                        attempt = (attempt + 1).coerceAtMost(6)
                    }
                } finally {
                    closeSocket()
                }

                if (kotlin.coroutines.coroutineContext.isActive) {
                    delay(backoffMs(attempt))
                }
            }
        } catch (_: CancellationException) {
            // Normal stop while the screen leaves the foreground.
        } finally {
            closeSocket()
        }
    }

    /** First attempt uses the stored token; retries rotate an expired token through REST. */
    private suspend fun tokenFor(attempt: Int): String? {
        if (attempt == 0) return runCatching { storedToken() }.getOrNull()
        return try {
            refreshToken()
        } catch (error: ApiException) {
            if (error.isUnauthorized || error.isEmailNotVerified) {
                null
            } else {
                runCatching { storedToken() }.getOrNull()
            }
        }
    }

    private fun options(token: String): IO.Options = IO.Options().apply {
        transports = arrayOf("websocket")
        reconnection = false
        forceNew = true
        timeout = CONNECT_TIMEOUT_MS
        auth = HashMap<String, String>().apply { put("token", token) }
        callFactory = httpClient
        webSocketFactory = httpClient
    }

    private fun backoffMs(attempt: Int): Long {
        val exponent = attempt.coerceIn(1, 5)
        return minOf(30_000L, 1_000L shl exponent)
    }

    private companion object {
        const val CONNECT_TIMEOUT_MS = 15_000L
    }
}
