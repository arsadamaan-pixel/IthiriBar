import AppKit
import SwiftUI
import IthiriBarKit

/// The panel's frame, which every style shares: header, status page, footer and scrolling.
/// The style decides what stands between them.
struct OrbitOverview: View {
    let context: OverviewContext
    let style: PanelStyleID

    @Environment(\.colorScheme) private var scheme
    @AppStorage("showsResetClock") private var showsClock = false
    @AppStorage(OrbitStyle.animatesKey) private var animates = true
    @AppStorage(AppSettings.panelOpacityKey) private var opacity = AppSettings.defaultPanelOpacity

    @State private var contentHeight: CGFloat = 600

    /// The room under the menu bar, less the panel's own header and footer.
    private static var tallest: CGFloat { max(320, (NSScreen.main?.visibleFrame.height ?? 800) - 110) }

    private var ink: OrbitInk { .ink(scheme, style) }
    private var margin: CGFloat { style == .orbit ? 16 : 18 }
    private var sessions: [Conversation] { context.conversations }
    private var agents: [Agent] { context.drawnAgents }

    var body: some View {
        // Keeps the countdowns honest; the figures arrive on their own.
        TimelineView(.periodic(from: .now, by: 10)) { timeline in
            VStack(spacing: 0) {
                header
                ScrollView {
                    Group {
                        switch context.route {
                        case .overview:
                            VStack(alignment: .leading, spacing: 18) {
                                if agents.isEmpty {
                                    Text("Nothing to show. Pick the providers in Settings.")
                                        .font(.system(size: 12)).foregroundStyle(ink.secondary)
                                } else {
                                    switch style {
                                    case .orbit: rings(now: timeline.date)
                                    case .tiles: TilesBody(context: context, now: timeline.date, ink: ink, showsClock: $showsClock)
                                    case .timeline: TimelineBody(context: context, now: timeline.date, ink: ink, showsClock: $showsClock)
                                    }
                                }
                                if context.drawnSections.contains(.conversations) {
                                    OrbitSessions(sessions: sessions, ink: ink, isCompact: style != .orbit)
                                }
                                if style == .orbit { limits(now: timeline.date) }
                            }
                            .padding(.horizontal, margin)
                            .padding(.top, ink.isLCD ? 16 : 6)
                            .padding(.bottom, 14)
                        case .status(let agent):
                            StatusScreen(agent: agent, status: context.statuses[agent],
                                         problem: context.statusProblems[agent], now: timeline.date)
                                .padding(16)
                        }
                    }
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                // As tall as what is in it, until the screen runs out.
                .frame(height: min(contentHeight, Self.tallest))
                if let lid = context.lid, context.route == .overview { LidRow(lid: lid, ink: ink, margin: margin) }
                footer(now: timeline.date)
            }
        }
        .fontDesign(ink.isLCD ? .monospaced : nil)
        .background(ink.ground.opacity(opacity))
    }

    // MARK: Header and footer

    private var header: some View {
        HStack(spacing: 8) {
            if context.presentation == .window {
                Color.clear.frame(width: PanelPresentation.trafficLightsInset - 16, height: 1)
            }
            switch context.route {
            case .overview:
                BrandView(isDark: scheme == .dark, ink: ink.isLCD ? NSColor(ink.primary) : nil, animates: animates).fixedSize()
            case .status(let agent):
                Button { context.onNavigate(.overview) } label: {
                    Label("\(agent.title) status", systemImage: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ink.primary)
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
            }
            Spacer()
            OrbitButton(symbol: "arrow.clockwise", label: "Read the limits again", ink: ink,
                        isWorking: context.isRefreshing, action: context.onRefresh)
                .keyboardShortcut("r", modifiers: .command)
            OrbitButton(symbol: "gearshape", label: "Settings", ink: ink, action: context.onSettings)
                .keyboardShortcut(",", modifiers: .command)
            OrbitButton(symbol: "power", label: "Quit IthiriBar", ink: ink, action: context.onQuit)
                .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.leading, margin)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { if ink.isLCD { ink.primary.frame(height: 2) } }
    }

    private func footer(now: Date) -> some View {
        let unwell = agents.filter { context.statuses[$0]?.level.isIssue == true }
        return HStack(spacing: 6) {
            if unwell.isEmpty {
                Text(context.isRefreshing ? "Reading limits\u{2026}" : "Limits read \(OverviewContext.age(context.snapshot.readAt, now))")
            } else {
                Button { context.onNavigate(.status(unwell[0])) } label: {
                    Label("\(unwell.map(\.title).joined(separator: ", ")) reports a problem",
                          systemImage: "exclamationmark.triangle.fill")
                        // On the LCD only a limit is red.
                        .foregroundStyle(ink.isLCD ? ink.primary : ink.level(.hot))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            LiveSign(sessionsReadAt: context.sessionsReadAt, animates: animates, ink: ink)
        }
        .font(.system(size: 10.5))
        .foregroundStyle(ink.secondary)
        .padding(.horizontal, margin)
        .padding(.vertical, 9)
        .overlay(alignment: .top) { (ink.isLCD ? ink.primary : ink.line).frame(height: ink.isLCD ? 2 : 1) }
    }

    // MARK: Rings

    private func rings(now: Date) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(agents) { agent in
                OrbitRing(agent: agent, limit: context.snapshot.fullest(of: agent, at: now),
                          problem: context.snapshot.accounts[agent]?.problem,
                          isStale: context.snapshot.isStale(agent, at: now), now: now, ink: ink)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Limits

    private func limits(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(agents) { agent in
                let account = context.snapshot.accounts[agent]
                let limits = context.snapshot.limits(for: agent)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        AgentGlyph(agent: agent, size: 12).foregroundStyle(Palette.agent(agent, scheme))
                        Text(agent.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.primary)
                        if let plan = context.snapshot.identities[agent]?.plan {
                            Text(plan).font(.system(size: 10.5)).foregroundStyle(ink.secondary)
                        }
                        ModelNote(agent: agent, snapshot: context.snapshot, size: 10.5, ink: ink)
                        Spacer()
                        if !limits.isEmpty, let note = note(agent, account: account, now: now) {
                            Text(note).font(.system(size: 10.5)).foregroundStyle(ink.secondary)
                        }
                        AgentLinksMenu(agent: agent)
                    }
                    ForEach(limits) { limit in
                        OrbitLimitRow(limit: limit, forecast: context.forecast(limit, at: now), now: now, showsClock: $showsClock, ink: ink)
                    }
                    AccountNotice(agent: agent, context: context, ink: ink)
                }
            }
        }
    }

    /// Why the last read failed, or that the figures are old; else what is held in credits.
    private func note(_ agent: Agent, account: AccountStatus?, now: Date) -> String? {
        if let age = context.staleAge(of: agent, at: now) {
            return [account?.problem, "stale, from \(age)"].compactMap { $0 }.joined(separator: " \u{00B7} ")
        }
        return context.snapshot.credits[agent]?.caption
    }
}

// MARK: - Pieces

/// "Keep awake" as a line of its own above the footer.
private struct LidRow: View {
    let lid: LidSwitch
    let ink: OrbitInk
    let margin: CGFloat

    var body: some View {
        Toggle(isOn: Binding(get: { lid.isOn }, set: { lid.set($0) })) {
            HStack(spacing: 7) {
                Image(systemName: "cup.and.saucer.fill").font(.system(size: 12)).foregroundStyle(lid.isOn ? ink.level(.warm) : ink.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Keep awake").font(.system(size: 12)).foregroundStyle(ink.primary)
                    if lid.isOn || lid.note != nil { Text(lid.words).font(.system(size: 10.5)).foregroundStyle(ink.secondary) }
                }
                Spacer(minLength: 8)
            }
        }
        .toggleStyle(.switch).controlSize(.mini).tint(ink.level(.calm))
        .padding(.horizontal, margin)
        .padding(.vertical, 8)
        .overlay(alignment: .top) { ink.line.frame(height: 1) }
        .tip("Keep awake", "The Mac does not go to sleep, also with its lid closed if you chose that in Settings. It ends at \(LidRule.lowestBattery)% battery, when the Mac is too hot, and when IthiriBar quits.")
    }
}

struct OrbitButton: View {
    let symbol: String
    let label: String
    let ink: OrbitInk
    var isWorking = false
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hovering ? ink.primary : ink.secondary)
                .symbolEffect(.rotate, options: .repeat(.continuous), isActive: isWorking && !reduceMotion)
                .frame(width: 28, height: 28)
                .background(hovering ? ink.card : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .tip(label)
        .accessibilityLabel(label)
    }
}

/// "Live" and the line that proves it.
struct LiveSign: View {
    let sessionsReadAt: () -> Date?
    let animates: Bool
    let ink: OrbitInk

    var body: some View {
        if let readAt = sessionsReadAt() {
            HStack(spacing: 6) {
                Text("Live").fontWeight(.semibold).foregroundStyle(ink.level(.calm))
                HeartbeatLine(readAt: readAt, sweep: AgentsModel.sessionInterval, animates: animates,
                              color: NSColor(ink.level(.calm)))
                    .fixedSize()
            }
            .contentShape(Rectangle())
            .tip("Sessions update live", "Every \(Int(AgentsModel.sessionInterval)) seconds.\(animates ? " Each sweep is one update." : "")")
            .accessibilityElement()
            .accessibilityAddTraits(.isStaticText)
            .accessibilityLabel("Sessions update live, every \(Int(AgentsModel.sessionInterval)) seconds")
        }
    }
}

/// One provider's fullest window. The ring is the provider's colour; the figure turns
/// amber and red, with a mark beside it, as the window fills.
private struct OrbitRing: View {
    let agent: Agent
    let limit: UsageLimit?
    let problem: String?
    let isStale: Bool
    let now: Date
    let ink: OrbitInk

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var used: Double { limit?.percentUsed ?? 0 }
    private var reset: String? { limit?.resetsAt.map { Format.short($0.timeIntervalSince(now)) } }

    var body: some View {
        let level = Palette.level(used)
        VStack(spacing: 7) {
            ZStack {
                OrbitMeter(used: used, agent: agent, ink: ink, lineWidth: 6)
                VStack(spacing: 1) {
                    Text(limit.map { Format.percent($0.percentUsed) } ?? "\u{2013}")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: used))
                        .foregroundStyle(level == .calm ? ink.primary : Palette.color(level, scheme))
                    if level == .hot {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8)).foregroundStyle(Palette.color(.hot, scheme))
                    }
                }
            }
            .frame(width: 66, height: 66)
            .padding(3)
            .opacity(isStale ? 0.55 : 1)
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    AgentGlyph(agent: agent, size: 11)
                    Text(agent.title).font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(ink.primary)
                Text(limit.map { [short($0.title), reset].compactMap { $0 }.joined(separator: " \u{00B7} ") } ?? problem ?? "reading\u{2026}")
                    .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(ink.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.7), value: used)
        .accessibilityElement(children: .ignore)
        // Without a kind of its own VoiceOver is given the name and not the figure.
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(agent.title)
        .accessibilityValue(limit.map {
            "\($0.title), \(Format.percent($0.percentUsed)) used" + (reset.map { ", resets in \($0)" } ?? "") + (isStale ? ", stale" : "")
        } ?? "unavailable")
        .tip(limit.map { "\(agent.title) \u{00B7} \($0.title)" } ?? agent.title,
             limit == nil ? (problem ?? "Reading\u{2026}") : "The fullest of its windows.")
    }

    /// "Weekly · all models" under a ring is just "Weekly"; the rows below say the rest.
    private func short(_ title: String) -> String { title.components(separatedBy: " \u{00B7} ")[0] }
}

struct OrbitMeter: View {
    let used: Double
    let agent: Agent
    let ink: OrbitInk
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(ink.track, lineWidth: lineWidth)
            if used > 0 {
                Circle().trim(from: 0, to: min(1, max(0.012, used / 100)))
                    .stroke(ink.agent(agent), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}

private struct OrbitLimitRow: View {
    let limit: UsageLimit
    let forecast: Date?
    let now: Date
    @Binding var showsClock: Bool
    let ink: OrbitInk

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // What a window that has just started over holds is not known until the next read.
        let isNew = limit.hasRolledOver(by: now)
        let level = Palette.level(isNew ? 0 : limit.percentUsed)
        let reset = limit.resetText(at: now, asClock: showsClock)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(limit.title.replacingOccurrences(of: " models", with: ""))
                    .font(.system(size: 11.5)).foregroundStyle(ink.secondary)
                    .lineLimit(1)
                    .frame(width: 122, alignment: .leading)
                GeometryReader { proxy in
                    Capsule().fill(ink.track)
                        .overlay(alignment: .leading) {
                            if !isNew, limit.percentUsed > 0 {
                                Capsule().fill(level == .calm ? Palette.agent(limit.agent, scheme) : Palette.color(level, scheme))
                                    .frame(width: max(5, proxy.size.width * min(1, limit.percentUsed / 100)))
                            }
                        }
                }
                .frame(height: 5)
                Text(isNew ? "new" : Format.percent(limit.percentUsed))
                    .font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                    .contentTransition(.numericText(value: limit.percentUsed))
                    .foregroundStyle(level == .calm ? ink.primary : Palette.color(level, scheme))
                    .frame(width: 36, alignment: .trailing)
                Button { showsClock.toggle() } label: {
                    Text(reset ?? "\u{2013}")
                        .font(.system(size: 11)).monospacedDigit().foregroundStyle(ink.secondary)
                        .lineLimit(1)
                        .frame(width: 62, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
            .frame(height: 20)
            ForecastNote(forecast: forecast, now: now, ink: ink)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: limit.percentUsed)
        .modifier(LimitSpeech(limit: limit, now: now, showsClock: $showsClock, forecast: forecast))
    }
}

// MARK: - Sessions

private struct OrbitSessions: View {
    let sessions: [Conversation]
    let ink: OrbitInk
    let isCompact: Bool

    private static let cardHeight: CGFloat = 74

    var body: some View {
        let working = sessions.filter(\.isBusy).count
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Live sessions").font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.primary)
                Spacer()
                if !sessions.isEmpty {
                    Text("\(working) working \u{00B7} \(sessions.count) open")
                        .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(ink.secondary)
                }
            }
            if sessions.isEmpty {
                Text("No session is running. One appears here the moment it starts.")
                    .font(.system(size: 11)).foregroundStyle(ink.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(isCompact ? 0 : 12)
                    .background(isCompact ? .clear : ink.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if isCompact {
                VStack(spacing: 10) { ForEach(sessions) { CompactSession(session: $0, ink: ink).frame(height: 32) } }
            } else {
                VStack(spacing: 6) {
                    ForEach(sessions) { OrbitSessionCard(session: $0, ink: ink).frame(height: Self.cardHeight) }
                }
            }
        }
    }
}

/// One running session: what it is about, every token it has used so far, and how much its
/// model is carrying. A click brings the app it runs in forward.
private struct OrbitSessionCard: View {
    let session: Conversation
    let ink: OrbitInk

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var details: String {
        [session.project, session.model, session.effort, session.branch, session.app?.localizedName]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        let accent = Palette.agent(session.agent, scheme)
        Button { SessionWindow.open(session) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    AgentGlyph(agent: session.agent, size: 12).foregroundStyle(accent)
                    Text(session.name)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(ink.primary).lineLimit(1)
                    Spacer(minLength: 8)
                    Label {
                        Text(session.stateText)
                    } icon: {
                        Image(systemName: session.stateSymbol)
                            .font(.system(size: 6))
                            .symbolEffect(.pulse, options: .repeat(.continuous), isActive: session.isBusy && !reduceMotion)
                    }
                    .labelStyle(OrbitStateLabel())
                    .foregroundStyle(session.stateColor(ink))
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let tokens = session.tokens {
                        Text(tokens.total, format: .number)
                            .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText(value: Double(tokens.total)))
                            .foregroundStyle(ink.primary)
                        Text("tokens").font(.system(size: 10.5)).foregroundStyle(ink.secondary)
                    } else {
                        Text(session.isBusy ? "Waiting for the first answer" : "Tokens unavailable")
                            .font(.system(size: 11)).foregroundStyle(ink.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(session.contextText).font(.system(size: 10.5)).monospacedDigit().foregroundStyle(ink.secondary)
                }
                Text(details).font(.system(size: 10.5)).foregroundStyle(ink.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(ink.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            // How full the context is, along the card's foot; only when the limit is known.
            .overlay(alignment: .bottomLeading) {
                if let percent = session.contextPercent {
                    GeometryReader { proxy in
                        Rectangle().fill(accent)
                            .frame(width: proxy.size.width * min(1, percent / 100), height: 2)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(hovering ? accent.opacity(0.7) : ink.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: session.tokens)
        .modifier(SessionSpeech(session: session))
    }
}

private struct OrbitStateLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title.font(.system(size: 10.5, weight: .medium))
        }
    }
}
