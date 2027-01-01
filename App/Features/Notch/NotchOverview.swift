import SwiftUI
import IthiriBarKit

/// Everything on one page, hanging from the notch: the providers with their limits, the
/// sessions, and whichever of the calendar, the tools and the home are turned on.
struct NotchOverview: View {
    static let width: CGFloat = 880

    let context: OverviewContext
    let extras: NotchExtras
    let notch: CGSize
    let style: PanelStyleID
    var opacityOverride: Double? = nil
    var onNotchClicked: () -> Void = {}

    @Environment(\.colorScheme) private var scheme
    @AppStorage("showsResetClock") private var showsClock = false
    @AppStorage(OrbitStyle.animatesKey) private var animates = true
    @AppStorage(AppSettings.panelOpacityKey) private var opacity = AppSettings.defaultPanelOpacity
    @State private var showsDevices = false

    static let ink = OrbitInk(scheme: .dark, ground: .black, card: .white.opacity(0.085), line: .white.opacity(0.10),
                              track: .white.opacity(0.14), primary: .white, secondary: .white.opacity(0.64))
    private var ink: OrbitInk { scheme == .dark ? Self.ink : .ink(.light, style) }
    private var solidity: Double { opacityOverride ?? opacity }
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
            .fontDesign(ink.isLCD ? .monospaced : nil)
            .background {
                ink.ground.opacity(solidity)
                    .overlay(alignment: .top) { Color.black.frame(height: max(notch.height, 32)) }
            }
            .tipLayer()
        }
    }

    @ViewBuilder
    private func cards(now: Date) -> some View {
        VStack(spacing: Self.gap) {
            if context.drawnAgents.isEmpty {
                Text("No provider is shown. Pick them in Settings.")
                    .font(.system(size: 12)).foregroundStyle(ink.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).notchCard(ink)
            } else {
                HStack(alignment: .top, spacing: Self.gap) {
                    ForEach(context.drawnAgents) { agent in
                        NotchProviderCard(agent: agent, context: context, now: now, ink: ink, style: style, showsClock: $showsClock)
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
                            NotchPill(title: "Set up", ink: ink, action: extras.onCalendarSetUp)
                        }
                        .frame(maxWidth: showsSessions ? 304 : .infinity)
                    }
                }
                .frame(height: extras.agenda != nil || extras.calendarNeedsPermission ? rowHeight(extras.agenda, showsSessions: showsSessions) : nil)
            }
            if extras.hasTools {
                NotchToolsRow(tools: extras.tools, lid: context.lid, showsDevices: $showsDevices, ink: ink)
            }
        }
    }

    /// Of the sessions and the calendar together: what the sessions need, five at most. The
    /// calendar beside them always has room for the next meeting; its list scrolls.
    private func rowHeight(_ agenda: Agenda?, showsSessions: Bool) -> CGFloat {
        if showsSessions { return max(84, CGFloat(min(context.conversations.count, 5)) * 40 + 40) }
        let days = agenda?.days.filter { !$0.events.isEmpty } ?? []
        let events = CGFloat(days.reduce(0) { $0 + $1.events.count }) * 20 + CGFloat(days.count) * 22
        return min(216, (agenda?.next == nil ? 92 : 108) + events)
    }

    // MARK: Header and footer

    /// Its middle lies behind the notch and stays empty; a click there is a click on the notch.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 9) {
                BrandView(isDark: true, ink: nil, animates: animates).fixedSize()
                if extras.showsAddresses { AddressLines(addresses: extras.addresses, ink: Self.ink).layoutPriority(1) }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: notch.width).contentShape(Rectangle())
                .onTapGesture(perform: onNotchClicked)
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                OrbitButton(symbol: "arrow.clockwise", label: "Read the limits again", ink: Self.ink,
                            isWorking: context.isRefreshing, action: context.onRefresh)
                    .keyboardShortcut("r", modifiers: .command)
                OrbitButton(symbol: extras.showsSign ? "eye" : "eye.slash", label: extras.showsSign ? "Turn the notch off" : "Turn the notch on",
                            ink: Self.ink, action: extras.onSignToggled)
                OrbitButton(symbol: "gearshape", label: "Settings", ink: Self.ink, action: context.onSettings)
                    .keyboardShortcut(",", modifiers: .command)
                OrbitButton(symbol: "power", label: "Quit IthiriBar", ink: Self.ink, action: context.onQuit)
                    .keyboardShortcut("q", modifiers: .command)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 6)
        .frame(height: max(notch.height, 32))
        .environment(\.colorScheme, .dark)
        .fontDesign(.default)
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
                    Label("\(agent.title) reports a problem", systemImage: "exclamationmark.triangle.fill").foregroundStyle(ink.isLCD ? ink.primary : ink.level(.hot))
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
        .background { if solidity < 1 { NotchCardGround(ink: ink) } }
    }
}

/// What the notch panel shows beside the providers and sessions; nil is "turned off".
struct NotchExtras {
    var addresses = MacAddresses.choose(from: [], preferred: [])
    var showsAddresses = true
    /// Whether the closed notch shows its live figures.
    var showsSign = true
    var onSignToggled: () -> Void = {}
    var agenda: Agenda?
    var calendarNeedsPermission = false
    var onCalendarSetUp: () -> Void = {}
    /// An event's account in a word, and its calendar's colour.
    var look: ((AgendaEvent) -> (account: String, color: Color))?
    var tools: [NotchTool] = []
    var hasTools: Bool { !tools.isEmpty }
    var onSession: (Conversation) -> Void = { SessionWindow.open($0) }
}

extension View {
    func notchCard(_ ink: OrbitInk) -> some View {
        padding(12).background { NotchCardGround(ink: ink) }
    }
}

private struct NotchCardGround: View {
    let ink: OrbitInk
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(ink.ground)
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(ink.card) }
            .overlay { if contrast == .increased {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ink.primary.opacity(0.55), lineWidth: 1)
            } }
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
    let style: PanelStyleID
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
            if style == .timeline {
                VStack(spacing: 7) { limitRows(limits, stale: stale) }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: limits.count == 4 ? 2 : max(1, min(3, limits.count))), spacing: 8) {
                    limitRows(limits, stale: stale)
                }
            }
            // One for each limit that will be full before its reset; under a ring or tile it would be cut.
            ForEach(limits) { limit in
                if let forecast = context.forecast(limit, at: now) {
                    ForecastNote(forecast: forecast, title: limits.count > 1 ? limits.shortTitle(of: limit) : nil, now: now, ink: ink)
                }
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
        .notchCard(ink)
    }

    private func limitRows(_ limits: [UsageLimit], stale: String?) -> some View {
        ForEach(limits) { limit in
            NotchLimitRow(limit: limit, title: limits.shortTitle(of: limit), forecast: context.forecast(limit, at: now),
                          now: now, ink: ink, style: style, showsClock: $showsClock)
                .opacity(stale == nil ? 1 : 0.6)
        }
    }
}

private struct NotchLimitRow: View {
    let limit: UsageLimit
    let title: String
    let forecast: Date?
    let now: Date
    let ink: OrbitInk
    let style: PanelStyleID
    @Binding var showsClock: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isNew = limit.hasRolledOver(by: now)
        let used = isNew ? 0 : limit.percentUsed
        let level = Palette.level(used)
        let color = level == .calm ? ink.agent(limit.agent) : ink.level(level)
        VStack(spacing: 4) {
            switch style {
            case .orbit:
                ZStack {
                    OrbitMeter(used: used, agent: limit.agent, ink: ink, lineWidth: 5)
                    figure(used, isNew: isNew, size: 12.5)
                }
                .frame(width: 54, height: 54)
                titleAndReset
            case .tiles:
                if ink.isLCD {
                    let lit = used > 0 ? max(1, Int(used / 5)) : 0
                    ZStack {
                        Segments(range: lit..<20).fill(ink.track)
                        Segments(range: 0..<lit).fill(color)
                    }
                    .frame(height: 44)
                    figure(used, isNew: isNew, size: 14)
                } else {
                    water(used, isNew: isNew, color: color)
                }
                titleAndReset
            case .timeline:
                HStack(spacing: 5) {
                    Text(title).font(.system(size: 11)).foregroundStyle(ink.secondary).lineLimit(1).minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 2)
                    reset.fixedSize()
                    figure(used, isNew: isNew, size: 11.5).frame(minWidth: 32, alignment: .trailing)
                }
                GeometryReader { proxy in
                    Capsule().fill(ink.track).frame(height: 2).frame(maxHeight: .infinity)
                    if let place = ResetScale.place(of: limit.resetsAt, at: now) {
                        let x = 8 + (proxy.size.width - 16) * CGFloat(place)
                        Capsule().fill(ink.agent(limit.agent).opacity(ink.isLCD ? 1 : 0.6)).frame(width: max(0, x - 8), height: 2).frame(maxHeight: .infinity)
                        ZStack {
                            Pie(fraction: min(1, used / 100)).fill(color).padding(2)
                            Circle().strokeBorder(color, lineWidth: 2)
                        }
                        .frame(width: 16, height: 16)
                        // Else the line is seen through a disc that is nearly empty.
                        .background(ink.ground, in: Circle())
                        .position(x: x, y: proxy.size.height / 2)
                    }
                }
                .frame(height: 16)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: used)
        .modifier(LimitSpeech(limit: limit, now: now, showsClock: $showsClock, forecast: forecast))
    }

    /// As the large tile of the style: the figure stands in the fill, or over it while that is low.
    private func water(_ used: Double, isNew: Bool, color: Color) -> some View {
        let height: CGFloat = 60, fill = height * min(1, used / 100), isInside = used >= 50
        return ZStack {
            ink.track
            Water(fraction: min(1, used / 100)).fill(color)
            figure(used, isNew: isNew, size: 15, color: isInside ? Color(red: 0.043, green: 0.055, blue: 0.082) : ink.primary)
                .padding(isInside ? .top : .bottom, isInside ? height - fill + 7 : fill + 5)
                .frame(maxHeight: .infinity, alignment: isInside ? .top : .bottom)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func figure(_ used: Double, isNew: Bool, size: CGFloat, color: Color? = nil) -> some View {
        Text(isNew ? "new" : Format.percent(used)).font(.system(size: size, weight: .semibold)).monospacedDigit()
            .foregroundStyle(color ?? ink.figure(used)).contentTransition(.numericText(value: used))
    }

    private var titleAndReset: some View {
        VStack(spacing: 2) {
            Text(title.replacingOccurrences(of: " \u{00B7} ", with: "\n"))
                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(ink.secondary).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
            reset
        }
        .frame(maxWidth: .infinity)
    }

    private var reset: some View {
        Button { showsClock.toggle() } label: {
            Text(limit.resetText(at: now, asClock: showsClock) ?? "\u{2013}")
                .font(.system(size: 10)).monospacedDigit().foregroundStyle(ink.secondary).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        .notchCard(ink)
    }
}

// MARK: - Calendar

private struct CalendarCard: View {
    let agenda: Agenda
    let look: ((AgendaEvent) -> (account: String, color: Color))?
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
            // Together, so that beside one session only the next meeting is seen and the rest is scrolled to.
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    if let next = agenda.next {
                        HStack(alignment: .top, spacing: 9) {
                            Capsule().fill(look?(next).color ?? ink.agent(.geminiApp)).frame(width: 3, height: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(next.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                                Text(times(next)).font(.system(size: 11.5)).monospacedDigit().foregroundStyle(ink.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if let link = next.link {
                                Button { NSWorkspace.shared.open(link) } label: {
                                    Text("Join").font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.ground)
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
                    if agenda.next != nil || !days.isEmpty { ink.line.frame(height: 1) }
                    if agenda.next != nil, days.isEmpty {
                        Text("Nothing else in the next 30 days.").font(.system(size: 11.5)).foregroundStyle(ink.secondary)
                    }
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(days) { day in
                            Text(heading(day.day)).font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.secondary).padding(.top, 2)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(day.events) { row($0, on: day.day) }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard(ink)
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
        let (account, color) = look?(event) ?? (event.account, ink.agent(.geminiApp))
        // A second day of a long event has no start of its own.
        let isWhole = event.isAllDay || event.start < day
        return HStack(spacing: 7) {
            Capsule().fill(color).frame(width: 3, height: 14)
            Text(isWhole ? "All day" : clock(event.start)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(ink.secondary).frame(width: 46, alignment: .leading)
            Text(event.title).lineLimit(1)
            Spacer(minLength: 4)
            Text(account).font(.system(size: 10.5)).foregroundStyle(ink.secondary).lineLimit(1).frame(maxWidth: 70, alignment: .trailing)
        }
        .font(.system(size: 11.5))
        .accessibilityElement(children: .combine)
    }
}
