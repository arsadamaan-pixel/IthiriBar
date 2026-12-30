import SwiftUI
import IthiriBarKit

/// The next reset in large, then every window on one line from now to seven days.
enum TimelineStyle: PanelStyle {
    static let id = PanelStyleID.timeline
    static let title = "Timeline"
    static let summary = "The next reset, every limit on one line from now to seven days, and the live sessions."
    static let width: CGFloat = 384

    static func overview(_ context: OverviewContext) -> AnyView {
        AnyView(OrbitOverview(context: context, style: id))
    }
}

struct TimelineBody: View {
    let context: OverviewContext
    let now: Date
    let ink: OrbitInk
    @Binding var showsClock: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            next.padding(.bottom, 16)
            axis.padding(.bottom, 4)
            ForEach(context.drawnAgents) { agent in
                let limits = context.snapshot.limits(for: agent)
                PanelRule(ink: ink)
                VStack(alignment: .leading, spacing: 2) {
                    ProviderLine(agent: agent, context: context, now: now, ink: ink)
                    ForEach(limits) { limit in
                        ResetRow(limit: limit, title: limits.shortTitle(of: limit),
                                 isStale: context.snapshot.isStale(agent, at: now), forecast: context.forecast(limit, at: now), now: now, ink: ink, showsClock: $showsClock)
                    }
                    AccountNotice(agent: agent, context: context, ink: ink).padding(.top, 2)
                }
                .padding(.vertical, 8)
            }
            PanelRule(ink: ink)
        }
    }

    @ViewBuilder private var next: some View {
        let limits = context.drawnAgents.flatMap { context.snapshot.limits(for: $0) }
        let first = limits.filter { $0.resetsAt != nil && !$0.hasRolledOver(by: now) }.min { $0.resetsAt! < $1.resetsAt! }
        VStack(alignment: .leading, spacing: 2) {
            Text("Next reset").font(.system(size: 11.5)).foregroundStyle(ink.secondary)
            if let first, let reset = first.resetText(at: now, asClock: showsClock) {
                HStack(spacing: 8) {
                    AgentGlyph(agent: first.agent, size: 20).foregroundStyle(ink.agent(first.agent))
                    Text("\(Text(first.agent.title).foregroundStyle(ink.primary)) \(Text("\(showsClock ? "at" : "in") \(reset)").foregroundStyle(ink.agent(first.agent)))")
                        .font(.system(size: 24, weight: .bold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Text("\(context.snapshot.limits(for: first.agent).shortTitle(of: first)) window")
                    .font(.system(size: 11.5)).foregroundStyle(ink.secondary)
            } else {
                Text("No reset time is known yet").font(.system(size: 15, weight: .semibold)).foregroundStyle(ink.primary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var axis: some View {
        ZStack {
            ForEach([("now", 0), ("12h", 0.25), ("1 day", 0.5), ("4 days", 0.75), ("7+ days", 1)], id: \.0) { name, place in
                Text(name).fixedSize().position(x: ResetRow.scaleStart + ResetRow.scale * place, y: 7)
            }
        }
        .font(.system(size: 10.5)).foregroundStyle(ink.secondary)
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// One window: a line from now to its reset, and a disc there filled to the percent used.
private struct ResetRow: View {
    let limit: UsageLimit
    let title: String
    let isStale: Bool
    let forecast: Date?
    let now: Date
    let ink: OrbitInk
    @Binding var showsClock: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let scaleStart: CGFloat = 56, scale: CGFloat = 248
    private static let height: CGFloat = 25, disc: CGFloat = 20

    var body: some View {
        let isNew = limit.hasRolledOver(by: now)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                // "Weekly · Fable" takes two small lines in a column made for "Current".
                let isLong = title.contains("\u{00B7}")
                Text(title.replacingOccurrences(of: " \u{00B7} ", with: "\n"))
                    .font(.system(size: isLong ? 9 : 11.5)).foregroundStyle(ink.secondary)
                    .lineLimit(2).minimumScaleFactor(0.9)
                    .frame(width: Self.scaleStart - (isLong ? 1 : 8), alignment: .leading)
                    .frame(width: Self.scaleStart, alignment: .leading)
                Button { showsClock.toggle() } label: {
                    track(isNew: isNew).frame(width: Self.scale, height: Self.height).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Text(isNew ? "new" : Format.percent(limit.percentUsed))
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    .contentTransition(.numericText(value: limit.percentUsed))
                    .foregroundStyle(ink.figure(isNew ? 0 : limit.percentUsed))
                    .lineLimit(1).fixedSize()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: Self.height)
            ForecastNote(forecast: forecast, now: now, ink: ink)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: limit.percentUsed)
        .modifier(LimitSpeech(limit: limit, now: now, showsClock: $showsClock, forecast: forecast))
    }

    @ViewBuilder private func track(isNew: Bool) -> some View {
        if let place = ResetScale.place(of: limit.resetsAt, at: now), let time = limit.resetText(at: now, asClock: showsClock) {
            let x = Self.scale * CGFloat(place), radius = Self.disc / 2
            // About the width of the time, which is digits and short words.
            let label = CGFloat(time.count) * 7
            let fitsRight = x + radius + 6 + label <= Self.scale
            let taken: ClosedRange<CGFloat> = fitsRight ? (x - radius)...(x + radius + 6 + label) : (x - radius - 8 - label)...(x + radius)
            let level = Palette.level(limit.percentUsed)
            let color = level == .calm ? ink.agent(limit.agent) : ink.level(level)
            ZStack(alignment: .topLeading) {
                grid(clearOf: taken)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: Self.height / 2))
                    path.addLine(to: CGPoint(x: max(0, taken.lowerBound), y: Self.height / 2))
                }
                .stroke(ink.agent(limit.agent).opacity(ink.isLCD ? 1 : 0.6), style: StrokeStyle(lineWidth: 2, dash: ink.isLCD ? [2, 2] : []))
                ZStack {
                    Pie(fraction: min(1, limit.percentUsed / 100)).fill(color).padding(2)
                    Circle().strokeBorder(color, lineWidth: 2)
                }
                .frame(width: Self.disc, height: Self.disc)
                .opacity(isStale ? 0.5 : 1)
                .position(x: x, y: Self.height / 2)
                Text(time)
                    .font(.system(size: 11.5)).monospacedDigit().foregroundStyle(ink.primary)
                    .fixedSize()
                    .frame(width: label, height: Self.height, alignment: fitsRight ? .leading : .trailing)
                    .offset(x: fitsRight ? x + radius + 6 : x - radius - 5 - label)
            }
        } else {
            Text(isNew ? "new window started" : "no reset time")
                .font(.system(size: 11)).foregroundStyle(ink.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// The axis's five places, but never through a disc or its time. One day is where the
    /// scale changes, and stands out.
    private func grid(clearOf taken: ClosedRange<CGFloat>) -> some View {
        ForEach([0, 0.25, 0.5, 0.75, 1], id: \.self) { (place: CGFloat) in
            let x = place * Self.scale
            if !taken.contains(x) {
                ink.primary.opacity(place == 0.5 ? 0.3 : 0.13).frame(width: 1, height: Self.height).offset(x: x)
            }
        }
    }
}

/// A disc's filled part, from the top round with the clock.
private struct Pie: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        return Path { path in
            path.move(to: center)
            path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
            path.closeSubpath()
        }
    }
}
