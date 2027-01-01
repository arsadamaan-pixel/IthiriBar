import SwiftUI
import IthiriBarKit

/// Everything on one page, hanging from the notch: the providers with their limits, the
/// sessions, and whichever of the calendar, the tools and the home are turned on.
/// Always dark, because it goes on from the black of the notch.
struct NotchOverview: View {
    static let width: CGFloat = 880

    let context: OverviewContext
    let extras: NotchExtras
    let notch: CGSize
    var onNotchClicked: () -> Void = {}

    @AppStorage("showsResetClock") private var showsClock = false
    @AppStorage(OrbitStyle.animatesKey) private var animates = true
    @State private var showsDevices = false

    static let ink = OrbitInk(scheme: .dark, ground: .black, card: .white.opacity(0.085), line: .white.opacity(0.10),
                              track: .white.opacity(0.14), primary: .white, secondary: .white.opacity(0.64))
    private var ink: OrbitInk { Self.ink }
    private static let gap: CGFloat = 10

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { timeline in
            VStack(spacing: Self.gap) {
                header
                ViewThatFits(in: .vertical) {
                    cards(now: timeline.date)
                    ScrollView { cards(now: timeline.date) }.scrollBounceBehavior(.basedOnSize)
                }
                footer
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)
            .frame(maxWidth: Self.width)
            .foregroundStyle(ink.primary)
            .tipLayer()
        }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private func cards(now: Date) -> some View {
        VStack(spacing: Self.gap) {
            if context.drawnAgents.isEmpty {
                Text("No provider is shown. Pick them in Settings.")
                    .font(.system(size: 12)).foregroundStyle(ink.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).notchCard()
            } else {
                HStack(alignment: .top, spacing: Self.gap) {
                    ForEach(context.drawnAgents) { agent in
                        NotchProviderCard(agent: agent, context: context, now: now, ink: ink, showsClock: $showsClock)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            let showsSessions = context.drawnSections.contains(.conversations)
            if showsSessions || extras.agenda != nil || extras.calendarNeedsPermission {
                HStack(spacing: Self.gap) {
                    if showsSessions { NotchSessions(sessions: context.conversations, isTall: extras.agenda != nil || extras.calendarNeedsPermission, ink: ink, onOpen: extras.onSession) }
                    if let agenda = extras.agenda {
                        CalendarCard(agenda: agenda, look: extras.look, now: now, ink: ink)
                            .frame(maxWidth: showsSessions ? 304 : .infinity)
                    } else if extras.calendarNeedsPermission {
                        NotchTile(title: "Next meeting", symbol: "calendar", note: "Needs permission", noteColor: ink.secondary, ink: ink) {
                            NotchPill(title: "Set up", action: extras.onCalendarSetUp)
                        }
                        .frame(maxWidth: showsSessions ? 304 : .infinity)
                    }
                }
                .frame(height: extras.agenda != nil || extras.calendarNeedsPermission ? rowHeight(extras.agenda) : nil)
            }
            if extras.hasTools {
                NotchToolsRow(tools: extras.tools, lid: context.lid, showsDevices: $showsDevices, ink: ink)
            }
        }
    }

    /// Of the sessions and the calendar together: what the longer one needs, up to a limit.
    private func rowHeight(_ agenda: Agenda?) -> CGFloat {
        let days = agenda?.days.filter { !$0.events.isEmpty } ?? []
        let events = CGFloat(days.reduce(0) { $0 + $1.events.count }) * 20 + CGFloat(days.count) * 22
        return min(216, max(CGFloat(context.conversations.count) * 40 + 40, (agenda?.next == nil ? 92 : 108) + events))
    }

    // MARK: Header and footer

    /// Its middle lies behind the notch and stays empty; a click there is a click on the notch.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 9) {
                BrandView(isDark: true, ink: nil, animates: animates).fixedSize()
                if extras.showsAddresses { AddressLines(addresses: extras.addresses, ink: ink).layoutPriority(1) }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: notch.width).contentShape(Rectangle())
                .onTapGesture(perform: onNotchClicked)
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                OrbitButton(symbol: "chart.bar.xaxis", label: "History of the limits", ink: ink, action: extras.onHistory)
                OrbitButton(symbol: "arrow.clockwise", label: "Read the limits again", ink: ink,
                            isWorking: context.isRefreshing, action: context.onRefresh)
                    .keyboardShortcut("r", modifiers: .command)
                OrbitButton(symbol: "gearshape", label: "Settings", ink: ink, action: context.onSettings)
                    .keyboardShortcut(",", modifiers: .command)
                OrbitButton(symbol: "power", label: "Quit IthiriBar", ink: ink, action: context.onQuit)
                    .keyboardShortcut("q", modifiers: .command)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 6)
        .frame(height: max(notch.height, 32))
    }

    private var footer: some View {
        let unwell = context.drawnAgents.filter { context.statuses[$0]?.level.isIssue == true }
        return HStack(spacing: 12) {
            if unwell.isEmpty {
                TimelineView(.periodic(from: .now, by: 10)) { timeline in
                    Text(context.isRefreshing ? "Reading limits\u{2026}" : "Limits read \(OverviewContext.age(context.snapshot.readAt, timeline.date))")
                }
            }
            ForEach(unwell) { agent in
                Button { if let page = agent.statusPage { NSWorkspace.shared.open(page) } } label: {
                    Label("\(agent.title) reports a problem", systemImage: "exclamationmark.triangle.fill").foregroundStyle(ink.level(.hot))
                }
                .buttonStyle(.plain)
                .tip("\(agent.title) status", "Click to open its status page.")
            }
            Spacer()
            LiveSign(sessionsReadAt: context.sessionsReadAt, animates: animates, ink: ink)
        }
        .font(.system(size: 11))
        .foregroundStyle(ink.secondary)
        .padding(.horizontal, 8)
        .frame(height: 20)
    }
}

/// What the notch panel shows beside the providers and sessions; nil is "turned off".
struct NotchExtras {
    var addresses = MacAddresses.choose(from: [], preferred: [])
    var showsAddresses = true
    var agenda: Agenda?
    var calendarNeedsPermission = false
    var onCalendarSetUp: () -> Void = {}
    /// An event's account in a word, and its calendar's colour.
    var look: (AgendaEvent) -> (account: String, color: Color) = { ($0.account, Palette.agent(.geminiApp, .dark)) }
    var tools: [NotchTool] = []
    var hasTools: Bool { !tools.isEmpty }
    var onSession: (Conversation) -> Void = { SessionWindow.open($0) }
    var onHistory: () -> Void = {}
}

extension View {
    func notchCard() -> some View {
        padding(12).background(NotchOverview.ink.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Addresses

/// This Mac's two addresses in one line beside the name. A click copies one.
private struct AddressLines: View {
    let addresses: MacAddresses
    let ink: OrbitInk
    @State private var copied: String?

    var body: some View {
        // Long addresses are written smaller, never cut: the notch begins right after them.
        ViewThatFits(in: .horizontal) {
            row(size: 10)
            row(size: 9)
            row(size: 8)
        }
    }

    private func row(size: CGFloat) -> some View {
        HStack(spacing: 8) {
            if let local = addresses.local { line("Local", local, size) } else {
                Text("no network").font(.system(size: size)).foregroundStyle(ink.secondary)
            }
            if let tailscale = addresses.tailscale { line("Tailscale", tailscale, size) }
        }
        .fixedSize()
    }

    private func line(_ label: String, _ address: String, _ size: CGFloat) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(address, forType: .string)
            copied = address
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copied == address { copied = nil }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(label).font(.system(size: size - 1)).foregroundStyle(ink.secondary)
                Text(address).fontWeight(.medium).foregroundStyle(ink.primary.opacity(copied == address ? 0 : 0.9))
                    .overlay(alignment: .leading) { if copied == address { Text("Copied").foregroundStyle(ink.level(.calm)) } }
            }
            .font(.system(size: size)).monospacedDigit()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tip("Copy the \(label) address")
        .accessibilityLabel("\(label) address \(address)")
        .accessibilityHint("Copies it")
    }
}

// MARK: - Providers

private struct NotchProviderCard: View {
    let agent: Agent
    let context: OverviewContext
    let now: Date
    let ink: OrbitInk
    @Binding var showsClock: Bool

    var body: some View {
        let limits = context.snapshot.limits(for: agent)
        let stale = context.staleAge(of: agent, at: now)
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    AgentGlyph(agent: agent, size: 14).foregroundStyle(ink.agent(agent))
                    Text(agent.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    if let plan = context.snapshot.identities[agent]?.plan {
                        Text(plan).font(.system(size: 11)).foregroundStyle(ink.secondary).lineLimit(1)
                    }
                }
                // Its line is kept free, so the bars of all cards stand level.
                Color.clear.frame(height: 14).overlay(alignment: .leading) { ModelNote(agent: agent, snapshot: context.snapshot, size: 11, ink: ink) }
            }
            ForEach(limits) { limit in
                NotchLimitRow(limit: limit, forecast: context.forecast(limit, at: now),
                              now: now, ink: ink, showsClock: $showsClock)
                    .opacity(stale == nil ? 1 : 0.6)
            }
            let notes = [stale.map { "stale, from \($0)" }, stale != nil && context.snapshot.accounts[agent]?.action == nil ? context.snapshot.accounts[agent]?.problem : nil,
                         context.snapshot.credits[agent]?.caption].compactMap { $0 }
            if !notes.isEmpty, !limits.isEmpty {
                Text(notes.joined(separator: " \u{00B7} ")).font(.system(size: 10.5)).foregroundStyle(ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            AccountNotice(agent: agent, context: context, ink: ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard()
    }
}

private struct NotchLimitRow: View {
    let limit: UsageLimit
    let forecast: Date?
    let now: Date
    let ink: OrbitInk
    @Binding var showsClock: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isNew = limit.hasRolledOver(by: now)
        let used = isNew ? 0 : limit.percentUsed
        let level = Palette.level(used)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(limit.title.replacingOccurrences(of: " models", with: "")).foregroundStyle(ink.secondary).lineLimit(1)
                Spacer(minLength: 2)
                Button { showsClock.toggle() } label: {
                    Text(limit.resetText(at: now, asClock: showsClock) ?? "\u{2013}").foregroundStyle(ink.secondary).contentShape(Rectangle())
                }
                .buttonStyle(.plain).fixedSize()
                Text(isNew ? "new" : Format.percent(used)).fontWeight(.semibold).foregroundStyle(ink.figure(used))
                    .contentTransition(.numericText(value: used))
                    .frame(width: 36, alignment: .trailing)
            }
            .font(.system(size: 11.5)).monospacedDigit()
            GeometryReader { proxy in
                Capsule().fill(ink.track).overlay(alignment: .leading) {
                    if used > 0 {
                        Capsule().fill(level == .calm ? ink.agent(limit.agent) : ink.level(level))
                            .frame(width: max(5, proxy.size.width * min(1, used / 100)))
                    }
                }
            }
            .frame(height: 5)
            ForecastNote(forecast: forecast, now: now, ink: ink)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: used)
        .modifier(LimitSpeech(limit: limit, now: now, showsClock: $showsClock, forecast: forecast))
    }
}

// MARK: - Sessions

private struct NotchSessions: View {
    let sessions: [Conversation]
    /// Beside the calendar it takes the height of that card, and scrolls.
    let isTall: Bool
    let ink: OrbitInk
    let onOpen: (Conversation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Live sessions").font(.system(size: 12.5, weight: .semibold))
                Spacer()
                if !sessions.isEmpty {
                    Text("\(sessions.filter(\.isBusy).count) working \u{00B7} \(sessions.count) open")
                        .font(.system(size: 11)).monospacedDigit().foregroundStyle(ink.secondary)
                }
            }
            if sessions.isEmpty {
                Text("No session is running. One appears here the moment it starts.")
                    .font(.system(size: 11.5)).foregroundStyle(ink.secondary)
            } else {
                ScrollView {
                    VStack(spacing: 9) { ForEach(sessions) { CompactSession(session: $0, ink: ink, onOpen: onOpen).frame(height: 31) } }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: isTall ? nil : CGFloat(min(sessions.count, 5)) * 40 - 9)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isTall ? .infinity : nil, alignment: .topLeading)
        .notchCard()
    }
}

// MARK: - Calendar

private struct CalendarCard: View {
    let agenda: Agenda
    let look: (AgendaEvent) -> (account: String, color: Color)
    let now: Date
    let ink: OrbitInk

    var body: some View {
        let days = agenda.days.filter { !$0.events.isEmpty }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "calendar").foregroundStyle(ink.agent(.geminiApp)).font(.system(size: 12))
                Text("Next meeting").font(.system(size: 12.5, weight: .semibold))
                Spacer()
                if let next = agenda.next {
                    Text(Self.away(next, now: now)).font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(next.start.timeIntervalSince(now) < 30 * 60 ? ink.level(.warm) : ink.secondary)
                }
            }
            if let next = agenda.next {
                HStack(alignment: .top, spacing: 9) {
                    Capsule().fill(look(next).color).frame(width: 3, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                        Text(times(next)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(ink.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if let link = next.link {
                        Button { NSWorkspace.shared.open(link) } label: {
                            Text("Join").font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                                .padding(.horizontal, 14).padding(.vertical, 6).background(ink.agent(.geminiApp), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .tip("Join the call", link.host())
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("No meeting in the next 30 days.").font(.system(size: 11.5)).foregroundStyle(ink.secondary)
            }
            ink.line.frame(height: 1)
            if days.isEmpty {
                Text("Nothing else in the next 30 days.").font(.system(size: 11.5)).foregroundStyle(ink.secondary)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(days) { day in
                        Text(heading(day.day)).font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.secondary).padding(.top, 2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(day.events) { row($0, on: day.day) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard()
    }

    /// "in 25 min", or that it runs.
    static func away(_ event: AgendaEvent, now: Date) -> String {
        let left = event.start.timeIntervalSince(now)
        if left <= 0 { return "now" }
        return left < 3600 ? "in \(max(1, Int((left / 60).rounded(.up)))) min" : "in \(Format.short(left))"
    }

    private func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    private func times(_ event: AgendaEvent) -> String {
        let hours = "\(clock(event.start)) \u{2013} \(clock(event.end))"
        return Calendar.current.isDate(event.start, inSameDayAs: now) ? hours : "\(heading(event.start)), \(hours)"
    }

    private func heading(_ day: Date) -> String {
        if Calendar.current.isDate(day, inSameDayAs: now) { return "Today" }
        return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private func row(_ event: AgendaEvent, on day: Date) -> some View {
        let (account, color) = look(event)
        // A second day of a long event has no start of its own.
        let isWhole = event.isAllDay || event.start < day
        return HStack(spacing: 7) {
            Capsule().fill(color).frame(width: 3, height: 14)
            Text(isWhole ? "All day" : clock(event.start)).monospacedDigit().foregroundStyle(ink.secondary).frame(width: 46, alignment: .leading)
            Text(event.title).lineLimit(1)
            Spacer(minLength: 4)
            Text(account).font(.system(size: 10.5)).foregroundStyle(ink.secondary).lineLimit(1).frame(maxWidth: 70, alignment: .trailing)
        }
        .font(.system(size: 11.5))
        .accessibilityElement(children: .combine)
    }
}
