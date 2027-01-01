import AppKit
import SwiftUI
import IthiriBarKit

// What more than one style draws or says.

extension OverviewContext {
    static func age(_ date: Date, _ now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        return seconds < 60 ? "just now" : "\(Format.short(seconds, coarse: true)) ago"
    }

    /// How old an agent's figures are, once they are doubtful.
    func staleAge(of agent: Agent, at now: Date) -> String? {
        guard snapshot.isStale(agent, at: now) else { return nil }
        return snapshot.lastWritten[agent].map { Self.age($0, now) }
    }
}

extension UsageLimit {
    /// When it starts over, as time left or as a clock; nil when that is not known.
    func resetText(at now: Date, asClock: Bool) -> String? {
        guard let resetsAt, !hasRolledOver(by: now) else { return nil }
        return asClock ? Format.clock(resetsAt, now: now) : Format.short(resetsAt.timeIntervalSince(now))
    }
}

extension Conversation {
    /// The app the session runs in.
    var app: NSRunningApplication? {
        appPID.flatMap { NSRunningApplication(processIdentifier: pid_t($0)) }
    }

    /// What it is doing, never by colour alone.
    var stateText: String { isWaiting ? "Needs you" : isBusy ? "Working" : "Idle" }
    var stateSymbol: String { isWaiting ? "hand.raised.fill" : isBusy ? "circle.fill" : "circle" }
    func stateColor(_ ink: OrbitInk) -> Color { isWaiting ? ink.level(.warm) : isBusy ? ink.level(.calm) : ink.secondary }

    var contextText: String {
        guard let contextTokens else { return "" }
        let share = contextPercent.map { " \u{00B7} \(Format.percent($0))" } ?? ""
        return "context \(Format.compact(contextTokens))\(share)"
    }
}

/// A limit's row as one sentence for VoiceOver, and its tip.
struct LimitSpeech: ViewModifier {
    let limit: UsageLimit
    let now: Date
    @Binding var showsClock: Bool
    var forecast: Date?

    func body(content: Content) -> some View {
        let isNew = limit.hasRolledOver(by: now)
        let reset = limit.resetText(at: now, asClock: showsClock).map { "resets \(showsClock ? "at" : "in") \($0)" } ?? "no reset time"
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(limit.title)
            .accessibilityValue(isNew ? "new window started" : "\(Format.percent(limit.percentUsed)) used, \(reset)" + (forecast.map { ", forecast: full in about \(Format.short($0.timeIntervalSince(now)))" } ?? ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showsClock.toggle() }
            .tip(limit.fullName.map { "\($0) \u{00B7} \(limit.title)" } ?? limit.title,
                 isNew ? "A new window has started; its figure arrives with the next read." : "Click the time to switch between time left and clock time.")
    }
}

/// "forecast: full in about 1h 37m", under the limit it is about.
struct ForecastNote: View {
    let forecast: Date?
    /// Which limit, where the note does not stand under it.
    var title: String?
    let now: Date
    let ink: OrbitInk

    var body: some View {
        if let forecast {
            Text("\(title ?? "forecast"): full in about \(Format.short(forecast.timeIntervalSince(now)))")
                .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(ink.level(.warm)).lineLimit(1).minimumScaleFactor(0.85)
        }
    }
}

/// A session's row as one sentence for VoiceOver, and its tip.
struct SessionSpeech: ViewModifier {
    let session: Conversation

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(session.agent.title) session, \(session.project), \(session.stateText.lowercased())")
            .accessibilityValue([Conversation.modelLine(session.model, session.effort), session.tokens.map { "\($0.total) tokens" }, session.contextText]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
            .tip(session.tokens.map { "\($0.total.formatted()) tokens, \($0.cached.formatted()) of them from cache" },
                 session.app.flatMap(\.localizedName).map { "Click to bring \($0) forward." })
    }
}

/// The model and effort an agent runs now, or ran last.
struct ModelNote: View {
    let agent: Agent
    let snapshot: Snapshot
    let size: CGFloat
    let ink: OrbitInk

    var body: some View {
        if let model = snapshot.modelNote(of: agent) {
            let isRunning = snapshot.runningModel(of: agent) != nil
            Text(model).font(.system(size: size, weight: isRunning ? .medium : .regular))
                .foregroundStyle(isRunning ? ink.agent(agent) : ink.secondary)
                .lineLimit(1)
                // The line may be cut short; the tip has all of it.
                .tip(model, isRunning ? "Running now: the session at work, or the last one open."
                    : "Last used: the newest session recorded on this Mac.")
        }
    }
}

/// Why an agent has no figures, and the button that does something about it.
struct AccountNotice: View {
    let agent: Agent
    let context: OverviewContext
    let ink: OrbitInk

    var body: some View {
        let account = context.snapshot.accounts[agent]
        if context.snapshot.limits(for: agent).isEmpty || account?.action != nil || context.retryableAgents.contains(agent)
            || (account?.problem != nil && context.readingAgents.contains(agent)) {
            HStack(alignment: .firstTextBaseline) {
                Text(account?.action?.explanation(for: agent) ?? unavailable(account))
                    .font(.system(size: 11)).foregroundStyle(ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 10)
                if let action = account?.action {
                    Button(action.title) { context.onAccountAction(agent, action) }.controlSize(.small)
                } else if context.retryableAgents.contains(agent) {
                    Button("Try again") { context.onRetry(agent) }.controlSize(.small)
                }
            }
        }
    }

    private func unavailable(_ account: AccountStatus?) -> String {
        guard agent.isInstalled else { return "\(agent.title) is not installed on this Mac." }
        if context.readingAgents.contains(agent) { return "Reading\u{2026}" }
        // The old figures are still there, and the line that calls them stale says why.
        if !context.snapshot.limits(for: agent).isEmpty { return "Last read failed." }
        return account?.problem.map { "Unavailable: \($0)." } ?? "Reading\u{2026}"
    }
}

// MARK: - Tiles and Timeline

/// The line between two providers: thin, or dashed on the LCD.
struct PanelRule: View {
    let ink: OrbitInk

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: proxy.size.width, y: 0.5))
            }
            .stroke(ink.line, style: StrokeStyle(lineWidth: 1, dash: ink.isLCD ? [3, 2] : []))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

/// A provider's line: its name, model and effort, then the plan. Under it, that its figures
/// are stale and why, and its credits: beside the model they would cut its name short.
struct ProviderLine: View {
    let agent: Agent
    let context: OverviewContext
    let now: Date
    let ink: OrbitInk

    var body: some View {
        let account = context.snapshot.accounts[agent]
        let stale = context.staleAge(of: agent, at: now)
        // An account with an action explains its problem beside the button.
        let notes = [stale.map { "stale, from \($0)" }, stale != nil && account?.action == nil ? account?.problem : nil,
                     context.snapshot.credits[agent]?.caption].compactMap { $0 }
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                AgentGlyph(agent: agent, size: 14).foregroundStyle(ink.agent(agent))
                    .alignmentGuide(.firstTextBaseline) { $0.height * 0.84 }
                Text(agent.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(ink.primary).fixedSize()
                ModelNote(agent: agent, snapshot: context.snapshot, size: 11.5, ink: ink)
                Spacer(minLength: 4)
                if let plan = context.snapshot.identities[agent]?.plan {
                    Text(plan).font(.system(size: 11)).foregroundStyle(ink.secondary).fixedSize()
                }
            }
            if !notes.isEmpty, !context.snapshot.limits(for: agent).isEmpty {
                Text(notes.joined(separator: " \u{00B7} "))
                    .font(.system(size: 11, weight: stale == nil ? .regular : .medium))
                    .foregroundStyle(stale == nil ? ink.secondary : ink.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 20)
            }
        }
    }
}

/// A running session in two lines. A click brings the app it runs in forward.
struct CompactSession: View {
    let session: Conversation
    let ink: OrbitInk
    var onOpen: (Conversation) -> Void = { SessionWindow.open($0) }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { onOpen(session) } label: {
            HStack(alignment: .top, spacing: 8) {
                AgentGlyph(agent: session.agent, size: 14).foregroundStyle(ink.agent(session.agent)).padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.name).font(.system(size: 12)).foregroundStyle(ink.primary)
                    Text([Conversation.modelLine(session.model, session.effort) ?? session.project, session.contextText]
                        .filter { !$0.isEmpty }.joined(separator: " \u{00B7} "))
                        .font(.system(size: 11)).foregroundStyle(ink.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if let tokens = session.tokens {
                        Text("\(tokens.total.formatted()) tokens")
                            .font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(ink.primary)
                            .contentTransition(.numericText(value: Double(tokens.total)))
                    } else {
                        Text(session.isBusy ? "Waiting for tokens" : "Tokens unavailable")
                            .font(.system(size: 11)).foregroundStyle(ink.secondary)
                    }
                    HStack(spacing: 4) {
                        Image(systemName: session.stateSymbol).font(.system(size: session.isWaiting ? 9 : 6))
                        Text(session.stateText).font(.system(size: 11))
                    }
                    .foregroundStyle(session.stateColor(ink))
                }
                .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: session.tokens)
        .modifier(SessionSpeech(session: session))
    }
}
