import SwiftUI

/// Shared measurements. `DashboardSpec` in `Dashboard.kt` holds the same values.
enum DashboardSpec {
    static let featureRadius: CGFloat = 28
    static let cardRadius: CGFloat = 24
    static let metricRadius: CGFloat = 22
    static let cardPadding: CGFloat = 20
    static let gap: CGFloat = 10
    static let section: CGFloat = 34
    static let titleGap: CGFloat = 14
    static let goalPlate: CGFloat = 10
    static let chartHeight: CGFloat = 124
    static let barWidth: CGFloat = 14
    static let barRadius: CGFloat = 5
    static let dateWidth: CGFloat = 48
    static let dateHeight: CGFloat = 72
    static let trendHeight: CGFloat = 150
    static let tabBarHeight: CGFloat = 66
    static let tabActiveWidth: CGFloat = 124
    static let fast = 0.20
    static let chart = 0.42
    static let goal = 0.48
}

/// Type roles for the dashboard. Large numbers are set tight, small text is never under 12.
struct DashboardType {
    var font: Font
    var tracking: CGFloat = 0

    static let hero = DashboardType(font: FormaFont.displayFont(68, weight: .bold), tracking: -3.4)
    static let value = DashboardType(font: FormaFont.displayFont(38), tracking: -1.3)
    static let metric = DashboardType(font: FormaFont.displayFont(32), tracking: -0.95)
    static let page = DashboardType(font: FormaFont.displayFont(32), tracking: -0.95)
    static let section = DashboardType(font: FormaFont.displayFont(20), tracking: -0.3)
    static let title = DashboardType(font: FormaFont.bodyFont(15, weight: .semibold))
    static let label = DashboardType(font: FormaFont.bodyFont(13, weight: .medium))
    static let caption = DashboardType(font: FormaFont.bodyFont(12.5))
    static let axis = DashboardType(font: FormaFont.bodyFont(12, weight: .medium))
}

extension Text {
    func style(_ type: DashboardType) -> Text {
        font(type.font).tracking(type.tracking)
    }
}

extension Animation {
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
            .offset(y: played || reduceMotion ? 0 : 12)
            .animation(reduceMotion ? nil : Animation.dashboard(0.32).delay(Double(index) * 0.05), value: played)
            .onAppear { played = true }
    }
}

extension View {
    func cardEntrance(_ index: Int) -> some View {
        modifier(CardEntrance(index: index))
    }
}

// MARK: - Surfaces

/// Three levels: the one feature card, quiet metric tiles, and outlined analytics panels.
struct DashboardCard<Content: View>: View {
    enum Surface { case feature, metric, analytics }

    var surface: Surface = .analytics
    var padding: CGFloat = DashboardSpec.cardPadding
    @ViewBuilder var content: Content
    @Environment(\.formaPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    private var radius: CGFloat {
        switch surface {
        case .feature: DashboardSpec.featureRadius
        case .metric: DashboardSpec.metricRadius
        case .analytics: DashboardSpec.cardRadius
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(surface == .analytics || colorScheme == .light ? palette.surface : palette.surfaceRaised, in: shape)
            .overlay {
                // The feature card catches light on its top edge.
                if surface != .metric {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [surface == .feature ? palette.borderStrong : palette.border, palette.border],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
                }
            }
    }
}

struct SectionTitle: View {
    var title: String
    var trailing: String?
    var action: (label: String, action: () -> Void)?
    @Environment(\.formaPalette) private var palette

    var body: some View {
        HStack {
            Text(title)
                .style(.section)
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            if let trailing {
                Text(trailing).style(.label).foregroundStyle(palette.textSecondary)
            }
            if let action {
                Button(action: action.action) {
                    Text(action.label)
                        .style(.label)
                        .foregroundStyle(palette.accentText)
                        .padding(.leading, Spacing.md)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableScaleStyle())
            }
        }
    }
}

struct Hairline: View {
    var inset: CGFloat = 0
    @Environment(\.formaPalette) private var palette

    var body: some View {
        Rectangle().fill(palette.border).frame(height: 1).padding(.leading, inset)
    }
}

/// A number and its unit on one baseline. The number cross-fades when it changes.
struct ValueText: View {
    var value: String
    var unit: String
    var type: DashboardType = .metric
    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .style(type)
                .foregroundStyle(palette.text)
                .contentTransition(.opacity)
            if !unit.isEmpty {
                Text(unit)
                    .font(FormaFont.bodyFont(14, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .animation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast), value: value)
    }
}

// MARK: - Goal

/// One plate per planned workout. Filled plates are done, the outlined one is next.
struct PlateBar: View, Animatable {
    var filled: Double
    var done: Int
    var target: Int
    @Environment(\.formaPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: Double {
        get { filled }
        set { filled = newValue }
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<max(1, target), id: \.self) { index in
                let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
                shape
                    .fill(colorScheme == .dark ? palette.border : palette.surfaceRaised)
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Rectangle()
                                .fill(palette.accentText)
                                .frame(width: geometry.size.width * min(1, max(0, filled - Double(index))))
                        }
                    }
                    .clipShape(shape)
                    .overlay {
                        if index == done { shape.strokeBorder(palette.accentText, lineWidth: 1.25) }
                    }
            }
        }
        .frame(height: DashboardSpec.goalPlate)
    }
}

/// Counts to its value along with the plates.
private struct CountingText: View, Animatable {
    var number: Double

    var animatableData: Double {
        get { number }
        set { number = newValue }
    }

    var body: some View {
        Text("\(Int(number.rounded()))").style(.hero)
    }
}

struct GoalSummary: View {
    var done: Int
    var target: Int
    var streak: Int

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    private var goal: Double { Double(min(done, target)) }

    var body: some View {
        let progress = reduceMotion ? goal : shown
        let left = target - done
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(spacing: 5) {
                Text("Weekly goal").style(.title).foregroundStyle(palette.text)
                Spacer(minLength: Spacing.sm)
                ElhaGlyph(icon: .flame, size: 16)
                    .foregroundStyle(streak > 0 ? palette.accentText : palette.textTertiary)
                Text("\(streak) day streak").style(.label).foregroundStyle(palette.textSecondary)
            }
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                CountingText(number: progress / Double(max(1, target)) * 100)
                    .foregroundStyle(palette.text)
                Text("%")
                    .font(FormaFont.displayFont(28, weight: .medium))
                    .foregroundStyle(palette.textSecondary)
                Spacer(minLength: Spacing.sm)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(done) of \(target) workouts").style(.title).foregroundStyle(palette.text)
                    Text(left <= 0 ? "Target hit" : "\(left) to go")
                        .style(.caption)
                        .foregroundStyle(left <= 0 ? palette.accentText : palette.textSecondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: 68)
            PlateBar(filled: progress, done: done, target: target)
        }
        .onAppear { play() }
        .onChange(of: goal) { _, _ in play() }
        .accessibilityElement(children: .combine)
    }

    private func play() {
        withAnimation(.dashboard(DashboardSpec.goal + 0.06 * goal)) { shown = goal }
    }
}

// MARK: - Metrics

/// Label, number, context. The ticks are the seven days of the week, with the shown day lit.
struct MetricCard: View {
    var title: String
    var icon: ElhaIcon
    var value: String
    var unit: String
    var caption: String
    var ticks: [Double] = []
    var selectedTick = -1
    @Environment(\.formaPalette) private var palette

    var body: some View {
        DashboardCard(surface: .metric, padding: Spacing.lg) {
            // Small phones keep the words and the number; the ticks give way.
            ViewThatFits(in: .horizontal) {
                heading(showTicks: !ticks.isEmpty)
                heading(showTicks: false)
            }
            ValueText(value: value, unit: unit)
                .frame(height: 36)
                .padding(.top, 18)
            Text(caption)
                .style(.caption)
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    private func heading(showTicks: Bool) -> some View {
        HStack(spacing: 7) {
            ElhaGlyph(icon: icon, size: 17).foregroundStyle(palette.accentText)
            Text(title).style(.label).foregroundStyle(palette.textSecondary).fixedSize()
            Spacer(minLength: showTicks ? 6 : 0)
            if showTicks { DayTicks(values: ticks, selected: selectedTick) }
        }
        .frame(height: 19)
    }
}

private struct DayTicks: View {
    var values: [Double]
    var selected: Int
    @Environment(\.formaPalette) private var palette

    var body: some View {
        let highest = values.max() ?? 0
        let top = highest > 0 ? highest : 1
        HStack(alignment: .bottom, spacing: 13 / 6) {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                Capsule()
                    .fill(index == selected ? palette.accentText : palette.textTertiary.opacity(value > 0 ? 0.7 : 0.35))
                    .frame(width: 3, height: max(3, 16 * value / top))
            }
        }
        .frame(width: 34, height: 16, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Text tabs with totals. A rule marks the one the chart shows.
struct MetricTabs: View {
    var items: [(label: String, value: String)]
    var selectedIndex: Int
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(palette.border).frame(height: 1)
                    Capsule()
                        .fill(palette.accentText)
                        .frame(width: 28, height: 2)
                        .offset(x: geometry.size.width / CGFloat(max(1, items.count)) * CGFloat(selectedIndex))
                }
            }
            .frame(height: 2)
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    let active = index == selectedIndex
                    Button {
                        guard !active else { return }
                        Haptics.selection()
                        withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast + 0.06)) { onSelect(index) }
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.label).style(.axis).foregroundStyle(palette.textSecondary)
                            Text(item.value)
                                .font(FormaFont.displayFont(17))
                                .foregroundStyle(active ? palette.text : palette.textSecondary)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 14)
                        .padding(.trailing, Spacing.sm)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }
}

/// Quiet period switch: lime stays with the data.
struct RangeTabs: View {
    var options: [String]
    var selectedIndex: Int
    var accessibilityLabels: [String]
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var indicator

    var body: some View {
        let thumb = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, label in
                let active = index == selectedIndex
                Button {
                    guard !active else { return }
                    Haptics.selection()
                    withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast + 0.04)) { onSelect(index) }
                } label: {
                    Text(label)
                        .font(FormaFont.bodyFont(14, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? palette.text : palette.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if active {
                                thumb
                                    .fill(colorScheme == .dark ? palette.surfaceRaised : palette.surface)
                                    .overlay { thumb.strokeBorder(palette.borderStrong, lineWidth: 1) }
                                    .matchedGeometryEffect(id: "range", in: indicator)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilityLabels[index])
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 44)
        .background(
            colorScheme == .dark ? palette.surface : palette.backgroundAlt,
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

// MARK: - Charts

struct BarItem {
    var label: String
    var value: Double
    var description: String
    var valueLabel = ""
    var enabled = true
}

private extension FormaPalette {
    func quietBar(_ scheme: ColorScheme) -> Color {
        textTertiary.opacity(scheme == .dark ? 0.55 : 0.45)
    }
}

/// Slim bars on a shared baseline. Only the selected bar is lit, and only it carries a number.
struct RoundedBars: View {
    var items: [BarItem]
    var selectedIndex: Int
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    private let labelSpace: CGFloat = 22

    var body: some View {
        let highest = items.map(\.value).max() ?? 0
        let top = highest > 0 ? highest : 1
        let step = max(1, Int((Double(items.count) / 7).rounded(.up)))
        ZStack(alignment: .top) {
            grid
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    let active = index == selectedIndex
                    let height = height(item.value / top)
                    Button {
                        Haptics.selection()
                        withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast)) { onSelect(index) }
                    } label: {
                        VStack(spacing: 10) {
                            ZStack(alignment: .bottom) {
                                Color.clear
                                if item.value > 0 {
                                    VStack(spacing: 4) {
                                        Text(active && !item.valueLabel.isEmpty ? item.valueLabel : " ")
                                            .font(FormaFont.bodyFont(12, weight: .semibold))
                                            .foregroundStyle(palette.accentText)
                                            .fixedSize()
                                            .frame(width: 0)
                                        UnevenRoundedRectangle(
                                            topLeadingRadius: DashboardSpec.barRadius,
                                            topTrailingRadius: DashboardSpec.barRadius,
                                            style: .continuous
                                        )
                                        .fill(active ? palette.accentText : palette.quietBar(colorScheme))
                                        .frame(
                                            width: items.count > 8 ? DashboardSpec.barWidth * 0.75 : DashboardSpec.barWidth,
                                            height: height
                                        )
                                    }
                                    .animation(
                                        reduceMotion ? nil : Animation.dashboard(DashboardSpec.chart).delay(Double(min(index, 7)) * 0.025),
                                        value: height
                                    )
                                }
                            }
                            .frame(height: DashboardSpec.chartHeight + labelSpace)
                            // Long ranges label every few bars, counted back from the newest.
                            Text((items.count - 1 - index) % step == 0 ? item.label : " ")
                                .style(.axis)
                                .foregroundStyle(active ? palette.text : (item.enabled ? palette.textSecondary : palette.textTertiary))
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
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onAppear { grown = true }
    }

    private var grid: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ForEach([0, 0.5], id: \.self) { row in
                rule(at: labelSpace + DashboardSpec.chartHeight * CGFloat(row), width: width)
                    .stroke(palette.border, style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }
            rule(at: labelSpace + DashboardSpec.chartHeight, width: width).stroke(palette.borderStrong, lineWidth: 1)
        }
        .frame(height: DashboardSpec.chartHeight + labelSpace)
        .accessibilityHidden(true)
    }

    private func height(_ fraction: Double) -> CGFloat {
        grown || reduceMotion ? max(6, DashboardSpec.chartHeight * fraction) : 6
    }
}

private func rule(at y: CGFloat, width: CGFloat) -> Path {
    Path { path in
        path.move(to: CGPoint(x: 0, y: y))
        path.addLine(to: CGPoint(x: width, y: y))
    }
}

/// One plate per session, the same language as the weekly goal.
struct PlateStacks: View {
    var items: [BarItem]
    var selectedIndex: Int
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let top = max(4, items.map { Int($0.value) }.max() ?? 0)
        let step = max(1, Int((Double(items.count) / 6).rounded(.up)))
        HStack(spacing: items.count > 6 ? 5 : 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let active = index == selectedIndex
                Button {
                    Haptics.selection()
                    withAnimation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.fast)) { onSelect(index) }
                } label: {
                    VStack(spacing: 10) {
                        VStack(spacing: 4) {
                            ForEach(0..<top, id: \.self) { row in
                                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                    .fill(plate(on: top - row <= Int(item.value), active: active))
                                    .frame(height: 10)
                            }
                        }
                        Text((items.count - 1 - index) % step == 0 ? item.label : " ")
                            .style(.axis)
                            .foregroundStyle(active ? palette.text : palette.textSecondary)
                            .fixedSize()
                            .frame(width: 0)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.description)
                .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func plate(on: Bool, active: Bool) -> Color {
        if !on { return palette.border.opacity(0.6) }
        return active ? palette.accentText : palette.quietBar(colorScheme)
    }
}

/// The curve and scale of a trend, kept apart from drawing.
enum TrendMath {
    /// The bottom of the chart, with room under the lowest point.
    static func floor(_ values: [Double]) -> Double {
        guard let low = values.min(), let high = values.max() else { return 0 }
        let spread = high > low ? high - low : high * 0.2
        return max(0, low - spread * 0.35)
    }

    /// Slopes for a curve that never overshoots its points (Fritsch-Carlson).
    static func slopes(_ points: [CGPoint]) -> [CGFloat] {
        guard points.count > 1 else { return points.map { _ in 0 } }
        let secants = zip(points, points.dropFirst()).map { a, b in (b.y - a.y) / (b.x - a.x) }
        return points.indices.map { index in
            if index == 0 { return secants[0] }
            if index == points.count - 1 { return secants[secants.count - 1] }
            let a = secants[index - 1]
            let b = secants[index]
            return a * b <= 0 ? 0 : 2 * a * b / (a + b)
        }
    }

    static func curve(_ points: [CGPoint]) -> Path {
        let slopes = slopes(points)
        return Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for index in 0..<(points.count - 1) {
                let a = points[index]
                let b = points[index + 1]
                let third = (b.x - a.x) / 3
                path.addCurve(
                    to: b,
                    control1: CGPoint(x: a.x + third, y: a.y + slopes[index] * third),
                    control2: CGPoint(x: b.x - third, y: b.y - slopes[index + 1] * third)
                )
            }
        }
    }
}

/// Fine line, dashed average, labelled range. Tapping picks the nearest point.
struct TrendLine: View {
    var values: [Double]
    var selectedIndex: Int
    var description: String
    var format: (Double) -> String
    var showAverage = true
    var onSelect: (Int) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reveal = 0.0

    private let inset: CGFloat = 8

    var body: some View {
        let floor = TrendMath.floor(values)
        HStack(spacing: Spacing.sm) {
            plot
            // The scale stays readable without a grid of numbers.
            VStack(alignment: .trailing) {
                Text(format(values.max() ?? 0))
                Spacer(minLength: 0)
                Text(format(floor))
            }
            .font(DashboardType.axis.font)
            .foregroundStyle(palette.textSecondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .frame(height: DashboardSpec.trendHeight)
        .onAppear { play() }
        .onChange(of: values) { _, _ in play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }

    private var plot: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: values.count == 1
                        ? size.width / 2
                        : inset + (size.width - inset * 2) * CGFloat(index) / CGFloat(values.count - 1),
                    y: height(value, in: size)
                )
            }
            ZStack(alignment: .topLeading) {
                rule(at: inset, width: size.width).stroke(palette.border, lineWidth: 1)
                rule(at: size.height - inset, width: size.width).stroke(palette.borderStrong, lineWidth: 1)
                if showAverage && values.count > 1 {
                    let average = values.reduce(0, +) / Double(values.count)
                    rule(at: height(average, in: size), width: size.width)
                        .stroke(palette.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
                marks(points, size: size)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: size.width * (reduceMotion ? 1 : reveal))
                    }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard !values.isEmpty else { return }
                let slot = (size.width - inset * 2) / CGFloat(max(1, values.count - 1))
                Haptics.selection()
                onSelect(min(values.count - 1, max(0, Int(((location.x - inset) / slot).rounded()))))
            }
        }
    }

    @ViewBuilder
    private func marks(_ points: [CGPoint], size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            if points.count > 1 {
                area(points, bottom: size.height - inset)
                    .fill(LinearGradient(
                        colors: [palette.accentText.opacity(0.13), palette.accentText.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                TrendMath.curve(points).stroke(palette.accentText, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            if points.indices.contains(selectedIndex) {
                let point = points[selectedIndex]
                Path { path in
                    path.move(to: point)
                    path.addLine(to: CGPoint(x: point.x, y: size.height - inset))
                }
                .stroke(palette.accentText.opacity(0.5), lineWidth: 1)
                Circle().fill(palette.surface).frame(width: 15, height: 15).position(point)
                Circle().fill(palette.accentText).frame(width: 10, height: 10).position(point)
                Circle().fill(palette.surface).frame(width: 4, height: 4).position(point)
            }
        }
    }

    private func height(_ value: Double, in size: CGSize) -> CGFloat {
        let floor = TrendMath.floor(values)
        let top = values.max() ?? 1
        let span = top - floor > 0 ? top - floor : 1
        return inset + (size.height - inset * 2) * (1 - CGFloat((value - floor) / span))
    }

    private func area(_ points: [CGPoint], bottom: CGFloat) -> Path {
        var path = TrendMath.curve(points)
        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: bottom))
        path.addLine(to: CGPoint(x: points[0].x, y: bottom))
        path.closeSubpath()
        return path
    }

    private func play() {
        reveal = 0
        withAnimation(.dashboard(DashboardSpec.chart + 0.18)) { reveal = 1 }
    }
}

/// Title and context, then the number the chart is about.
struct ChartHeader: View {
    var title: String
    var value: String
    var unit: String
    var trailing: String?
    var action: (label: String, action: () -> Void)?
    @Environment(\.formaPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).style(.label).foregroundStyle(palette.textSecondary)
                Spacer(minLength: Spacing.sm)
                if let trailing {
                    Text(trailing).style(.label).foregroundStyle(palette.textSecondary)
                }
                if let action {
                    Button(action: action.action) {
                        ElhaGlyph(icon: .open, size: 20)
                            .foregroundStyle(palette.text)
                            .frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableScaleStyle())
                    .frame(height: 24)
                    .accessibilityLabel(action.label)
                }
            }
            ValueText(value: value, unit: unit, type: .value)
                .frame(height: 42)
        }
    }
}

struct ChartEmpty: View {
    var message: String
    var icon: ElhaIcon = .progress
    @Environment(\.formaPalette) private var palette

    var body: some View {
        HStack(spacing: 14) {
            ElhaGlyph(icon: icon, size: 26).foregroundStyle(palette.textTertiary)
            Text(message)
                .font(FormaFont.bodyFont(14))
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
    }
}

/// Label, bar and count on one line.
struct ShareRow: View {
    var label: String
    var value: String
    var fraction: Double
    var lead: Bool

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .style(.label)
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 96, alignment: .leading)
            GeometryReader { geometry in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(lead ? palette.accentText : palette.textTertiary.opacity(0.75))
                    .frame(width: geometry.size.width * (grown || reduceMotion ? min(1, max(0, fraction)) : 0))
            }
            .frame(height: 6)
            Text(value)
                .style(.label)
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 56, alignment: .trailing)
        }
        .animation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.chart), value: grown)
        .animation(reduceMotion ? nil : Animation.dashboard(DashboardSpec.chart), value: fraction)
        .onAppear { grown = true }
        .accessibilityElement(children: .combine)
    }
}

/// How far this week is from the same point last week, in words.
struct WeekComparison: View {
    var seconds: Int?
    @Environment(\.formaPalette) private var palette

    var body: some View {
        if let seconds {
            let minutes = Int((Double(abs(seconds)) / 60).rounded())
            HStack(spacing: 4) {
                if minutes > 0 {
                    ElhaGlyph(icon: seconds > 0 ? .up : .down, size: 14, weight: 2.2)
                        .foregroundStyle(seconds > 0 ? palette.accentText : palette.textSecondary)
                }
                Text(
                    minutes == 0
                        ? "Level with this point last week"
                        : "\(minutes) min \(seconds > 0 ? "ahead of" : "behind") this point last week"
                )
                .style(.caption)
                .foregroundStyle(palette.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Screen

/// Fades content out under the status bar instead of letting it collide with the clock.
struct TopFade: View {
    @Environment(\.formaPalette) private var palette

    var body: some View {
        GeometryReader { geometry in
            LinearGradient(
                colors: [palette.background, palette.background.opacity(0.92), palette.background.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: geometry.safeAreaInsets.top + Spacing.lg)
            .offset(y: -geometry.safeAreaInsets.top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Dates

/// Plain dates with one lit pill. Trained days carry a dot.
struct DateStrip: View {
    var days: [Date]
    var selected: Date
    var trained: Set<Date>
    var onSelect: (Date) -> Void

    @Environment(\.formaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct PressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .animation(Animation.dashboard(0.12), value: configuration.isPressed)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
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
            VStack(spacing: 4) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)))
                    .style(.axis)
                    .foregroundStyle(active ? palette.accentInk : palette.textSecondary)
                Text(day.formatted(.dateTime.day()))
                    .font(FormaFont.displayFont(20))
                    .foregroundStyle(active ? palette.accentInk : palette.text)
                    .frame(height: 22)
                Circle()
                    .fill(hasDot ? (active ? palette.accentInk : palette.accentText) : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .lineLimit(1)
            .frame(width: DashboardSpec.dateWidth, height: DashboardSpec.dateHeight)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(palette.accent)
                    .scaleEffect(active ? 1 : 0.86)
                    .opacity(active ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (hasDot ? ", trained" : ""))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
