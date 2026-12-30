import SwiftUI
import IthiriBarKit

/// A tall tile per provider that fills with what is used, then every window.
enum TilesStyle: PanelStyle {
    static let id = PanelStyleID.tiles
    static let title = "Tiles"
    static let summary = "A tall tile per provider that fills as you use it, then every limit and the live sessions."
    static let width: CGFloat = 384

    static func overview(_ context: OverviewContext) -> AnyView {
        AnyView(OrbitOverview(context: context, style: id))
    }
}

struct TilesBody: View {
    let context: OverviewContext
    let now: Date
    let ink: OrbitInk
    @Binding var showsClock: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 6.6) {
                ForEach(context.drawnAgents) { agent in
                    UsageTile(agent: agent, limits: context.snapshot.limits(for: agent),
                              fullest: context.snapshot.fullest(of: agent, at: now),
                              problem: context.snapshot.accounts[agent]?.problem,
                              isStale: context.snapshot.isStale(agent, at: now), now: now, ink: ink)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 14)
            ForEach(context.drawnAgents) { agent in
                let limits = context.snapshot.limits(for: agent)
                PanelRule(ink: ink)
                VStack(alignment: .leading, spacing: 6) {
                    ProviderLine(agent: agent, context: context, now: now, ink: ink)
                    Group {
                        if !limits.isEmpty { windows(limits) }
                        AccountNotice(agent: agent, context: context, ink: ink)
                    }
                    .padding(.leading, 20)
                }
                .padding(.vertical, 9)
            }
            PanelRule(ink: ink)
        }
    }

    /// Two windows on a line, or one when a name needs the room.
    private func windows(_ limits: [UsageLimit]) -> some View {
        let columns = limits.contains { limits.shortTitle(of: $0).count > 8 } ? 1 : 2
        return VStack(spacing: 5) {
            ForEach(Array(stride(from: 0, to: limits.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: 16) {
                    ForEach(limits[start..<min(start + columns, limits.count)]) { limit in
                        TileWindow(limit: limit, title: limits.shortTitle(of: limit), forecast: context.forecast(limit, at: now), now: now, ink: ink, showsClock: $showsClock)
                    }
                    if columns == 2, start + 1 == limits.count { Color.clear.frame(height: 1) }
                }
            }
        }
    }
}

private struct TileWindow: View {
    let limit: UsageLimit
    let title: String
    let forecast: Date?
    let now: Date
    let ink: OrbitInk
    @Binding var showsClock: Bool

    var body: some View {
        let isNew = limit.hasRolledOver(by: now)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).foregroundStyle(ink.secondary)
                Text(isNew ? "new" : Format.percent(limit.percentUsed)).fontWeight(.semibold).monospacedDigit()
                    .foregroundStyle(ink.figure(isNew ? 0 : limit.percentUsed))
                Spacer(minLength: 4)
                Button { showsClock.toggle() } label: {
                    Text(limit.resetText(at: now, asClock: showsClock) ?? (isNew ? "" : "no reset time"))
                        .monospacedDigit().foregroundStyle(ink.secondary).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 11.5))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            ForecastNote(forecast: forecast, now: now, ink: ink)
        }
        .frame(maxWidth: .infinity)
        .modifier(LimitSpeech(limit: limit, now: now, showsClock: $showsClock, forecast: forecast))
    }
}

/// One provider's fullest window as a tile that is filled from the foot. On the LCD it is a
/// stack of 20 segments with the figure below.
private struct UsageTile: View {
    let agent: Agent
    let limits: [UsageLimit]
    let fullest: UsageLimit?
    let problem: String?
    let isStale: Bool
    let now: Date
    let ink: OrbitInk

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let height: CGFloat = 168

    private var used: Double { min(100, max(0, fullest?.percentUsed ?? 0)) }
    private var level: Palette.Level { Palette.level(used) }
    /// Every window it has has just started over, and the new figures are not read yet.
    private var isNew: Bool { fullest == nil && !limits.isEmpty }

    var body: some View {
        VStack(spacing: 8) {
            if ink.isLCD { segments } else { water }
            HStack(spacing: 4) {
                AgentGlyph(agent: agent, size: 12).foregroundStyle(ink.agent(agent))
                Text(agent.title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(ink.primary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: used)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(agent.title)
        .accessibilityValue(spoken)
        .tip(fullest.map { "\(agent.title) \u{00B7} \($0.title)" } ?? agent.title,
             fullest != nil ? "The fullest of its windows." : isNew ? "A new window has started; its figure arrives with the next read."
                 : problem ?? "Reading\u{2026}")
    }

    private var spoken: String {
        guard let fullest else { return isNew ? "new window started" : "unavailable" }
        let reset = fullest.resetText(at: now, asClock: false).map { ", resets in \($0)" } ?? ""
        return "\(fullest.title), \(Format.percent(fullest.percentUsed)) used\(reset)\(isStale ? ", stale" : "")"
    }

    private var water: some View {
        let fill = Self.height * used / 100
        // The fill's edge never crosses the figure: it stands in the fill from 45% up, and
        // over it below that.
        let isInside = used >= 45
        return ZStack {
            ink.card
            Water(fraction: used / 100)
                .fill(level == .calm ? ink.agent(agent) : ink.level(level))
                .opacity(isStale ? 0.5 : 1)
            figure(isInside && !isStale ? Color(red: 0.043, green: 0.055, blue: 0.082) : ink.primary)
                .padding(isInside ? .top : .bottom, isInside ? Self.height - fill + 12 : fill + 10)
                .frame(maxHeight: .infinity, alignment: isInside ? .top : .bottom)
        }
        .frame(height: Self.height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var segments: some View {
        let lit = used > 0 ? max(1, Int(used / 5)) : 0
        return VStack(spacing: 6) {
            ZStack {
                Segments(range: lit..<20).fill(ink.track)
                Segments(range: 0..<lit).fill(ink.level(level)).opacity(isStale ? 0.5 : 1)
            }
            .frame(height: 112)
            figure(ink.figure(used))
        }
    }

    private func figure(_ color: Color) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 1) {
                Text(fullest == nil ? "\u{2013}" : "\(Int(used.rounded()))").font(.system(size: 30, weight: .bold))
                    .contentTransition(.numericText(value: used))
                if fullest != nil { Text("%").font(.system(size: 14, weight: .bold)).padding(.top, 4) }
            }
            .monospacedDigit()
            HStack(spacing: 3) {
                if level == .hot { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)) }
                Text(fullest.map(limits.shortTitle) ?? (isNew ? "new window" : problem == nil ? "reading\u{2026}" : "unavailable"))
                    .font(.system(size: 11.5))
            }
            .foregroundStyle(ink.isLCD ? ink.primary : color)
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 4)
    }
}

/// The fill: still, with a waved edge.
private struct Water: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        let top = rect.height * (1 - fraction)
        // Flat when there is no room for a wave, so 100% is full to the edge.
        let wave = min(4, top, rect.height - top)
        return Path { path in
            path.move(to: CGPoint(x: 0, y: rect.maxY))
            path.addLine(to: CGPoint(x: 0, y: top))
            path.addCurve(to: CGPoint(x: rect.maxX, y: top),
                          control1: CGPoint(x: rect.width / 3, y: top - wave * 2.5),
                          control2: CGPoint(x: rect.width * 2 / 3, y: top + wave * 2.5))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Bars out of a stack of 20, counted from the foot.
private struct Segments: Shape {
    let range: Range<Int>

    func path(in rect: CGRect) -> Path {
        let pitch = rect.height / 20
        return Path { path in
            for index in range {
                path.addRect(CGRect(x: 0, y: rect.maxY - CGFloat(index + 1) * pitch, width: rect.width, height: pitch * 0.62))
            }
        }
    }
}
