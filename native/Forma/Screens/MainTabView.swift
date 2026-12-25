import SwiftUI

enum AppTab: Hashable {
    case home, workouts, community, progress, profile

    var title: String {
        switch self {
        case .home: "Home"
        case .workouts: "Workouts"
        case .community: "Community"
        case .progress: "Progress"
        case .profile: "Profile"
        }
    }

    /// SF Symbol names preserved from the original tab bar.
    var icon: String {
        switch self {
        case .home: "house"
        case .workouts: "dumbbell"
        case .community: "person.2"
        case .progress: "chart.line.uptrend.xyaxis"
        case .profile: "person.crop.circle"
        }
    }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette
    @State private var selection: AppTab = .home

    var body: some View {
        TabView(selection: $selection) {
            HomeView(selection: $selection)
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.icon) }
                .tag(AppTab.home)
                .toolbar(.hidden, for: .tabBar)

            WorkoutsView()
                .tabItem { Label(AppTab.workouts.title, systemImage: AppTab.workouts.icon) }
                .tag(AppTab.workouts)
                .toolbar(.hidden, for: .tabBar)

            CommunityRootView(isTabActive: selection == .community)
                .tabItem { Label(AppTab.community.title, systemImage: AppTab.community.icon) }
                .tag(AppTab.community)
                .toolbar(.hidden, for: .tabBar)

            ProgressScreen()
                .tabItem { Label(AppTab.progress.title, systemImage: AppTab.progress.icon) }
                .tag(AppTab.progress)
                .toolbar(.hidden, for: .tabBar)

            ProfileView()
                .tabItem { Label(AppTab.profile.title, systemImage: AppTab.profile.icon) }
                .tag(AppTab.profile)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(palette.accentText)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingTabBar(selection: $selection)
        }
        .onChange(of: model.pendingDeepLink, initial: true) { _, link in
            apply(link)
        }
        .fullScreenCover(isPresented: workoutBinding) {
            ActiveWorkoutView()
                .interactiveDismissDisabled()
        }
        .sheet(item: summaryBinding, onDismiss: { model.dismissSummary() }) { session in
            WorkoutSummaryView(session: session)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(palette.background)
        }
    }

    private func apply(_ link: AppDeepLink?) {
        guard let link else { return }
        switch link {
        case .today:
            selection = .home
            model.consumeDeepLink(.today)
        case .startWorkout:
            selection = .home
        case .workouts:
            selection = .workouts
            model.consumeDeepLink(.workouts)
        case .progress:
            selection = .progress
            model.consumeDeepLink(.progress)
        case .community, .connectionRequests, .messages, .notifications:
            selection = .community
        }
    }

    private var workoutBinding: Binding<Bool> {
        Binding(
            get: { model.activeWorkout != nil },
            set: { _ in }
        )
    }

    private var summaryBinding: Binding<WorkoutSession?> {
        Binding(
            get: { model.workoutSummary },
            set: { next in
                if next == nil { model.dismissSummary() }
            }
        )
    }
}

// MARK: - Floating tab bar

/// Floating capsule navigation shared visually with Android's `FormaTabBar`.
/// Sizes, radii, padding, border, motion and safe-area rules come from `HomeDesign`.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var activePill

    private let tabs: [AppTab] = [.home, .workouts, .community, .progress, .profile]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(HomeDesign.navOuterPadding)
        .frame(height: HomeDesign.navHeight)
        .background {
            Capsule(style: .continuous)
                .fill(palette.surface)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(palette.borderStrong, lineWidth: HomeDesign.navBorderWidth)
                }
                .shadow(color: palette.borderStrong.opacity(0.35), radius: 18, x: 0, y: 8)
        }
        .padding(.horizontal, HomeDesign.navHorizontalMargin)
        .padding(.bottom, HomeDesign.navBottomGap)
        .frame(maxWidth: HomeDesign.contentMaxWidth + HomeDesign.navHorizontalMargin * 2)
        .animation(reduceMotion ? nil : HomeDesign.navAnimation, value: selection)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let active = selection == tab
        return Button {
            guard !active else { return }
            Haptics.selection()
            selection = tab
        } label: {
            VStack(spacing: HomeDesign.navLabelSpacing) {
                Image(systemName: tab.icon)
                    .font(.system(size: HomeDesign.navIconSize, weight: active ? .semibold : .medium))
                Text(tab.title)
                    .font(FormaFont.bodyFont(HomeDesign.navLabel, weight: active ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(active ? palette.accentText : palette.textTertiary)
            .frame(maxWidth: .infinity)
            .frame(height: HomeDesign.navActivePillHeight)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: HomeDesign.navActivePillRadius, style: .continuous)
                        .fill(palette.accentSoft)
                        .overlay {
                            RoundedRectangle(cornerRadius: HomeDesign.navActivePillRadius, style: .continuous)
                                .strokeBorder(palette.accentBorder, lineWidth: 1)
                        }
                        .matchedGeometryEffect(id: "floatingTabActivePill", in: activePill)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: HomeDesign.navActivePillRadius, style: .continuous))
        }
        .buttonStyle(TabBarButtonStyle())
        .accessibilityLabel(tab.title)
        .accessibilityIdentifier("tab-\(tab.title.lowercased())")
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }
}

/// Subtle press response shared with the dashboard cards.
private struct TabBarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? HomeDesign.pressScale : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
