import SwiftUI

enum AppTab: Hashable {
    case home, workouts, community, progress, profile
}

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.formaPalette) private var palette
    @State private var selection: AppTab = .home
    @State private var keyboardVisible = false

    /// Keeps the system `TabView` for per-tab state, with its bar replaced by
    /// the floating pill bar shared in design with Android.
    private func tab(_ content: some View, _ tag: AppTab) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !keyboardVisible {
                    FormaTabBar(selection: $selection)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .tag(tag)
    }

    var body: some View {
        TabView(selection: $selection) {
            tab(HomeView(selection: $selection), .home)
            tab(WorkoutsView(), .workouts)
            tab(CommunityRootView(isTabActive: selection == .community), .community)
            tab(ProgressScreen(), .progress)
            tab(ProfileView(), .profile)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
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
