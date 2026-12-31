import SwiftUI

/// Shared measurements. `DashboardSpec` in `Dashboard.kt` holds the same values.
enum DashboardSpec {
    static let cardRadius: CGFloat = 26
    static let metricRadius: CGFloat = 22
    static let cardPadding: CGFloat = 18
    static let gap: CGFloat = 12
    static let section: CGFloat = 26
    static let badge: CGFloat = 34
    static let goalBar: CGFloat = 12
    static let chartHeight: CGFloat = 136
    static let barWidth: CGFloat = 28
    static let dateWidth: CGFloat = 50
    static let dateHeight: CGFloat = 74
    static let trendHeight: CGFloat = 132
    static let tabBarHeight: CGFloat = 68
    static let fast = 0.22
    static let chart = 0.45
    static let goal = 0.70
}

private extension Animation {
    /// The same curve as Android's FastOutSlowInEasing.
    static func dashboard(_ duration: Double) -> Animation {
        .timingCurve(0.4, 0, 0.2, 1, duration: duration)
    }
}

/// Short fade and rise, played once.
private struct CardEntrance: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var played = false

    func body(content: Content) -> some View {
        content
            .opacity(played || reduceMotion ? 1 : 0)
            .offset(y: played || reduceMotion ? 0 : 10)
            .animation(reduceMotion ? nil : Animation.dashboard(0.32).delay(Double(index) * 0.045), value: played)
            .onAppear { played = true }
    }
}

extension View {
    func cardEntrance(_ index: Int) -> some View {
        modifier(CardEntrance(index: index))
    }
}

struct DashboardCard<Content: View>: View {
    var highlighted = false
    var radius: CGFloat = DashboardSpec.cardRadius
    var padding: CGFloat = DashboardSpec.cardPadding
    @ViewBuilder var content: Content
    @Environment(\.formaPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(palette.surface)
                    if highlighted { shape.fill(palette.accentSoft) }
                }
            }
            .overlay { shape.strokeBorder(highlighted ? palette.accentBorder : palette.border, lineWidth: 1) }
            .contentShape(shape)
    }
}

struct IconBadge: View {
    var systemImage: String
    var filled = false
    var size: CGFloat = DashboardSpec.badge
    @Environment(\.formaPalette) private var palette

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.43, weight: .semibold))
            .foregroundStyle(filled ? palette.accentInk : palette.accentText)
            .frame(width: size, height: size)
            .background(filled ? palette.accent : palette.accentSoft, in: Circle())
            .accessibilityHidden(true)
    }
}

// MARK: - Goal

struct GoalCard: View {
    var title: String
    var detail: String
    var done: Int
    var target: Int
    var streak: Int

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    private var fraction: Double { min(1, max(0, Double(done) / Double(max(1, target)))) }

    var body: some View {
        DashboardCard(highlighted: true) {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                HStack(spacing: Spacing.md) {
                    IconBadge(systemImage: "target", filled: true, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(FormaFont.displayFont(17, weight: .semibold))
                            .foregroundStyle(palette.text)
                        Text(detail)
                            .font(FormaFont.bodyFont(12.5))
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: Spacing.sm)
                    Text("\(Int((fraction * 100).rounded()))%")
                        .font(FormaFont.displayFont(30, weight: .bold))
                        .foregroundStyle(palette.accentText)
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceRaised)
                        Capsule()
                            .fill(palette.accentText)
                            .frame(width: geometry.size.width * (reduceMotion ? fraction : shown))
                    }
                }
                .frame(height: DashboardSpec.goalBar)
                HStack(spacing: 5) {
                    Text("\(done) of \(target) workouts")
                        .font(FormaFont.bodyFont(12.5, weight: .semibold))
                        .foregroundStyle(palette.text)
                    Spacer(minLength: Spacing.sm)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(streak > 0 ? palette.accentText : palette.textTertiary)
                    Text("\(streak) day streak")
                        .font(FormaFont.bodyFont(12.5))
                        .foregroundStyle(palette.textSecondary)
                }
            }
        }
        .onAppear { withAnimation(.dashboard(DashboardSpec.goal)) { shown = fraction } }
        .onChange(of: fraction) { _, next in
            withAnimation(.dashboard(DashboardSpec.goal)) { shown = next }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Metrics

struct MetricCard: View {
    var title: String
    var systemImage: String
    var value: String
    var unit: String
    var caption: String
    @Environment(\.formaPalette) private var palette

    var body: some View {
        DashboardCard(radius: DashboardSpec.metricRadius, padding: Spacing.lg) {
            HStack {
                Text(title)
                    .font(FormaFont.bodyFont(13, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: Spacing.xs)
                IconBadge(systemImage: systemImage)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(FormaFont.displayFont(value.count > 6 ? 23 : 28, weight: .bold))
                    .foregroundStyle(palette.text)
                    .contentTransition(.numericText())
                if !unit.isEmpty {
                    Text(unit)
                        .font(FormaFont.bodyFont(13, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: 33)
            .padding(.top, Spacing.lg)
            Text(caption)
                .font(FormaFont.bodyFont(11.5))
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Equal cells under a chart. The selected one decides what the chart shows.
struct MetricTabs: View {
    var items: [(label: String, value: String)]
    var selectedIndex: Int
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let active = index == selectedIndex
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                Button {
                    guard !active else { return }
                    Haptics.selection()
                    withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast)) { onSelect(index) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.label)
                            .font(FormaFont.bodyFont(11, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                        Text(item.value)
                            .font(FormaFont.displayFont(14, weight: .semibold))
                            .foregroundStyle(active ? palette.accentText : palette.text)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(active ? palette.accentSoft : palette.surfaceRaised, in: shape)
                    .overlay { shape.strokeBorder(active ? palette.accentBorder : palette.border, lineWidth: 1) }
                    .contentShape(shape)
                }
                .buttonStyle(PressableScaleStyle())
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

// MARK: - Charts

struct BarItem {
    var label: String
    var value: Double
    var description: String
    var enabled = true
}

/// Rounded bars on full-height tracks. The selected bar is the only one in full accent.
struct RoundedBars: View {
    var items: [BarItem]
    var selectedIndex: Int
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        let highest = items.map(\.value).max() ?? 0
        let top = highest > 0 ? highest : 1
        let step = max(1, Int((Double(items.count) / 7).rounded(.up)))
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let active = index == selectedIndex
                Button {
                    Haptics.selection()
                    withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast)) { onSelect(index) }
                } label: {
                    VStack(spacing: Spacing.sm) {
                        ZStack(alignment: .bottom) {
                            Capsule().fill(palette.surfaceRaised)
                            if item.value > 0 {
                                Capsule()
                                    .fill(active ? palette.accentText : palette.accentBorder)
                                    .frame(height: height(item.value / top))
                                    .animation(
                                        reduceMotion ? nil : Animation.dashboard(DashboardSpec.chart).delay(Double(index) * 0.02),
                                        value: height(item.value / top)
                                    )
                            }
                        }
                        .frame(maxWidth: DashboardSpec.barWidth)
                        .frame(height: DashboardSpec.chartHeight)
                        .padding(.horizontal, 3)
                        // Long ranges label every few bars, counted back from the newest.
                        Text((items.count - 1 - index) % step == 0 ? item.label : " ")
                            .font(FormaFont.bodyFont(11, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.accentText : (item.enabled ? palette.textSecondary : palette.textTertiary))
                            .fixedSize()
                            .frame(width: 0)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!item.enabled)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.description)
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onAppear { grown = true }
    }

    private func height(_ fraction: Double) -> CGFloat {
        let full = max(DashboardSpec.barWidth, DashboardSpec.chartHeight * fraction)
        return grown || reduceMotion ? full : DashboardSpec.barWidth
    }
}

/// Smooth line with a soft fill. Tapping picks the nearest point.
struct TrendLine: View {
    var values: [Double]
    var selectedIndex: Int
    var description: String
    var includeZero = true
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal = 0.0

    private let inset: CGFloat = 7

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let points = points(in: size)
            ZStack(alignment: .topLeading) {
                Path { path in
                    for row in 0..<4 {
                        let y = inset + (size.height - inset * 2) * CGFloat(row) / 3
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                    }
                }
                .stroke(palette.border, lineWidth: 1)
                ZStack(alignment: .topLeading) {
                    if points.count > 1, let first = points.first, let last = points.last {
                        area(points, first: first, last: last, height: size.height)
                            .fill(LinearGradient(
                                colors: [palette.accentText.opacity(0.22), palette.accentText.opacity(0)],
                                startPoint: .top,
                                endPoint: .bottom
                            ))
                        curve(points)
                            .stroke(palette.accentText, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                    if points.indices.contains(selectedIndex) {
                        let point = points[selectedIndex]
                        Path { path in
                            path.move(to: point)
                            path.addLine(to: CGPoint(x: point.x, y: size.height))
                        }
                        .stroke(palette.accentBorder, lineWidth: 1)
                        Circle().fill(palette.surface).frame(width: 14, height: 14).position(point)
                        Circle().fill(palette.accentText).frame(width: 9, height: 9).position(point)
                    }
                }
                .mask(alignment: .leading) {
                    Rectangle().frame(width: size.width * (reduceMotion ? 1 : reveal))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard !values.isEmpty else { return }
                let slot = (size.width - inset * 2) / CGFloat(max(1, values.count - 1))
                let nearest = Int(((location.x - inset) / slot).rounded())
                Haptics.selection()
                onSelect(min(values.count - 1, max(0, nearest)))
            }
        }
        .frame(height: DashboardSpec.trendHeight)
        .onAppear { play() }
        .onChange(of: values) { _, _ in play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }

    private func play() {
        reveal = 0
        withAnimation(.dashboard(DashboardSpec.chart + 0.15)) { reveal = 1 }
    }

    private func points(in size: CGSize) -> [CGPoint] {
        let top = values.max() ?? 1
        let floor = includeZero ? 0 : (values.min() ?? 0)
        let span = top - floor > 0 ? top - floor : 1
        return values.enumerated().map { index, value in
            CGPoint(
                x: values.count == 1
                    ? size.width / 2
                    : inset + (size.width - inset * 2) * CGFloat(index) / CGFloat(values.count - 1),
                y: inset + (size.height - inset * 2) * (1 - CGFloat((value - floor) / span))
            )
        }
    }

    private func curve(_ points: [CGPoint]) -> Path {
        Path { path in
            path.move(to: points[0])
            for (a, b) in zip(points, points.dropFirst()) {
                let middle = (a.x + b.x) / 2
                path.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
            }
        }
    }

    private func area(_ points: [CGPoint], first: CGPoint, last: CGPoint, height: CGFloat) -> Path {
        var path = curve(points)
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

/// Icon, title and current value above a chart.
struct ChartHeader: View {
    var systemImage: String
    var title: String
    var value: String
    var unit: String
    var caption: String
    var action: (label: String, action: () -> Void)?
    @Environment(\.formaPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: 10) {
                IconBadge(systemImage: systemImage)
                Text(title)
                    .font(FormaFont.displayFont(16, weight: .semibold))
                    .foregroundStyle(palette.text)
                Spacer(minLength: Spacing.sm)
                if let action {
                    Button(action: action.action) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.text)
                            .frame(width: DashboardSpec.badge, height: DashboardSpec.badge)
                            .background(palette.surfaceRaised, in: Circle())
                            .overlay { Circle().strokeBorder(palette.border, lineWidth: 1) }
                            .frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableScaleStyle())
                    .accessibilityLabel(action.label)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(FormaFont.displayFont(32, weight: .bold))
                    .foregroundStyle(palette.text)
                    .contentTransition(.numericText())
                if !unit.isEmpty {
                    Text(unit)
                        .font(FormaFont.bodyFont(14, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer(minLength: Spacing.sm)
                Text(caption)
                    .font(FormaFont.bodyFont(12.5))
                    .foregroundStyle(palette.textSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityElement(children: .combine)
        }
    }
}

struct ChartEmpty: View {
    var message: String
    @Environment(\.formaPalette) private var palette

    var body: some View {
        VStack(spacing: 10) {
            IconBadge(systemImage: "chart.bar.fill", size: 46)
            Text(message)
                .font(FormaFont.bodyFont(13))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxl)
    }
}

// MARK: - Dates

/// Horizontal days, newest last. Trained days carry a dot.
struct DateStrip: View {
    var days: [Date]
    var selected: Date
    var trained: Set<Date>
    var onSelect: (Date) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Spacing.sm) {
                    ForEach(days, id: \.self) { day in
                        cell(day).id(day)
                    }
                }
                .padding(.horizontal, Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.trailing)
            .frame(height: DashboardSpec.dateHeight)
            .onChange(of: selected) { _, day in
                // No anchor: scrolls only as far as needed to show the day.
                withAnimation(reduceMotion ? nil : Animation.dashboard(0.3)) { proxy.scrollTo(day) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func cell(_ day: Date) -> some View {
        let active = day == selected
        let hasDot = trained.contains(day)
        return Button {
            guard !active else { return }
            Haptics.selection()
            withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast)) { onSelect(day) }
        } label: {
            VStack(spacing: 3) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .font(FormaFont.bodyFont(11, weight: .medium))
                    .foregroundStyle(active ? palette.accentInk : palette.textSecondary)
                Text(day.formatted(.dateTime.day()))
                    .font(FormaFont.displayFont(18, weight: .bold))
                    .foregroundStyle(active ? palette.accentInk : palette.text)
                Circle()
                    .fill(hasDot ? (active ? palette.accentInk : palette.accentText) : .clear)
                    .frame(width: 5, height: 5)
            }
            .lineLimit(1)
            .frame(width: DashboardSpec.dateWidth, height: DashboardSpec.dateHeight)
            .background(active ? palette.accent : palette.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(active ? palette.accent : palette.border, lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (hasDot ? ", trained" : ""))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
