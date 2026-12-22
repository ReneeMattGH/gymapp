package com.gymapp.android.data.remote

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import retrofit2.http.Body
import retrofit2.http.DELETE
import retrofit2.http.GET
import retrofit2.http.POST
import retrofit2.http.PUT
import retrofit2.http.Path
import retrofit2.http.Query

// MARK: - Requests

@Serializable
data class CommunityProfileRequest(
    val username: String,
    val displayName: String,
    val bio: String? = null,
    val interests: List<String> = emptyList(),
    val categories: List<String> = emptyList(),
    val age: Int? = null,
)

@Serializable
data class CommunityPreferencesRequest(
    val discoverable: Boolean,
    val showGym: Boolean,
    val showArea: Boolean,
    val showCity: Boolean,
    val showCountry: Boolean,
    val nearbyDiscovery: Boolean,
    val globalDiscovery: Boolean,
    val allowConnectionRequests: Boolean,
    val allowMessages: Boolean,
    val notifyConnections: Boolean,
    val notifyMessages: Boolean,
    val notifyComments: Boolean,
    val notifyLikes: Boolean,
)

@Serializable
data class CommunityAreaRequest(val city: String, val area: String)

@Serializable
data class CommunityGymRequest(
    val name: String,
    val city: String,
    val area: String? = null,
    val country: String? = null,
)

@Serializable
data class CommunityJoinGymRequest(
    val isPrimary: Boolean = true,
    val membershipType: String = "member",
    val visibility: String = "members",
)

@Serializable
data class CommunityConnectionRequest(val target: String)

@Serializable
data class CommunityRespondRequest(val accept: Boolean)

@Serializable
data class CommunityMessageRequest(val id: String, val body: String)

@Serializable
data class CommunityPostRequest(
    val id: String,
    val content: String,
    // No default: the shared JSON writer omits defaulted values, and the API requires it.
    val kind: String,
)

@Serializable
data class CommunityLikeRequest(val liked: Boolean)

@Serializable
data class CommunityReadRequest(val ids: List<String>? = null)

// MARK: - Responses

@Serializable
data class CommunityProfileDto(
    @SerialName("user_id") val userId: String,
    val username: String,
    @SerialName("display_name") val displayName: String,
    val bio: String? = null,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    val interests: List<String> = emptyList(),
    @SerialName("workout_categories") val workoutCategories: List<String> = emptyList(),
    @SerialName("achievements_opt_in") val achievementsOptIn: Boolean = false,
    @SerialName("created_at") val createdAt: String? = null,
    @SerialName("updated_at") val updatedAt: String? = null,
)

@Serializable
data class CommunityPreferencesDto(
    @SerialName("user_id") val userId: String = "",
    val discoverable: Boolean = true,
    @SerialName("show_gym") val showGym: Boolean = true,
    @SerialName("show_area") val showArea: Boolean = true,
    @SerialName("show_city") val showCity: Boolean = true,
    @SerialName("show_country") val showCountry: Boolean = true,
    @SerialName("nearby_discovery") val nearbyDiscovery: Boolean = true,
    @SerialName("global_discovery") val globalDiscovery: Boolean = true,
    @SerialName("allow_connection_requests") val allowConnectionRequests: Boolean = true,
    @SerialName("allow_messages") val allowMessages: Boolean = true,
    @SerialName("notify_connections") val notifyConnections: Boolean = true,
    @SerialName("notify_messages") val notifyMessages: Boolean = true,
    @SerialName("notify_comments") val notifyComments: Boolean = true,
    @SerialName("notify_likes") val notifyLikes: Boolean = true,
    val city: String? = null,
    val area: String? = null,
    val country: String? = null,
)

@Serializable
data class CommunityMembershipDto(
    @SerialName("membership_id") val membershipId: String = "",
    @SerialName("membership_type") val membershipType: String = "member",
    @SerialName("is_primary") val isPrimary: Boolean = true,
    val visibility: String = "members",
    @SerialName("gym_id") val gymId: String,
    @SerialName("gym_name") val gymName: String,
    val address: String? = null,
    val city: String? = null,
    val area: String? = null,
    val state: String? = null,
    val country: String? = null,
    @SerialName("verification_status") val verificationStatus: String = "pending",
) {
    val locationText: String
        get() = listOfNotNull(area, city, state, country)
            .filter { it.isNotBlank() }
            .distinct()
            .joinToString(", ")

    val statusTitle: String
        get() = when (verificationStatus) {
            "verified" -> "Verified"
            "imported" -> "Directory listing"
            else -> "Awaiting review"
        }
}

@Serializable
data class CommunityAreaDto(
    val city: String,
    val area: String,
    @SerialName("nearby_group") val nearbyGroup: String = "",
)

@Serializable
data class CommunityMemberDto(
    @SerialName("user_id") val userId: String,
    val username: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    val bio: String? = null,
    val interests: List<String> = emptyList(),
    @SerialName("workout_categories") val workoutCategories: List<String> = emptyList(),
    @SerialName("gym_name") val gymName: String? = null,
    val area: String? = null,
    val city: String? = null,
    val region: String? = null,
    val country: String? = null,
    @SerialName("connection_status") val connectionStatus: String = "none",
) {
    val locationText: String
        get() = listOfNotNull(gymName, area, city, country)
            .filter { it.isNotBlank() }
            .distinct()
            .joinToString(" · ")
}

@Serializable
data class CommunityConnectionDto(
    @SerialName("connection_id") val connectionId: String,
    @SerialName("user_id") val userId: String,
    val username: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    val status: String = "pending",
    val direction: String = "sent",
    @SerialName("conversation_id") val conversationId: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
) {
    val isPending: Boolean get() = status == "pending"
    val isAccepted: Boolean get() = status == "accepted"
    val isIncoming: Boolean get() = direction == "received"
}

@Serializable
data class CommunityIncomingRequestDto(
    @SerialName("connection_id") val connectionId: String,
    @SerialName("user_id") val userId: String,
    val username: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
)

@Serializable
data class CommunityConnectionResultDto(
    @SerialName("connection_id") val connectionId: String = "",
    val status: String = "",
    @SerialName("conversation_id") val conversationId: String? = null,
)

@Serializable
data class CommunityConversationDto(
    @SerialName("conversation_id") val conversationId: String,
    @SerialName("connection_id") val connectionId: String = "",
    @SerialName("user_id") val userId: String,
    val username: String,
    @SerialName("display_name") val displayName: String,
    @SerialName("avatar_url") val avatarUrl: String? = null,
    @SerialName("last_message") val lastMessage: String? = null,
    @SerialName("last_message_at") val lastMessageAt: String? = null,
    @SerialName("unread_count") val unreadCount: Int = 0,
    val muted: Boolean = false,
)

@Serializable
data class CommunityMessageDto(
    val id: String,
    @SerialName("conversation_id") val conversationId: String = "",
    @SerialName("sender_id") val senderId: String,
    val body: String,
    @SerialName("created_at") val createdAt: String? = null,
)

@Serializable
data class CommunityMessageSendResultDto(
    val id: String = "",
    @SerialName("created_at") val createdAt: String? = null,
    val duplicate: Boolean = false,
)

@Serializable
data class CommunityPostDto(
    val id: String,
    @SerialName("author_id") val authorId: String,
    val username: String = "",
    @SerialName("display_name") val displayName: String = "",
    @SerialName("avatar_url") val avatarUrl: String? = null,
    val content: String,
    val kind: String = "update",
    @SerialName("achievement_label") val achievementLabel: String? = null,
    @SerialName("like_count") val likeCount: Int = 0,
    @SerialName("comment_count") val commentCount: Int = 0,
    val liked: Boolean = false,
    @SerialName("is_own") val isOwn: Boolean = false,
    @SerialName("created_at") val createdAt: String? = null,
)

@Serializable
data class CommunityPostCreatedDto(
    val id: String = "",
    @SerialName("created_at") val createdAt: String? = null,
)

@Serializable
data class CommunityLikeResultDto(
    val liked: Boolean = false,
    @SerialName("like_count") val likeCount: Int = 0,
    @SerialName("comment_count") val commentCount: Int = 0,
)

@Serializable
data class CommunityNotificationDto(
    val id: String,
    val kind: String = "",
    @SerialName("actor_id") val actorId: String? = null,
    @SerialName("actor_username") val actorUsername: String? = null,
    @SerialName("actor_display_name") val actorDisplayName: String? = null,
    @SerialName("actor_avatar_url") val actorAvatarUrl: String? = null,
    @SerialName("entity_id") val entityId: String? = null,
    @SerialName("post_id") val postId: String? = null,
    val body: String,
    @SerialName("read_at") val readAt: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
)

@Serializable
data class CommunityGymDto(
    val id: String,
    val name: String,
    val address: String? = null,
    val city: String? = null,
    val state: String? = null,
    val country: String? = null,
    @SerialName("country_code") val countryCode: String? = null,
    val area: String? = null,
    @SerialName("verification_status") val verificationStatus: String = "pending",
    @SerialName("member_count") val memberCount: Int = 0,
) {
    val locationText: String
        get() = listOfNotNull(area, city, state, country)
            .filter { it.isNotBlank() }
            .distinct()
            .joinToString(", ")

    val statusTitle: String
        get() = when (verificationStatus) {
            "verified" -> "Verified"
            "imported" -> "Directory listing"
            else -> "Awaiting review"
        }
}

@Serializable
data class CommunityGymCreatedDto(
    val id: String = "",
    val status: String = "pending",
    val created: Boolean = true,
)

@Serializable
data class CommunityGymProviderDto(
    val configured: Boolean = false,
    val name: String? = null,
    val reason: String? = null,
)

@Serializable
data class CommunityBootstrapDto(
    val profile: CommunityProfileDto? = null,
    val preferences: CommunityPreferencesDto? = null,
    val membership: CommunityMembershipDto? = null,
    val memberships: List<CommunityMembershipDto> = emptyList(),
    @SerialName("is_admin") val isAdmin: Boolean = false,
    val suspended: Boolean = false,
    @SerialName("members_at_gym") val membersAtGym: Int = 0,
    @SerialName("nearby_members") val nearbyMembers: Int = 0,
    @SerialName("incoming_request_count") val incomingRequestCount: Int = 0,
    @SerialName("unread_notifications") val unreadNotifications: Int = 0,
    @SerialName("unread_messages") val unreadMessages: Int = 0,
    val suggestions: List<CommunityMemberDto> = emptyList(),
    val nearby: List<CommunityMemberDto> = emptyList(),
    @SerialName("incoming_requests") val incomingRequests: List<CommunityIncomingRequestDto> = emptyList(),
    val connections: List<CommunityConnectionDto> = emptyList(),
    val feed: List<CommunityPostDto> = emptyList(),
    val areas: List<CommunityAreaDto> = emptyList(),
)

@Serializable
data class CommunityAvatarDto(@SerialName("avatar_url") val avatarUrl: String = "")

interface CommunityApi {
    @GET("api/v1/community/bootstrap")
    suspend fun bootstrap(): CommunityBootstrapDto

    @PUT("api/v1/community/profile")
    suspend fun saveProfile(@Body body: CommunityProfileRequest): CommunityProfileDto

    @PUT("api/v1/community/preferences")
    suspend fun savePreferences(@Body body: CommunityPreferencesRequest): CommunityPreferencesDto

    @PUT("api/v1/community/area")
    suspend fun setArea(@Body body: CommunityAreaRequest)

    @GET("api/v1/community/gyms/provider")
    suspend fun gymProvider(): CommunityGymProviderDto

    @GET("api/v1/community/gyms")
    suspend fun searchGyms(
        @Query("q") query: String?,
        @Query("city") city: String?,
        @Query("limit") limit: Int = 20,
    ): List<CommunityGymDto>

    @POST("api/v1/community/gyms")
    suspend fun createGym(@Body body: CommunityGymRequest): CommunityGymCreatedDto

    @POST("api/v1/community/gyms/{id}/join")
    suspend fun joinGym(@Path("id") id: String, @Body body: CommunityJoinGymRequest)

    @DELETE("api/v1/community/gyms/membership/{id}")
    suspend fun removeMembership(@Path("id") id: String)

    @GET("api/v1/community/discover")
    suspend fun discover(
        @Query("scope") scope: String,
        @Query("q") query: String?,
        @Query("limit") limit: Int,
        @Query("offset") offset: Int,
    ): List<CommunityMemberDto>

    @GET("api/v1/community/connections")
    suspend fun connections(): List<CommunityConnectionDto>

    @POST("api/v1/community/connections")
    suspend fun sendConnection(@Body body: CommunityConnectionRequest): CommunityConnectionResultDto

    @POST("api/v1/community/connections/{id}/respond")
    suspend fun respondToConnection(
        @Path("id") id: String,
        @Body body: CommunityRespondRequest,
    ): CommunityConnectionResultDto

    @DELETE("api/v1/community/connections/{id}")
    suspend fun removeConnection(@Path("id") id: String)

    @GET("api/v1/community/conversations")
    suspend fun conversations(): List<CommunityConversationDto>

    @GET("api/v1/community/conversations/{id}/messages")
    suspend fun messages(
        @Path("id") id: String,
        @Query("limit") limit: Int = 50,
    ): List<CommunityMessageDto>

    @POST("api/v1/community/conversations/{id}/messages")
    suspend fun sendMessage(
        @Path("id") id: String,
        @Body body: CommunityMessageRequest,
    ): CommunityMessageSendResultDto

    @POST("api/v1/community/conversations/{id}/read")
    suspend fun markConversationRead(@Path("id") id: String)

    @GET("api/v1/community/feed")
    suspend fun feed(
        @Query("filter") filter: String = "all",
        @Query("limit") limit: Int = 20,
        @Query("offset") offset: Int = 0,
    ): List<CommunityPostDto>

    @POST("api/v1/community/posts")
    suspend fun createPost(@Body body: CommunityPostRequest): CommunityPostCreatedDto

    @POST("api/v1/community/posts/{id}/like")
    suspend fun likePost(@Path("id") id: String, @Body body: CommunityLikeRequest): CommunityLikeResultDto

    @GET("api/v1/community/notifications")
    suspend fun notifications(@Query("limit") limit: Int = 30): List<CommunityNotificationDto>

    @POST("api/v1/community/notifications/read")
    suspend fun markNotificationsRead(@Body body: CommunityReadRequest)
}
