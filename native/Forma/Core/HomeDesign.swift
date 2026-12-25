import SwiftUI

/// Canonical Home dashboard and floating tab bar tokens.
/// Mirrors `shared/home-design-spec.json`. Change both together.
enum HomeDesign {
    // MARK: Layout
    static let pageHorizontalMargin: CGFloat = 20
    static let compactPageHorizontalMargin: CGFloat = 16
    static let compactWidthThreshold: CGFloat = 360
    static let contentMaxWidth: CGFloat = 620
    static let topPadding: CGFloat = 12
    static let sectionSpacing: CGFloat = 20
    static let cardSpacing: CGFloat = 12
    static let scrollBottomClearance: CGFloat = 32

    // MARK: Typography
    static let greetingEyebrow: CGFloat = 11
    static let greetingTitle: CGFloat = 30
    static let cardTitle: CGFloat = 19
    static let sectionTitle: CGFloat = 17
    static let heroValue: CGFloat = 34
    static let metricValue: CGFloat = 26
    static let reportValue: CGFloat = 22
    static let body: CGFloat = 12.5
    static let cardDetail: CGFloat = 12
    static let caption: CGFloat = 11
    static let metricTitle: CGFloat = 12
    static let metricDetail: CGFloat = 10.5
    static let chartDayLabel: CGFloat = 10
    static let chartDetail: CGFloat = 11.5
    static let navLabel: CGFloat = 10

    // MARK: Cards
    static let cardRadius: CGFloat = 24
    static let heroRadius: CGFloat = 26
    static let metricRadius: CGFloat = 20
    static let cardPadding: CGFloat = 18
    static let metricPadding: CGFloat = 14
    static let metricMinHeight: CGFloat = 128
    static let borderWidth: CGFloat = 1

    // MARK: Icons
    static let heroBadgeSize: CGFloat = 48
    static let heroBadgeRadius: CGFloat = 14
    static let heroIconSize: CGFloat = 22
    static let metricBadgeSize: CGFloat = 34
    static let metricBadgeRadius: CGFloat = 10
    static let metricIconSize: CGFloat = 16
    static let headerButtonSize: CGFloat = 44
    static let headerAvatarSize: CGFloat = 36
    static let chevronSize: CGFloat = 11
    static let navIconSize: CGFloat = 20

    // MARK: Progress & chart
    static let progressBarHeight: CGFloat = 8
    static let progressBarRadius: CGFloat = 4
    static let chartHeight: CGFloat = 120
    static let chartBarMaxWidth: CGFloat = 18
    static let chartBarRadius: CGFloat = 6
    static let chartColumnSpacing: CGFloat = 4
    static let chartColumnPadding: CGFloat = 8
    static let chartColumnRadius: CGFloat = 14
    static let chartLabelGap: CGFloat = 8

    // MARK: Floating navigation
    static let navHorizontalMargin: CGFloat = 16
    static let navHeight: CGFloat = 68
    static let navCornerRadius: CGFloat = 34
    static let navActivePillHeight: CGFloat = 56
    static let navActivePillRadius: CGFloat = 28
    static let navOuterPadding: CGFloat = 6
    static let navBottomGap: CGFloat = 8
    static let navBorderWidth: CGFloat = 1
    static let navLabelSpacing: CGFloat = 3
    static let navReservedHeight: CGFloat = 76

    // MARK: Motion
    static let entranceDuration: Double = 0.42
    static let entranceStagger: Double = 0.055
    static let entranceOffset: CGFloat = 14
    static let progressDuration: Double = 0.7
    static let chartDuration: Double = 0.52
    static let chartStagger: Double = 0.045
    static let navDuration: Double = 0.28
    static let daySelectDuration: Double = 0.18
    static let pressScale: CGFloat = 0.98

    static let entranceAnimation = Animation.timingCurve(0.0, 0.0, 0.58, 1.0, duration: entranceDuration)
    static let progressAnimation = Animation.timingCurve(0.33, 1.0, 0.68, 1.0, duration: progressDuration)
    static let chartAnimation = Animation.timingCurve(0.33, 1.0, 0.68, 1.0, duration: chartDuration)
    static let navAnimation = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: navDuration)
    static let daySelectAnimation = Animation.timingCurve(0.0, 0.0, 0.58, 1.0, duration: daySelectDuration)

    /// Shared responsive horizontal margin rule (compact phones use a tighter margin).
    static func pageMargin(for width: CGFloat) -> CGFloat {
        width < compactWidthThreshold ? compactPageHorizontalMargin : pageHorizontalMargin
    }
}
