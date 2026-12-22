package com.gymapp.android.community

import com.gymapp.android.data.remote.AccountUser
import com.gymapp.android.data.remote.ApiClient
import com.gymapp.android.data.remote.ApiException
import com.gymapp.android.data.remote.CommunityAreaRequest
import com.gymapp.android.data.remote.CommunityBootstrapDto
import com.gymapp.android.data.remote.CommunityConnectionDto
import com.gymapp.android.data.remote.CommunityConnectionRequest
import com.gymapp.android.data.remote.CommunityConversationDto
import com.gymapp.android.data.remote.CommunityGymDto
import com.gymapp.android.data.remote.CommunityGymProviderDto
import com.gymapp.android.data.remote.CommunityGymRequest
import com.gymapp.android.data.remote.CommunityJoinGymRequest
import com.gymapp.android.data.remote.CommunityLikeRequest
import com.gymapp.android.data.remote.CommunityMemberDto
import com.gymapp.android.data.remote.CommunityMessageDto
import com.gymapp.android.data.remote.CommunityMessageRequest
import com.gymapp.android.data.remote.CommunityNotificationDto
import com.gymapp.android.data.remote.CommunityPostDto
import com.gymapp.android.data.remote.CommunityPostRequest
import com.gymapp.android.data.remote.CommunityPreferencesRequest
import com.gymapp.android.data.remote.CommunityProfileRequest
import com.gymapp.android.data.remote.CommunityReadRequest
import com.gymapp.android.data.remote.CommunityRespondRequest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Community state for the Android client. Every record comes from the Forma
 * backend; nothing is generated or cached locally except in memory.
 */
data class CommunityUiState(
    val configured: Boolean = false,
    val signedIn: Boolean = false,
    val loading: Boolean = false,
    val error: String? = null,
    val notice: String? = null,
    val busy: Boolean = false,
    val bootstrap: CommunityBootstrapDto? = null,
    val discover: List<CommunityMemberDto> = emptyList(),
    val discoverLoading: Boolean = false,
    val discoverHasMore: Boolean = false,
    val discoverLoaded: Boolean = false,
    val discoverScope: String = "global",
    val discoverQuery: String = "",
    val connections: List<CommunityConnectionDto> = emptyList(),
    val connectionsLoading: Boolean = false,
    val conversations: List<CommunityConversationDto> = emptyList(),
    val conversationsLoading: Boolean = false,
    val activeConversation: CommunityConversationDto? = null,
    val messages: List<CommunityMessageDto> = emptyList(),
    val messagesLoading: Boolean = false,
    val gymQuery: String = "",
    val gymCity: String = "",
    val gymResults: List<CommunityGymDto> = emptyList(),
    val gymSearching: Boolean = false,
    val gymSearched: Boolean = false,
    val gymError: String? = null,
    val gymProvider: CommunityGymProviderDto? = null,
    val feed: List<CommunityPostDto> = emptyList(),
    val notifications: List<CommunityNotificationDto> = emptyList(),
    val notificationsLoading: Boolean = false,
) {
    val incomingRequests: List<CommunityConnectionDto>
        get() = connections.filter { it.isPending && it.isIncoming }
    val sentRequests: List<CommunityConnectionDto>
        get() = connections.filter { it.isPending && !it.isIncoming }
    val acceptedConnections: List<CommunityConnectionDto>
        get() = connections.filter { it.isAccepted }
}

class CommunityController {
    private val _state = MutableStateFlow(CommunityUiState())
    val state: StateFlow<CommunityUiState> = _state.asStateFlow()

    private var api: ApiClient? = null
    private var scope: CoroutineScope? = null
    private var userId: String? = null
    private var realtime: CommunityRealtime? = null
    private var realtimeRefresh: Job? = null

    /** Called when the server rejects the stored session during realtime auth. */
    var onSessionExpired: (() -> Unit)? = null

    /** Called whenever the signed-in account changes (sign in, verify, sign out). */
    fun setSession(api: ApiClient?, user: AccountUser?, scope: CoroutineScope) {
        this.api = api
        this.scope = scope
        val nextUserId = user?.takeIf { it.emailVerified }?.id
        if (nextUserId == userId) {
            _state.update { it.copy(configured = api != null, signedIn = nextUserId != null) }
            return
        }
        stopRealtime()
        userId = nextUserId
        _state.value = CommunityUiState(configured = api != null, signedIn = nextUserId != null)
        if (nextUserId != null) refresh()
    }

    fun clearError() = _state.update { it.copy(error = null) }

    fun clearNotice() = _state.update { it.copy(notice = null) }

    fun refresh() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        jobScope.launch {
            _state.update { it.copy(loading = it.bootstrap == null, error = null) }
            try {
                val boot = client.call { client.communityApi.bootstrap() }
                _state.update {
                    it.copy(
                        loading = false,
                        bootstrap = boot,
                        feed = if (boot.feed.isNotEmpty()) boot.feed else it.feed,
                    )
                }
                loadProviderStatus(client)
            } catch (e: Throwable) {
                _state.update { it.copy(loading = false, error = messageFor(e)) }
            }
        }
    }

    // MARK: - Discovery

    fun setDiscoverScope(value: String) {
        if (_state.value.discoverScope == value) return
        _state.update { it.copy(discoverScope = value) }
        loadDiscover(reset = true)
    }

    fun setDiscoverQuery(value: String) = _state.update { it.copy(discoverQuery = value) }

    fun loadDiscover(reset: Boolean = true) {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null || _state.value.discoverLoading) return
        val current = _state.value
        val offset = if (reset) 0 else current.discover.size
        val query = current.discoverQuery.trim().takeIf { it.isNotEmpty() }
        jobScope.launch {
            _state.update { it.copy(discoverLoading = true, error = null) }
            try {
                val results = client.call {
                    client.communityApi.discover(current.discoverScope, query, 20, offset)
                }
                _state.update {
                    val merged = if (reset) results else (it.discover + results).distinctBy { member -> member.userId }
                    it.copy(
                        discoverLoading = false,
                        discover = merged,
                        discoverLoaded = true,
                        discoverHasMore = results.size == 20,
                    )
                }
            } catch (e: Throwable) {
                _state.update { it.copy(discoverLoading = false, discoverLoaded = true, error = messageFor(e)) }
            }
        }
    }

    fun sendConnection(target: String) = action { client ->
        val result = client.call { client.communityApi.sendConnection(CommunityConnectionRequest(target)) }
        _state.update { s ->
            s.copy(
                discover = s.discover.map { member ->
                    if (member.userId == target) member.copy(connectionStatus = "pending_sent") else member
                },
                notice = if (result.status == "accepted") "You are now connected." else "Connection request sent.",
            )
        }
        reloadConnections(client)
        reloadBootstrap(client)
    }

    // MARK: - Connections

    fun loadConnections() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        jobScope.launch {
            _state.update { it.copy(connectionsLoading = true) }
            try {
                val list = client.call { client.communityApi.connections() }
                _state.update { it.copy(connectionsLoading = false, connections = list) }
            } catch (e: Throwable) {
                _state.update { it.copy(connectionsLoading = false, error = messageFor(e)) }
            }
        }
    }

    fun respondConnection(connectionId: String, accept: Boolean) = action { client ->
        client.call {
            client.communityApi.respondToConnection(connectionId, CommunityRespondRequest(accept))
        }
        _state.update { it.copy(notice = if (accept) "Connection accepted." else "Request declined.") }
        reloadConnections(client)
        reloadBootstrap(client)
    }

    fun removeConnection(connectionId: String) = action { client ->
        client.call { client.communityApi.removeConnection(connectionId) }
        _state.update { it.copy(notice = "Connection removed.") }
        reloadConnections(client)
        reloadBootstrap(client)
    }

    // MARK: - Messages

    fun loadConversations() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        jobScope.launch {
            _state.update { it.copy(conversationsLoading = true) }
            try {
                val list = client.call { client.communityApi.conversations() }
                _state.update { it.copy(conversationsLoading = false, conversations = list) }
            } catch (e: Throwable) {
                _state.update { it.copy(conversationsLoading = false, error = messageFor(e)) }
            }
        }
    }

    fun openConversation(conversation: CommunityConversationDto) = action { client ->
        _state.update { it.copy(activeConversation = conversation, messages = emptyList(), messagesLoading = true) }
        try {
            val list = client.call { client.communityApi.messages(conversation.conversationId) }
            runCatching { client.call { client.communityApi.markConversationRead(conversation.conversationId) } }
            // The API returns newest first; the thread shows oldest at the top.
            _state.update { it.copy(messages = list.asReversed(), messagesLoading = false) }
        } catch (e: Throwable) {
            _state.update { it.copy(messagesLoading = false) }
            throw e
        }
        reloadConversations(client)
        reloadBootstrap(client)
    }

    fun closeConversation() = _state.update {
        it.copy(activeConversation = null, messages = emptyList(), messagesLoading = false)
    }

    fun sendMessage(body: String) {
        val conversation = _state.value.activeConversation ?: return
        val text = body.trim()
        if (text.isEmpty()) return
        action { client ->
            client.call {
                client.communityApi.sendMessage(
                    conversation.conversationId,
                    CommunityMessageRequest(UUID.randomUUID().toString(), text),
                )
            }
            val list = client.call { client.communityApi.messages(conversation.conversationId) }
            _state.update { it.copy(messages = list.asReversed()) }
            reloadConversations(client)
        }
    }

    // MARK: - Feed

    fun loadFeed() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        jobScope.launch {
            runCatching { client.call { client.communityApi.feed() } }
                .onSuccess { list -> _state.update { it.copy(feed = list) } }
        }
    }

    fun createPost(content: String, onDone: (String?) -> Unit = {}) {
        val text = content.trim()
        if (text.isEmpty()) return
        val client = api ?: return onDone("This build has no Community server configured.")
        val jobScope = scope ?: return onDone("Community is not ready yet.")
        jobScope.launch {
            _state.update { it.copy(error = null) }
            try {
                client.call {
                    client.communityApi.createPost(
                        CommunityPostRequest(UUID.randomUUID().toString(), text, "update"),
                    )
                }
                val list = client.call { client.communityApi.feed() }
                reloadBootstrap(client)
                _state.update { it.copy(feed = list, notice = "Post shared.") }
                onDone(null)
            } catch (e: Throwable) {
                val message = messageFor(e)
                _state.update { it.copy(error = message) }
                onDone(message)
            }
        }
    }

    fun toggleLike(post: CommunityPostDto) = action { client ->
        val result = client.call {
            client.communityApi.likePost(post.id, CommunityLikeRequest(!post.liked))
        }
        _state.update { s ->
            s.copy(
                feed = s.feed.map { item ->
                    if (item.id == post.id) {
                        item.copy(liked = result.liked, likeCount = result.likeCount, commentCount = result.commentCount)
                    } else {
                        item
                    }
                },
            )
        }
    }

    // MARK: - Notifications

    fun loadNotifications() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        jobScope.launch {
            _state.update { it.copy(notificationsLoading = true) }
            try {
                val list = client.call { client.communityApi.notifications() }
                _state.update { it.copy(notificationsLoading = false, notifications = list) }
            } catch (e: Throwable) {
                _state.update { it.copy(notificationsLoading = false, error = messageFor(e)) }
            }
        }
    }

    fun markNotificationsRead() = action { client ->
        client.call { client.communityApi.markNotificationsRead(CommunityReadRequest()) }
        val list = client.call { client.communityApi.notifications() }
        _state.update { it.copy(notifications = list) }
        reloadBootstrap(client)
    }

    // MARK: - Profile, area, gyms

    fun saveProfile(
        profile: CommunityProfileRequest,
        preferences: CommunityPreferencesRequest,
        onDone: (String?) -> Unit,
    ) {
        val client = api ?: return onDone("This build has no Community server configured.")
        val jobScope = scope ?: return onDone("Community is not ready yet.")
        jobScope.launch {
            _state.update { it.copy(busy = true, error = null, notice = null) }
            try {
                client.call { client.communityApi.saveProfile(profile) }
                client.call { client.communityApi.savePreferences(preferences) }
                reloadBootstrap(client)
                _state.update { it.copy(busy = false, notice = "Community profile saved.") }
                onDone(null)
            } catch (e: Throwable) {
                val message = messageFor(e)
                _state.update { it.copy(busy = false, error = message) }
                onDone(message)
            }
        }
    }

    fun setArea(city: String, area: String) = action { client ->
        client.call { client.communityApi.setArea(CommunityAreaRequest(city, area)) }
        reloadBootstrap(client)
        _state.update { it.copy(notice = "Area saved.") }
    }

    fun setGymQuery(value: String) = _state.update { it.copy(gymQuery = value) }

    fun setGymCity(value: String) = _state.update { it.copy(gymCity = value) }

    fun searchGyms() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        val current = _state.value
        if (current.gymSearching) return
        val query = current.gymQuery.trim().takeIf { it.isNotEmpty() }
        val city = current.gymCity.trim().takeIf { it.isNotEmpty() }
        jobScope.launch {
            _state.update { it.copy(gymSearching = true, gymError = null, gymSearched = false) }
            try {
                val results = client.call { client.communityApi.searchGyms(query, city, 20) }
                _state.update { it.copy(gymSearching = false, gymResults = results, gymSearched = true) }
                loadProviderStatus(client)
            } catch (e: Throwable) {
                _state.update { it.copy(gymSearching = false, gymSearched = true, gymError = messageFor(e)) }
            }
        }
    }

    fun joinGym(gymId: String) = action { client ->
        val primary = _state.value.bootstrap?.membership == null
        client.call { client.communityApi.joinGym(gymId, CommunityJoinGymRequest(isPrimary = primary)) }
        reloadBootstrap(client)
        _state.update { it.copy(notice = "Gym added to your profile.") }
    }

    fun removeMembership(membershipId: String) = action { client ->
        client.call { client.communityApi.removeMembership(membershipId) }
        reloadBootstrap(client)
        _state.update { it.copy(notice = "Gym removed from your profile.") }
    }

    fun createGym(name: String, city: String, area: String, country: String, onDone: (String?) -> Unit) {
        val client = api ?: return onDone("This build has no Community server configured.")
        val jobScope = scope ?: return onDone("Community is not ready yet.")
        jobScope.launch {
            _state.update { it.copy(busy = true, error = null, notice = null) }
            try {
                val created = client.call {
                    client.communityApi.createGym(
                        CommunityGymRequest(
                            name = name.trim(),
                            city = city.trim(),
                            area = area.trim().takeIf { it.isNotEmpty() },
                            country = country.trim().takeIf { it.isNotEmpty() },
                        ),
                    )
                }
                // The submitter can use their own gym while it awaits review.
                runCatching {
                    client.call { client.communityApi.joinGym(created.id, CommunityJoinGymRequest()) }
                }
                reloadBootstrap(client)
                _state.update {
                    it.copy(busy = false, notice = "Gym submitted and added to your profile. It will be reviewed before other members can join.")
                }
                if (_state.value.gymSearched) searchGyms()
                onDone(null)
            } catch (e: Throwable) {
                val message = messageFor(e)
                _state.update { it.copy(busy = false, error = message) }
                onDone(message)
            }
        }
    }

    // MARK: - Realtime

    /** Opens the authenticated stream only while Community is on screen. */
    fun startRealtime() {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null || realtime != null) return
        val stream = CommunityRealtime(
            baseUrl = client.baseUrl,
            storedToken = { client.tokenStore.accessToken() },
            refreshToken = {
                // /me goes through the authenticator, which rotates an expired
                // access token. A rejected session clears the stored tokens.
                client.call { client.authApi.me() }
                client.tokenStore.accessToken()
                    ?: throw ApiException(401, "unauthorized", "Your session expired. Sign in again.")
            },
            onSignal = { scheduleRealtimeRefresh() },
            onConnected = { scheduleRealtimeRefresh() },
            onSessionExpired = {
                jobScope.launch {
                    stopRealtime()
                    _state.update { it.copy(error = "Your session expired. Sign in again.") }
                    onSessionExpired?.invoke()
                }
            },
        )
        realtime = stream
        stream.start(jobScope)
    }

    fun stopRealtime() {
        realtimeRefresh?.cancel()
        realtimeRefresh = null
        realtime?.stop()
        realtime = null
    }

    private fun scheduleRealtimeRefresh() {
        val jobScope = scope ?: return
        if (userId == null) return
        realtimeRefresh?.cancel()
        realtimeRefresh = jobScope.launch {
            delay(350)
            refreshFromServer()
        }
    }

    /** Re-reads server state after a realtime signal. Payloads are never trusted directly. */
    private suspend fun refreshFromServer() {
        val client = api ?: return
        val sessionUser = userId ?: return
        val boot = runCatching { client.call { client.communityApi.bootstrap() } }.getOrNull() ?: return
        if (userId != sessionUser) return
        val feedList = runCatching { client.call { client.communityApi.feed() } }.getOrNull()
        val connectionList = runCatching { client.call { client.communityApi.connections() } }.getOrNull()
        val conversationList = runCatching { client.call { client.communityApi.conversations() } }.getOrNull()
        val notificationList = runCatching { client.call { client.communityApi.notifications() } }.getOrNull()
        val active = _state.value.activeConversation
        var activeMessages: List<CommunityMessageDto>? = null
        if (active != null) {
            activeMessages = runCatching {
                client.call { client.communityApi.messages(active.conversationId) }
            }.getOrNull()
            runCatching { client.call { client.communityApi.markConversationRead(active.conversationId) } }
        }
        if (userId != sessionUser) return
        _state.update { s ->
            val sameThread = active != null && s.activeConversation?.conversationId == active.conversationId
            s.copy(
                bootstrap = boot,
                feed = feedList ?: s.feed,
                connections = connectionList ?: s.connections,
                conversations = conversationList ?: s.conversations,
                notifications = notificationList ?: s.notifications,
                discover = withConnectionStatuses(s.discover, connectionList),
                messages = if (sameThread && activeMessages != null) activeMessages.asReversed() else s.messages,
            )
        }
    }

    private fun withConnectionStatuses(
        discover: List<CommunityMemberDto>,
        connections: List<CommunityConnectionDto>?,
    ): List<CommunityMemberDto> {
        if (connections == null || discover.isEmpty()) return discover
        val byUser = connections.associateBy { it.userId }
        return discover.map { member ->
            val connection = byUser[member.userId]
            val status = when {
                connection == null ->
                    if (member.connectionStatus == "accepted" ||
                        member.connectionStatus == "pending_sent" ||
                        member.connectionStatus == "pending_received"
                    ) {
                        "none"
                    } else {
                        member.connectionStatus
                    }
                connection.isAccepted -> "accepted"
                connection.isPending && connection.isIncoming -> "pending_received"
                connection.isPending -> "pending_sent"
                else -> "none"
            }
            if (status == member.connectionStatus) member else member.copy(connectionStatus = status)
        }
    }

    // MARK: - Internals

    private fun action(block: suspend (ApiClient) -> Unit) {
        val client = api ?: return
        val jobScope = scope ?: return
        if (userId == null) return
        jobScope.launch {
            _state.update { it.copy(error = null) }
            try {
                block(client)
            } catch (e: Throwable) {
                _state.update {
                    it.copy(
                        error = messageFor(e),
                        busy = false,
                        loading = false,
                        discoverLoading = false,
                        connectionsLoading = false,
                        conversationsLoading = false,
                        messagesLoading = false,
                        notificationsLoading = false,
                        gymSearching = false,
                    )
                }
            }
        }
    }

    private suspend fun reloadBootstrap(client: ApiClient) {
        val boot = client.call { client.communityApi.bootstrap() }
        _state.update { it.copy(bootstrap = boot) }
    }

    private suspend fun reloadConnections(client: ApiClient) {
        val list = client.call { client.communityApi.connections() }
        _state.update { it.copy(connections = list) }
    }

    private suspend fun reloadConversations(client: ApiClient) {
        val list = client.call { client.communityApi.conversations() }
        _state.update { it.copy(conversations = list) }
    }

    private suspend fun loadProviderStatus(client: ApiClient) {
        if (_state.value.gymProvider != null) return
        runCatching { client.communityApi.gymProvider() }
            .onSuccess { status -> _state.update { it.copy(gymProvider = status) } }
    }

    private fun messageFor(error: Throwable): String = when (error) {
        is ApiException -> when {
            error.isNetwork -> "The Community server could not be reached. Check your connection and try again."
            error.isEmailNotVerified -> "Confirm your email address with the six-digit code before using Community."
            else -> error.message
        }
        // Never surface raw decoder or runtime messages in the UI.
        else -> "Something went wrong. Try again."
    }

    companion object {
        fun sameConversationForConnection(connection: CommunityConnectionDto): CommunityConversationDto? {
            val conversationId = connection.conversationId ?: return null
            return CommunityConversationDto(
                conversationId = conversationId,
                connectionId = connection.connectionId,
                userId = connection.userId,
                username = connection.username,
                displayName = connection.displayName,
                avatarUrl = connection.avatarUrl,
            )
        }
    }
}

/** Keeps the bootstrap type visible to callers that only import the controller. */
typealias CommunityBootstrap = CommunityBootstrapDto
