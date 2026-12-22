import SwiftUI

struct HelpView: View {
    @Environment(\.formaPalette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                PageHeading(
                    eyebrow: "Help",
                    title: "How Forma works",
                    subtitle: "Every number comes from your plan, your equipment, and the sets you log. Nothing is filler data."
                )

                helpCard(
                    title: "Your plan",
                    body: "Forma builds a weekly plan from your goals, training days, session length, equipment, and movement limits. Review the draft before you save it. Rebuild it any time your schedule or equipment changes."
                )

                helpCard(
                    title: "Today's session",
                    body: "Home shows the workout planned for today and its estimated minutes. Tap Start workout to begin. Rest days are part of the plan, not gaps in it."
                )

                helpCard(
                    title: "Logging sets",
                    body: "During a workout, enter reps and weight for each set, then tap Log set. Use Replace if a movement is unavailable, Skip if you cannot do it today, and Finish & save when you are done."
                )

                helpCard(
                    title: "Why a workout was chosen",
                    body: "Open any training day to read its purpose and the muscles it targets. The plan card on Workouts also shows the split, weekly volume, and progression block."
                )

                helpCard(
                    title: "Progress and recovery",
                    body: "Progress shows sessions you actually logged. Recovery offers mobility and rest-day guidance. Neither screen invents sessions or measurements."
                )

                helpCard(
                    title: "Exercise library",
                    body: "The library lists verified movements with muscle groups and form cues. Search by name or muscle. Use it to understand an exercise before you perform it."
                )

                helpCard(
                    title: "Form check",
                    body: "Camera form check analyses squat, push-up, lunge, and jumping jack on this device. It does not send video to a server."
                )

                helpCard(
                    title: "Community",
                    body: "Community features need a signed-in account and network access. Gym listings and posts come from the server; if they are unavailable, the screen says so instead of showing sample data."
                )

                helpCard(
                    title: "Data and privacy",
                    body: "Forma stores your real training data and syncs it when you are online. If you are offline, it shows cached data and says so. It does not create demo workouts or fake success messages."
                )
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.xxxl)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(FormaBackground())
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func helpCard(title: String, body: String) -> some View {
        FormaCard {
            Text(title)
                .font(FormaFont.bodyFont(15, weight: .semibold))
                .foregroundStyle(palette.text)
            Text(body)
                .font(FormaFont.bodyFont(12.5))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
