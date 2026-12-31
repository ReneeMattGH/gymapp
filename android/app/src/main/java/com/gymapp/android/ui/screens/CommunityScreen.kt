package com.gymapp.android.ui.screens

import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.shape.CircleShape
import com.gymapp.android.ui.components.SegmentedControl
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.gymapp.android.community.CommunityController
import com.gymapp.android.community.CommunityUiState
import com.gymapp.android.data.remote.AccountUser
import com.gymapp.android.data.remote.CommunityConnectionDto
import com.gymapp.android.data.remote.CommunityConversationDto
import com.gymapp.android.data.remote.CommunityMemberDto
import com.gymapp.android.data.remote.CommunityMessageDto
import com.gymapp.android.data.remote.CommunityPostDto
import com.gymapp.android.data.remote.CommunityPreferencesRequest
import com.gymapp.android.data.remote.CommunityProfileRequest
import com.gymapp.android.store.FormaUiState
import com.gymapp.android.store.FormaViewModel
import com.gymapp.android.ui.components.CardStyle
import com.gymapp.android.ui.components.ErrorBanner
import com.gymapp.android.ui.components.FormaCard
import com.gymapp.android.ui.components.FormaChip
import com.gymapp.android.ui.components.FormaEmptyState
import com.gymapp.android.ui.components.FormaIcon
import com.gymapp.android.ui.components.FormaTextField
import com.gymapp.android.ui.components.FormaTextEditor
import com.gymapp.android.ui.components.FormaToggle
import com.gymapp.android.ui.components.KeyValueRow
import com.gymapp.android.ui.components.LoadingCard
import com.gymapp.android.ui.components.NoticeBanner
import com.gymapp.android.ui.components.Overline
import com.gymapp.android.ui.components.PageHeading
import com.gymapp.android.ui.components.PrimaryButton
import com.gymapp.android.ui.components.ProfileAvatar
import com.gymapp.android.ui.components.SecondaryButton
import com.gymapp.android.ui.components.SectionHeader
import com.gymapp.android.ui.components.StatTile
import com.gymapp.android.ui.components.SubScreenHeader
import com.gymapp.android.ui.components.TagLabel
import com.gymapp.android.ui.components.TextButton
import com.gymapp.android.ui.components.formaClickable
import com.gymapp.android.ui.components.tabBarClearance
import com.gymapp.android.ui.theme.FormaTheme
import com.gymapp.android.ui.theme.Radius
import com.gymapp.android.ui.theme.Spacing
import com.gymapp.android.ui.theme.bodyFont
import com.gymapp.android.ui.theme.displayFont

private enum class CommunitySection(val title: String) {
    HOME("Home"),
    DISCOVER("Discover"),
    CONNECTIONS("Connections"),
    MESSAGES("Messages"),
}

private sealed interface CommunityOverlay {
    data object None : CommunityOverlay
    data object ProfileEditor : CommunityOverlay
    data object Gym : CommunityOverlay
    data object Notifications : CommunityOverlay
    data class Thread(val conversation: CommunityConversationDto) : CommunityOverlay
}

private val DISCOVER_SCOPES = listOf(
    "global" to "Global",
    "gym" to "Gym",
    "city" to "City",
    "area" to "Area",
    "country" to "Country",
)

private val INTEREST_OPTIONS = listOf(
    "Strength", "Running", "Powerlifting", "Bodybuilding", "Weight loss",
    "Mobility", "CrossFit", "Yoga", "Cycling", "Swimming",
)

private val CATEGORY_OPTIONS = listOf(
    "Strength", "Cardio", "Mobility", "HIIT", "Powerlifting", "Bodybuilding",
    "Calisthenics", "Yoga",
)

@Composable
fun CommunityScreen(
    model: FormaViewModel,
    state: FormaUiState,
    onOpenAccount: () -> Unit,
    notificationsRequested: Boolean = false,
    onNotificationsShown: () -> Unit = {},
) {
    val community by model.community.state.collectAsStateWithLifecycle()
    val account = state.account
    var section by remember { mutableStateOf(CommunitySection.HOME) }
    var overlay by remember { mutableStateOf<CommunityOverlay>(CommunityOverlay.None) }

    val verifiedAccount = account?.takeIf { it.emailVerified }

    LaunchedEffect(verifiedAccount?.id) {
        if (verifiedAccount != null) {
            model.community.refresh()
            model.community.loadConnections()
            model.community.loadConversations()
        }
    }

    LaunchedEffect(notificationsRequested, verifiedAccount?.id) {
        if (!notificationsRequested || verifiedAccount == null) return@LaunchedEffect
        overlay = CommunityOverlay.Notifications
        onNotificationsShown()
    }

    LaunchedEffect(section, verifiedAccount?.id) {
        if (verifiedAccount == null) return@LaunchedEffect
        when (section) {
            CommunitySection.HOME -> {
                model.community.loadFeed()
                model.community.loadNotifications()
            }
            CommunitySection.DISCOVER -> if (!community.discoverLoaded) model.community.loadDiscover(true)
            CommunitySection.CONNECTIONS -> model.community.loadConnections()
            CommunitySection.MESSAGES -> model.community.loadConversations()
        }
    }

    // Realtime is open only while Community is visible and the app is started.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, verifiedAccount?.id) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> if (verifiedAccount != null) model.community.startRealtime()
                Lifecycle.Event.ON_STOP -> model.community.stopRealtime()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            model.community.stopRealtime()
        }
    }

    BackHandler(enabled = overlay !is CommunityOverlay.None) {
        if (overlay is CommunityOverlay.Thread) model.community.closeConversation()
        overlay = CommunityOverlay.None
    }

    val closeOverlay = {
        if (overlay is CommunityOverlay.Thread) model.community.closeConversation()
        overlay = CommunityOverlay.None
    }

    when {
        !state.accountConfigured -> CommunityGate(
            icon = "network.slash",
            title = "Community needs the Elha backend",
            body = "This build has no backend address, so there is no server to load real members from. Plans, workouts and reminders still work on this device.",
        )

        account == null -> CommunityGate(
            icon = "person.2",
            title = "Sign in to join Community",
            body = "Community shows only real registered accounts. Sign in or create a Elha account to find members at your gym or in your area.",
            actionTitle = "Open account",
            onAction = onOpenAccount,
        )

        !account.emailVerified -> CommunityGate(
            icon = "envelope.badge",
            title = "Confirm your email first",
            body = "Community needs a verified email address. Enter the six-digit code from your inbox to continue.",
            actionTitle = "Enter verification code",
            onAction = onOpenAccount,
        )

        overlay !is CommunityOverlay.None -> Box(Modifier.padding(bottom = tabBarClearance(extra = 0.dp))) {
            when (val open = overlay) {
                is CommunityOverlay.ProfileEditor -> ProfileEditorScreen(
                    model = model,
                    community = community,
                    account = account,
                    localAge = state.profile?.age ?: 25,
                    onClose = closeOverlay,
                )

                is CommunityOverlay.Gym -> GymPickerScreen(
                    model = model,
                    community = community,
                    onClose = closeOverlay,
                )

                is CommunityOverlay.Notifications -> NotificationsScreen(
                    model = model,
                    community = community,
                    onClose = closeOverlay,
                )

                is CommunityOverlay.Thread -> ConversationThreadScreen(
                    model = model,
                    state = state,
                    conversation = open.conversation,
                    onClose = closeOverlay,
                )

                CommunityOverlay.None -> Unit
            }
        }

        else -> CommunityMain(
            model = model,
            community = community,
            section = section,
            onSectionChange = { section = it },
            onEditProfile = { overlay = CommunityOverlay.ProfileEditor },
            onOpenGym = { overlay = CommunityOverlay.Gym },
            onOpenNotifications = { overlay = CommunityOverlay.Notifications },
            onOpenConversation = { overlay = CommunityOverlay.Thread(it) },
        )
    }
}

// MARK: - Gate

@Composable
private fun CommunityGate(
    icon: String,
    title: String,
    body: String,
    actionTitle: String? = null,
    onAction: (() -> Unit)? = null,
) {
    val colors = FormaTheme.colors
    Column(
        Modifier
            .fillMaxSize()
            .statusBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Spacing.xl)
            .padding(top = Spacing.md, bottom = tabBarClearance()),
        verticalArrangement = Arrangement.spacedBy(Spacing.xl),
    ) {
        PageHeading(
            eyebrow = "Community",
            title = "Train together.",
            subtitle = "Find real members who chose the same gym or a nearby area.",
        )
        FormaCard(style = CardStyle.RAISED) {
            FormaIcon(icon, size = 28.dp, tint = colors.accentText)
            Text(title, style = displayFont(20f, FontWeight.SemiBold), color = colors.text)
            Text(body, style = bodyFont(13f), color = colors.textSecondary)
            if (actionTitle != null && onAction != null) {
                PrimaryButton(title = actionTitle, icon = "person.crop.circle", onClick = onAction)
            }
        }
    }
}

// MARK: - Main

@Composable
private fun CommunityMain(
    model: FormaViewModel,
    community: CommunityUiState,
    section: CommunitySection,
    onSectionChange: (CommunitySection) -> Unit,
    onEditProfile: () -> Unit,
    onOpenGym: () -> Unit,
    onOpenNotifications: () -> Unit,
    onOpenConversation: (CommunityConversationDto) -> Unit,
) {
    Column(Modifier.fillMaxSize().statusBarsPadding()) {
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.xl)
                .padding(top = Spacing.md, bottom = tabBarClearance()),
            verticalArrangement = Arrangement.spacedBy(Spacing.xl),
        ) {
            PageHeading(
                eyebrow = "Community",
                title = "Train together.",
                subtitle = "Real members who chose the same gym or area. Discovery uses your saved gym and area, not your live location.",
            )
            SegmentedControl(
                options = CommunitySection.entries.map { it.title },
                selectedIndex = section.ordinal,
                onSelect = { index ->
                    model.community.clearError()
                    model.community.clearNotice()
                    onSectionChange(CommunitySection.entries[index])
                },
            )
            community.notice?.let { NoticeBanner(message = it, icon = "checkmark.seal", accent = true) }
            community.error?.let { ErrorBanner(message = it) }

            when (section) {
                CommunitySection.HOME -> CommunityHomeSection(
                    model = model,
                    community = community,
                    onEditProfile = onEditProfile,
                    onOpenGym = onOpenGym,
                    onOpenNotifications = onOpenNotifications,
                )
                CommunitySection.DISCOVER -> CommunityDiscoverSection(model = model, community = community)
                CommunitySection.CONNECTIONS -> CommunityConnectionsSection(
                    model = model,
                    community = community,
                    onOpenConversation = onOpenConversation,
                )
                CommunitySection.MESSAGES -> CommunityMessagesSection(
                    model = model,
                    community = community,
                    onOpenConversation = onOpenConversation,
                )
            }
        }
    }
}

// MARK: - Home

@Composable
private fun CommunityHomeSection(
    model: FormaViewModel,
    community: CommunityUiState,
    onEditProfile: () -> Unit,
    onOpenGym: () -> Unit,
    onOpenNotifications: () -> Unit,
) {
    val colors = FormaTheme.colors
    val boot = community.bootstrap
    if (boot == null) {
        if (community.loading) {
            LoadingCard(label = "Loading your community")
        } else {
            ErrorBanner(
                message = community.error ?: "Community could not be loaded.",
                retry = { model.community.refresh() },
            )
        }
        return
    }

    if (boot.suspended) {
        NoticeBanner(
            message = "Community access for this account is paused. You can still read your data, but posting, connecting and messaging are blocked by the server.",
            icon = "hand.raised.fill",
        )
    }

    // Profile
    val profile = boot.profile
    if (profile == null) {
        FormaCard(style = CardStyle.ACCENT) {
            Overline(text = "Your profile")
            Text("Create your Community profile", style = displayFont(22f, FontWeight.Bold), color = colors.text)
            Text(
                "Add a display name and a few interests so members know who they are connecting with.",
                style = bodyFont(13f),
                color = colors.textSecondary,
            )
            PrimaryButton(title = "Create profile", icon = "person.badge.plus", onClick = onEditProfile)
        }
    } else {
        FormaCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Overline(text = "Your Community profile")
                Spacer(Modifier.weight(1f))
                if (boot.preferences?.discoverable == false) {
                    TagLabel(text = "Hidden", color = colors.warning)
                } else {
                    TagLabel(text = "Discoverable")
                }
            }
            Text(profile.displayName, style = displayFont(22f, FontWeight.Bold), color = colors.text)
            Text("@${profile.username}", style = bodyFont(12.5f), color = colors.textSecondary)
            profile.bio?.takeIf { it.isNotBlank() }?.let { bio ->
                Text(bio, style = bodyFont(13f), color = colors.textSecondary)
            }
            if (profile.interests.isNotEmpty()) {
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    profile.interests.take(8).forEach { interest -> TagLabel(text = interest, color = colors.textSecondary) }
                }
            }
            SecondaryButton(title = "Edit profile", icon = "pencil", onClick = onEditProfile)
        }
    }

    // Gym and area
    FormaCard {
        Overline(text = "Gym & area")
        val membership = boot.membership
        if (membership != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(38.dp).clip(RoundedCornerShape(11.dp)).background(colors.accentSoft),
                    contentAlignment = Alignment.Center,
                ) {
                    FormaIcon("mappin.and.ellipse", size = 16.dp, tint = colors.accentText)
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(membership.gymName, style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
                    if (membership.locationText.isNotBlank()) {
                        Text(membership.locationText, style = bodyFont(11.5f), color = colors.textTertiary)
                    }
                }
                TagLabel(
                    text = membership.statusTitle,
                    color = if (membership.verificationStatus == "verified") colors.accentText else colors.warning,
                )
            }
        } else {
            Text("No gym chosen yet", style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
            Text(
                "Pick a gym or an area so nearby members can find you. Choosing a gym does not announce attendance.",
                style = bodyFont(12f),
                color = colors.textSecondary,
            )
        }
        val areaText = listOfNotNull(boot.preferences?.area, boot.preferences?.city)
            .filter { it.isNotBlank() }
            .joinToString(", ")
        if (areaText.isNotEmpty()) {
            KeyValueRow(label = "Area", value = areaText)
        }
        SecondaryButton(
            title = if (membership == null) "Choose gym or area" else "Manage gym & area",
            icon = "mappin",
            onClick = onOpenGym,
        )
    }

    // Counts
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.sm)) {
        StatTile(
            value = "${boot.connections.size}",
            label = "Connections",
            modifier = Modifier.weight(1f),
        )
        StatTile(
            value = "${boot.incomingRequestCount}",
            label = "Requests",
            modifier = Modifier.weight(1f),
        )
        StatTile(
            value = "${boot.unreadNotifications + boot.unreadMessages}",
            label = "Unread",
            modifier = Modifier.weight(1f),
        )
    }

    FormaCard(modifier = Modifier.formaClickable(onClick = onOpenNotifications)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.md)) {
            Box(
                Modifier.size(38.dp).clip(RoundedCornerShape(11.dp)).background(colors.accentSoft),
                contentAlignment = Alignment.Center,
            ) {
                FormaIcon("bell", size = 16.dp, tint = colors.accentText)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Notifications", style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
                Text(
                    if (boot.unreadNotifications > 0) "${boot.unreadNotifications} unread" else "All caught up",
                    style = bodyFont(11.5f),
                    color = colors.textTertiary,
                )
            }
            FormaIcon("chevron.right", size = 11.dp, tint = colors.textTertiary)
        }
    }

    // Suggestions
    SectionHeader(title = "People you can meet")
    if (boot.suggestions.isEmpty()) {
        Text(
            "No matching members yet. Add your gym or area, then open Discover to search worldwide.",
            style = bodyFont(12.5f),
            color = colors.textSecondary,
        )
    } else {
        boot.suggestions.forEach { member ->
            MemberCard(member = member) {
                ConnectAction(model = model, member = member)
            }
        }
    }

    // Feed
    SectionHeader(title = "Community feed")
    FeedComposer(model = model)
    val posts = community.feed.ifEmpty { boot.feed }
    if (posts.isEmpty()) {
        Text(
            "No posts yet. Share an update with the community.",
            style = bodyFont(12.5f),
            color = colors.textSecondary,
        )
    } else {
        posts.take(8).forEach { post ->
            PostCard(post = post, onLike = { model.community.toggleLike(post) })
        }
    }
}

@Composable
private fun ConnectAction(model: FormaViewModel, member: CommunityMemberDto) {
    val colors = FormaTheme.colors
    when (member.connectionStatus) {
        "none" -> TextButton(title = "Connect") { model.community.sendConnection(member.userId) }
        "pending_sent" -> TagLabel(text = "Request sent", color = colors.textSecondary)
        "pending_received" -> TagLabel(text = "Wants to connect")
        "accepted" -> TagLabel(text = "Connected")
        "blocked" -> TagLabel(text = "Unavailable", color = colors.textTertiary)
        else -> TagLabel(text = "Pending", color = colors.textSecondary)
    }
}

@Composable
private fun MemberCard(member: CommunityMemberDto, trailing: @Composable () -> Unit = {}) {
    val colors = FormaTheme.colors
    FormaCard {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.md),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            ProfileAvatar(name = member.displayName, size = 52.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(member.displayName, style = displayFont(16f, FontWeight.SemiBold), color = colors.text)
                val detail = buildString {
                    append("@${member.username}")
                    if (member.locationText.isNotBlank()) append(" · ${member.locationText}")
                }
                Text(
                    detail,
                    style = bodyFont(11.5f),
                    color = colors.textTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            trailing()
        }
        member.bio?.takeIf { it.isNotBlank() }?.let { bio ->
            Text(bio, style = bodyFont(12.5f), color = colors.textSecondary)
        }
        if (member.interests.isNotEmpty()) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                member.interests.take(6).forEach { interest -> TagLabel(text = interest, color = colors.textSecondary) }
            }
        }
    }
}

@Composable
private fun FeedComposer(model: FormaViewModel) {
    var draft by remember { mutableStateOf("") }
    FormaCard {
        Overline(text = "Share an update")
        FormaTextField(
            value = draft,
            onValueChange = { draft = it },
            placeholder = "How did training go today?",
            capitalization = KeyboardCapitalization.Sentences,
        )
        SecondaryButton(
            title = "Post update",
            icon = "paperplane",
            isDisabled = draft.trim().isEmpty(),
            onClick = {
                model.community.createPost(draft) { message ->
                    if (message == null) draft = ""
                }
            },
        )
    }
}

@Composable
private fun PostCard(post: CommunityPostDto, onLike: () -> Unit) {
    val colors = FormaTheme.colors
    FormaCard {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
            ProfileAvatar(name = post.displayName, size = 34.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    post.displayName.ifBlank { "@${post.username}" },
                    style = bodyFont(13.5f, FontWeight.SemiBold),
                    color = colors.text,
                )
                Text("@${post.username}", style = bodyFont(11f), color = colors.textTertiary)
            }
            if (post.isOwn) TagLabel(text = "You", color = colors.textSecondary)
        }
        Text(post.content, style = bodyFont(13.5f), color = colors.text)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.lg)) {
            TextButton(
                title = if (post.liked) "Liked · ${post.likeCount}" else "Like · ${post.likeCount}",
                onClick = onLike,
            )
            Text("${post.commentCount} comments", style = bodyFont(12f), color = colors.textTertiary)
        }
    }
}

// MARK: - Discover

@Composable
private fun CommunityDiscoverSection(model: FormaViewModel, community: CommunityUiState) {
    val colors = FormaTheme.colors
    FormaTextField(
        value = community.discoverQuery,
        onValueChange = model.community::setDiscoverQuery,
        placeholder = "Search members by name or username",
        label = "Search members",
        capitalization = KeyboardCapitalization.None,
        imeAction = ImeAction.Done,
        onSubmit = { model.community.loadDiscover(true) },
    )
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
        verticalArrangement = Arrangement.spacedBy(Spacing.sm),
    ) {
        DISCOVER_SCOPES.forEach { (value, label) ->
            FormaChip(
                label = label,
                selected = community.discoverScope == value,
                onClick = { model.community.setDiscoverScope(value) },
            )
        }
    }
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.lg), verticalAlignment = Alignment.CenterVertically) {
        TextButton(title = "Search") { model.community.loadDiscover(true) }
        TextButton(title = "Clear") {
            model.community.setDiscoverQuery("")
            model.community.loadDiscover(true)
        }
    }
    Text(
        "Discovery uses the server's saved gym, city and area records. It never uses live location or exact distance.",
        style = bodyFont(11.5f),
        color = colors.textTertiary,
    )

    when {
        community.discoverLoading && community.discover.isEmpty() -> LoadingCard(label = "Finding members")
        community.discover.isEmpty() -> FormaEmptyState(
            icon = "person.2.slash",
            title = "No matching members",
            message = "No members match this filter yet. Try Global scope, search another name, or add your gym and area so others can find you.",
        )
        else -> {
            community.discover.forEach { member ->
                MemberCard(member = member) {
                    ConnectAction(model = model, member = member)
                }
            }
            if (community.discoverHasMore) {
                SecondaryButton(
                    title = if (community.discoverLoading) "Loading…" else "Load more",
                    icon = "arrow.down",
                    isDisabled = community.discoverLoading,
                    onClick = { model.community.loadDiscover(false) },
                )
            }
        }
    }
}

// MARK: - Connections

@Composable
private fun CommunityConnectionsSection(
    model: FormaViewModel,
    community: CommunityUiState,
    onOpenConversation: (CommunityConversationDto) -> Unit,
) {
    val colors = FormaTheme.colors
    if (community.connectionsLoading && community.connections.isEmpty()) {
        LoadingCard(label = "Loading connections")
        return
    }

    SectionHeader(title = "Incoming requests")
    if (community.incomingRequests.isEmpty()) {
        Text("No incoming requests.", style = bodyFont(12.5f), color = colors.textSecondary)
    } else {
        community.incomingRequests.forEach { connection ->
            ConnectionCard(connection) {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.sm)) {
                    Box(Modifier.weight(1f)) {
                        SecondaryButton(
                            title = "Decline",
                            modifier = Modifier.heightIn(min = 54.dp),
                            onClick = { model.community.respondConnection(connection.connectionId, false) },
                        )
                    }
                    Box(Modifier.weight(1f)) {
                        PrimaryButton(
                            title = "Accept",
                            icon = "checkmark",
                            onClick = { model.community.respondConnection(connection.connectionId, true) },
                        )
                    }
                }
            }
        }
    }

    if (community.sentRequests.isNotEmpty()) {
        SectionHeader(title = "Sent requests")
        community.sentRequests.forEach { connection ->
            ConnectionCard(connection) {
                SecondaryButton(
                    title = "Cancel request",
                    icon = "xmark",
                    onClick = { model.community.removeConnection(connection.connectionId) },
                )
            }
        }
    }

    SectionHeader(title = "Your connections")
    if (community.acceptedConnections.isEmpty()) {
        Text(
            "No connections yet. Find members in Discover and send a request.",
            style = bodyFont(12.5f),
            color = colors.textSecondary,
        )
    } else {
        community.acceptedConnections.forEach { connection ->
            ConnectionCard(connection) {
                Row(horizontalArrangement = Arrangement.spacedBy(Spacing.sm)) {
                    Box(Modifier.weight(1f)) {
                        PrimaryButton(
                            title = "Message",
                            icon = "bubble.left",
                            onClick = {
                                val conversation = CommunityController.sameConversationForConnection(connection)
                                if (conversation != null) {
                                    onOpenConversation(conversation)
                                } else {
                                    model.community.loadConversations()
                                }
                            },
                        )
                    }
                    Box(Modifier.weight(1f)) {
                        SecondaryButton(
                            title = "Remove",
                            destructive = true,
                            modifier = Modifier.heightIn(min = 54.dp),
                            onClick = { model.community.removeConnection(connection.connectionId) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ConnectionCard(connection: CommunityConnectionDto, actions: @Composable () -> Unit) {
    val colors = FormaTheme.colors
    FormaCard {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
            ProfileAvatar(name = connection.displayName, size = 40.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(connection.displayName, style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
                Text("@${connection.username}", style = bodyFont(11.5f), color = colors.textTertiary)
            }
            if (connection.isAccepted) TagLabel(text = "Connected")
        }
        actions()
    }
}

// MARK: - Messages

@Composable
private fun CommunityMessagesSection(
    model: FormaViewModel,
    community: CommunityUiState,
    onOpenConversation: (CommunityConversationDto) -> Unit,
) {
    val colors = FormaTheme.colors
    if (community.conversationsLoading && community.conversations.isEmpty()) {
        LoadingCard(label = "Loading messages")
        return
    }
    if (community.conversations.isEmpty()) {
        FormaEmptyState(
            icon = "bubble.left.and.bubble.right",
            title = "No conversations yet",
            message = "When a connection request is accepted, a private conversation is created here.",
        )
        return
    }
    community.conversations.forEach { conversation ->
        FormaCard(modifier = Modifier.formaClickable { onOpenConversation(conversation) }) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
                ProfileAvatar(name = conversation.displayName, size = 40.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            conversation.displayName,
                            style = bodyFont(14f, FontWeight.SemiBold),
                            color = colors.text,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (conversation.unreadCount > 0) TagLabel(text = "${conversation.unreadCount} new")
                    }
                    Text(
                        conversation.lastMessage ?: "Start the conversation",
                        style = bodyFont(12f),
                        color = colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun ConversationThreadScreen(
    model: FormaViewModel,
    state: FormaUiState,
    conversation: CommunityConversationDto,
    onClose: () -> Unit,
) {
    val community by model.community.state.collectAsStateWithLifecycle()
    val colors = FormaTheme.colors
    val listState = rememberLazyListState()
    var draft by remember { mutableStateOf("") }
    val account = state.account

    LaunchedEffect(conversation.conversationId) {
        model.community.openConversation(conversation)
    }
    LaunchedEffect(community.messages.size) {
        if (community.messages.isNotEmpty()) {
            listState.animateScrollToItem(community.messages.lastIndex)
        }
    }

    fun send() {
        if (draft.isBlank()) return
        model.community.sendMessage(draft)
        draft = ""
    }

    Column(Modifier.fillMaxSize().imePadding()) {
        SubScreenHeader(
            title = conversation.displayName,
            subtitle = "@${conversation.username}",
            onBack = onClose,
            backLabel = "Back",
        )
        community.error?.let { message ->
            Box(Modifier.padding(horizontal = Spacing.xl, vertical = Spacing.sm)) {
                ErrorBanner(message = message)
            }
        }
        when {
            community.messagesLoading && community.messages.isEmpty() -> LoadingCard(label = "Loading messages")
            community.messages.isEmpty() -> Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Text(
                    "No messages yet. Say hello.",
                    style = bodyFont(13f),
                    color = colors.textSecondary,
                )
            }
            else -> LazyColumn(
                state = listState,
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding = PaddingValues(horizontal = Spacing.xl, vertical = Spacing.md),
                verticalArrangement = Arrangement.spacedBy(Spacing.sm),
            ) {
                items(community.messages, key = { it.id }) { message ->
                    MessageBubble(message = message, own = message.senderId == account?.id)
                }
            }
        }
        Row(
            Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = Spacing.xl, vertical = Spacing.sm),
            horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.weight(1f)) {
                FormaTextField(
                    value = draft,
                    onValueChange = { draft = it },
                    placeholder = "Write a message",
                    imeAction = ImeAction.Send,
                    onSubmit = { send() },
                )
            }
            Box(
                Modifier
                    .size(48.dp)
                    .alpha(if (draft.isBlank()) 0.45f else 1f)
                    .clip(CircleShape)
                    .background(colors.accent)
                    .formaClickable(enabled = draft.isNotBlank()) { send() }
                    .semantics { contentDescription = "Send message" },
                contentAlignment = Alignment.Center,
            ) {
                FormaIcon("arrow.up", size = 20.dp, tint = colors.accentInk)
            }
        }
    }
}

@Composable
private fun MessageBubble(message: CommunityMessageDto, own: Boolean) {
    val colors = FormaTheme.colors
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = if (own) Arrangement.End else Arrangement.Start,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 280.dp)
                .clip(
                    RoundedCornerShape(
                        topStart = Radius.lg,
                        topEnd = Radius.lg,
                        bottomStart = if (own) Radius.lg else 4.dp,
                        bottomEnd = if (own) 4.dp else Radius.lg,
                    ),
                )
                .background(if (own) colors.accent else colors.surface)
                .padding(horizontal = Spacing.md, vertical = 10.dp),
            horizontalAlignment = if (own) Alignment.End else Alignment.Start,
        ) {
            Text(message.body, style = bodyFont(14f), color = if (own) colors.accentInk else colors.text)
        }
    }
}

// MARK: - Notifications

@Composable
private fun NotificationsScreen(model: FormaViewModel, community: CommunityUiState, onClose: () -> Unit) {
    val colors = FormaTheme.colors
    LaunchedEffect(Unit) { model.community.loadNotifications() }
    Column(Modifier.fillMaxSize()) {
        SubScreenHeader(title = "Notifications", onBack = onClose, backLabel = "Back")
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.xl)
                .padding(top = Spacing.sm, bottom = Spacing.xxxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.md),
        ) {
            community.error?.let { ErrorBanner(message = it) }
            when {
                community.notificationsLoading && community.notifications.isEmpty() -> LoadingCard(label = "Loading notifications")
                community.notifications.isEmpty() -> FormaEmptyState(
                    icon = "bell",
                    title = "No notifications yet",
                    message = "Connection requests, likes and comments appear here.",
                )
                else -> {
                    val unread = community.notifications.any { it.readAt == null }
                    if (unread) {
                        SecondaryButton(
                            title = "Mark all read",
                            icon = "checkmark.circle",
                            onClick = { model.community.markNotificationsRead() },
                        )
                    }
                    community.notifications.forEach { notification ->
                        FormaCard {
                            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.md), verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(notification.body, style = bodyFont(13.5f, FontWeight.Medium), color = colors.text)
                                    firstOrNull(notification.actorUsername, notification.kind)?.let { detail ->
                                        Text(detail, style = bodyFont(11f), color = colors.textTertiary)
                                    }
                                }
                                if (notification.readAt == null) TagLabel(text = "New")
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun firstOrNull(vararg values: String?): String? = values.firstOrNull { !it.isNullOrBlank() }

// MARK: - Profile editor

@Composable
private fun ProfileEditorScreen(
    model: FormaViewModel,
    community: CommunityUiState,
    account: AccountUser,
    localAge: Int,
    onClose: () -> Unit,
) {
    val colors = FormaTheme.colors
    val boot = community.bootstrap
    val existingProfile = boot?.profile
    val existingPrefs = boot?.preferences

    var displayName by remember { mutableStateOf(existingProfile?.displayName ?: account.displayName.orEmpty()) }
    var username by remember { mutableStateOf(existingProfile?.username.orEmpty()) }
    var bio by remember { mutableStateOf(existingProfile?.bio.orEmpty()) }
    var age by remember { mutableStateOf(localAge.coerceIn(13, 100)) }
    var interests by remember { mutableStateOf(existingProfile?.interests.orEmpty()) }
    var categories by remember { mutableStateOf(existingProfile?.workoutCategories.orEmpty()) }
    var discoverable by remember { mutableStateOf(existingPrefs?.discoverable ?: true) }
    var showGym by remember { mutableStateOf(existingPrefs?.showGym ?: true) }
    var showArea by remember { mutableStateOf(existingPrefs?.showArea ?: true) }
    var globalDiscovery by remember { mutableStateOf(existingPrefs?.globalDiscovery ?: true) }
    var allowRequests by remember { mutableStateOf(existingPrefs?.allowConnectionRequests ?: true) }
    var allowMessages by remember { mutableStateOf(existingPrefs?.allowMessages ?: true) }
    var error by remember { mutableStateOf<String?>(null) }

    fun toggleTag(current: List<String>, value: String): List<String> {
        val match = current.firstOrNull { it.equals(value, ignoreCase = true) }
        return when {
            match != null -> current - match
            current.size < 8 -> current + value
            else -> current
        }
    }

    fun save() {
        val name = displayName.trim()
        if (name.length < 2) {
            error = "Add a display name of at least 2 characters."
            return
        }
        val derived = username.trim().ifEmpty {
            name.lowercase().filter { it.isLetterOrDigit() || it == '_' }.take(20)
        }
        if (derived.length < 3) {
            error = "Usernames need at least three letters or numbers."
            return
        }
        error = null
        model.community.saveProfile(
            profile = CommunityProfileRequest(
                username = derived,
                displayName = name,
                bio = bio.trim().takeIf { it.isNotEmpty() },
                interests = interests,
                categories = categories,
                age = age,
            ),
            preferences = CommunityPreferencesRequest(
                discoverable = discoverable,
                showGym = showGym,
                showArea = showArea,
                showCity = true,
                showCountry = true,
                nearbyDiscovery = true,
                globalDiscovery = globalDiscovery,
                allowConnectionRequests = allowRequests,
                allowMessages = allowMessages,
                notifyConnections = true,
                notifyMessages = true,
                notifyComments = true,
                notifyLikes = true,
            ),
        ) { message ->
            if (message == null) onClose() else error = message
        }
    }

    Column(Modifier.fillMaxSize().imePadding()) {
        SubScreenHeader(
            title = if (existingProfile == null) "Create profile" else "Edit profile",
            onBack = onClose,
            backLabel = "Back",
        )
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.xl)
                .padding(top = Spacing.sm, bottom = Spacing.xxxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.xl),
        ) {
            error?.let { ErrorBanner(message = it) }
            community.error?.let { ErrorBanner(message = it) }

            FormaCard {
                Overline(text = "Your profile")
                FormaTextField(
                    value = displayName,
                    onValueChange = { displayName = it },
                    placeholder = "How members see you",
                    label = "Display name",
                    capitalization = KeyboardCapitalization.Words,
                )
                FormaTextField(
                    value = username,
                    onValueChange = { username = it },
                    placeholder = "Letters, numbers and underscores",
                    label = "Username",
                    capitalization = KeyboardCapitalization.None,
                )
                FormaTextEditor(
                    value = bio,
                    onValueChange = { bio = it.take(280) },
                    label = "Bio (optional)",
                    placeholder = "What are you training for?",
                    minHeight = 84.dp,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("Age", style = bodyFont(12f, FontWeight.Medium), color = colors.textSecondary)
                        Text(
                            "Used only to match training peers in a similar age band.",
                            style = bodyFont(11f),
                            color = colors.textTertiary,
                        )
                    }
                    com.gymapp.android.ui.components.StepperControl(value = age, range = 13..100) { age = it }
                }
            }

            SectionHeader(title = "Interests · up to eight")
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
                verticalArrangement = Arrangement.spacedBy(Spacing.sm),
            ) {
                (INTEREST_OPTIONS + interests.filter { saved -> INTEREST_OPTIONS.none { it.equals(saved, ignoreCase = true) } })
                    .distinct()
                    .forEach { value ->
                        FormaChip(
                            label = value,
                            selected = interests.any { it.equals(value, ignoreCase = true) },
                            onClick = { interests = toggleTag(interests, value) },
                        )
                    }
            }

            SectionHeader(title = "Training categories · up to eight")
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
                verticalArrangement = Arrangement.spacedBy(Spacing.sm),
            ) {
                (CATEGORY_OPTIONS + categories.filter { saved -> CATEGORY_OPTIONS.none { it.equals(saved, ignoreCase = true) } })
                    .distinct()
                    .forEach { value ->
                        FormaChip(
                            label = value,
                            selected = categories.any { it.equals(value, ignoreCase = true) },
                            onClick = { categories = toggleTag(categories, value) },
                        )
                    }
            }

            SectionHeader(title = "Privacy")
            FormaCard {
                ToggleRow(
                    label = "Discoverable",
                    detail = "Let other members find your profile.",
                    checked = discoverable,
                    onCheckedChange = { discoverable = it },
                )
                ToggleRow(
                    label = "Show my gym",
                    detail = "Members can see your chosen gym.",
                    checked = showGym,
                    onCheckedChange = { showGym = it },
                )
                ToggleRow(
                    label = "Show my area",
                    detail = "Members can see your city and area.",
                    checked = showArea,
                    onCheckedChange = { showArea = it },
                )
                ToggleRow(
                    label = "Global discovery",
                    detail = "Appear in worldwide search results.",
                    checked = globalDiscovery,
                    onCheckedChange = { globalDiscovery = it },
                )
                ToggleRow(
                    label = "Allow connection requests",
                    detail = "Members can ask to connect with you.",
                    checked = allowRequests,
                    onCheckedChange = { allowRequests = it },
                )
                ToggleRow(
                    label = "Allow messages",
                    detail = "Accepted connections can message you.",
                    checked = allowMessages,
                    onCheckedChange = { allowMessages = it },
                )
            }

            PrimaryButton(
                title = "Save profile",
                icon = "checkmark",
                isLoading = community.busy,
                isDisabled = community.busy || displayName.trim().length < 2,
                onClick = { save() },
            )
        }
    }
}

@Composable
private fun ToggleRow(label: String, detail: String, checked: Boolean, onCheckedChange: (Boolean) -> Unit) {
    val colors = FormaTheme.colors
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.md)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(label, style = bodyFont(13.5f, FontWeight.Medium), color = colors.text)
            Text(detail, style = bodyFont(11f), color = colors.textTertiary)
        }
        FormaToggle(checked = checked, onCheckedChange = onCheckedChange)
    }
}

// MARK: - Gym & area

@Composable
private fun GymPickerScreen(model: FormaViewModel, community: CommunityUiState, onClose: () -> Unit) {
    val colors = FormaTheme.colors
    val boot = community.bootstrap
    val memberships = boot?.memberships.orEmpty()
    val ownedGymIds = memberships.map { it.gymId }.toSet()
    val prefs = boot?.preferences
    val areas = boot?.areas.orEmpty()

    Column(Modifier.fillMaxSize().imePadding()) {
        SubScreenHeader(title = "Gym & area", onBack = onClose, backLabel = "Back")
        Column(
            Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = Spacing.xl)
                .padding(top = Spacing.sm, bottom = Spacing.xxxl),
            verticalArrangement = Arrangement.spacedBy(Spacing.xl),
        ) {
            community.notice?.let { NoticeBanner(message = it, icon = "checkmark.seal", accent = true) }
            community.error?.let { ErrorBanner(message = it) }

            SectionHeader(title = "Your gyms")
            if (memberships.isEmpty()) {
                FormaCard {
                    Text("No gym on your profile", style = bodyFont(14f, FontWeight.SemiBold), color = colors.text)
                    Text(
                        "Search below, add a missing gym, or set just your area. Choosing a gym never announces attendance.",
                        style = bodyFont(12f),
                        color = colors.textSecondary,
                    )
                }
            } else {
                memberships.forEach { membership ->
                    FormaCard {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.md)) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(membership.gymName, style = bodyFont(14.5f, FontWeight.SemiBold), color = colors.text)
                                if (membership.locationText.isNotBlank()) {
                                    Text(membership.locationText, style = bodyFont(11.5f), color = colors.textTertiary)
                                }
                            }
                            if (membership.isPrimary) TagLabel(text = "Primary")
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            TagLabel(
                                text = membership.statusTitle,
                                color = if (membership.verificationStatus == "verified") colors.accentText else colors.warning,
                            )
                            Spacer(Modifier.weight(1f))
                            TextButton(title = "Remove", destructive = true) {
                                model.community.removeMembership(membership.membershipId)
                            }
                        }
                    }
                }
            }

            SectionHeader(title = "Your area")
            val areaText = listOfNotNull(prefs?.area, prefs?.city).filter { it.isNotBlank() }.joinToString(", ")
            Text(
                if (areaText.isNotBlank()) "Current area: $areaText" else "No area chosen yet. Pick one below to appear in nearby discovery.",
                style = bodyFont(13f),
                color = colors.textSecondary,
            )
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(Spacing.sm),
                verticalArrangement = Arrangement.spacedBy(Spacing.sm),
            ) {
                areas.forEach { area ->
                    FormaChip(
                        label = area.area,
                        selected = prefs?.area.equals(area.area, ignoreCase = true) && prefs?.city.equals(area.city, ignoreCase = true),
                        onClick = { model.community.setArea(area.city, area.area) },
                    )
                }
            }
            if (areas.isEmpty()) {
                Text(
                    "No areas are listed by this server. Add a gym with its city and area below.",
                    style = bodyFont(12f),
                    color = colors.textTertiary,
                )
            }

            SectionHeader(title = "Find a gym")
            val provider = community.gymProvider
            if (provider != null && !provider.configured) {
                NoticeBanner(
                    message = provider.reason ?: "Gym directory search is not configured on this server. Saved gyms and your own submissions still work.",
                    icon = "mappin.slash",
                )
            }
            FormaTextField(
                value = community.gymQuery,
                onValueChange = model.community::setGymQuery,
                placeholder = "Gym name",
                label = "Gym name",
                capitalization = KeyboardCapitalization.Words,
                imeAction = ImeAction.Done,
                onSubmit = { model.community.searchGyms() },
            )
            FormaTextField(
                value = community.gymCity,
                onValueChange = model.community::setGymCity,
                placeholder = "City (optional)",
                label = "City",
                capitalization = KeyboardCapitalization.Words,
                imeAction = ImeAction.Done,
                onSubmit = { model.community.searchGyms() },
            )
            SecondaryButton(
                title = "Search gyms",
                icon = "magnifyingglass",
                isDisabled = community.gymSearching,
                onClick = { model.community.searchGyms() },
            )
            community.gymError?.let { ErrorBanner(message = it) }
            when {
                community.gymSearching -> LoadingCard(label = "Searching gyms")
                community.gymSearched && community.gymResults.isEmpty() -> Text(
                    "No gyms found in the Elha directory for that search. Add it below so other members can find it too.",
                    style = bodyFont(13f),
                    color = colors.textSecondary,
                )
                community.gymSearched -> community.gymResults.forEach { gym ->
                    FormaCard {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.md)) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(gym.name, style = bodyFont(14.5f, FontWeight.SemiBold), color = colors.text)
                                if (gym.locationText.isNotBlank()) {
                                    Text(gym.locationText, style = bodyFont(11.5f), color = colors.textTertiary)
                                }
                            }
                            TagLabel(
                                text = gym.statusTitle,
                                color = if (gym.verificationStatus == "verified") colors.accentText else colors.warning,
                            )
                        }
                        if (gym.id in ownedGymIds) {
                            TagLabel(text = "In your gyms", color = colors.textSecondary)
                        } else {
                            SecondaryButton(
                                title = "Join gym",
                                icon = "plus",
                                onClick = { model.community.joinGym(gym.id) },
                            )
                        }
                    }
                }
            }

            SectionHeader(title = "Add a missing gym")
            AddGymForm(
                model = model,
                busy = community.busy,
                defaultCity = prefs?.city.orEmpty(),
                defaultArea = prefs?.area.orEmpty(),
            )
        }
    }
}

@Composable
private fun AddGymForm(model: FormaViewModel, busy: Boolean, defaultCity: String, defaultArea: String) {
    var name by remember { mutableStateOf("") }
    // Keyed on the saved area so the form picks it up when the area finishes loading.
    var city by remember(defaultCity) { mutableStateOf(defaultCity) }
    var area by remember(defaultArea) { mutableStateOf(defaultArea) }
    var country by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }

    FormaCard {
        Text(
            "New gyms are reviewed before other members can join them. You can use a gym you submit right away.",
            style = bodyFont(12f),
            color = FormaTheme.colors.textSecondary,
        )
        FormaTextField(
            value = name,
            onValueChange = { name = it },
            placeholder = "Gym name",
            label = "Gym name",
            capitalization = KeyboardCapitalization.Words,
        )
        FormaTextField(
            value = city,
            onValueChange = { city = it },
            placeholder = "City",
            label = "City",
            capitalization = KeyboardCapitalization.Words,
        )
        FormaTextField(
            value = area,
            onValueChange = { area = it },
            placeholder = "Area (optional)",
            label = "Area",
            capitalization = KeyboardCapitalization.Words,
        )
        FormaTextField(
            value = country,
            onValueChange = { country = it },
            placeholder = "Country (optional)",
            label = "Country",
            capitalization = KeyboardCapitalization.Words,
        )
        error?.let { ErrorBanner(message = it) }
        PrimaryButton(
            title = "Submit gym",
            icon = "plus",
            isLoading = busy,
            isDisabled = busy || name.trim().length < 2 || city.trim().length < 2,
            onClick = {
                if (name.trim().length < 2 || city.trim().length < 2) {
                    error = "Enter the gym name and city."
                    return@PrimaryButton
                }
                error = null
                model.community.createGym(name, city, area, country) { message ->
                    if (message == null) {
                        name = ""
                        area = ""
                    } else {
                        error = message
                    }
                }
            },
        )
    }
}
