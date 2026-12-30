import SwiftUI
import IthiriBarKit

/// Whether the user's home works, which lights are on and how the week was. The words are the
/// server's own; the app only reads them.
struct HomeCard: View {
    struct Content {
        let reach: HomeModel.Reach
        let status: HomeStatus?
        let lights: HomeLights?
        let week: HomeWeek?
        let rooms: [HomeRoom]?
        var onOpen: () -> Void = {}
    }

    let home: Content
    let now: Date
    let ink: OrbitInk

    private static let mint = Color(red: 0.239, green: 0.863, blue: 0.592), glow = Color(red: 1, green: 0.725, blue: 0.361)

    private var isReached: Bool { home.reach == .reached }
    private var lit: Set<String> { Set(isReached ? home.lights?.on ?? [] : []) }
    private var litRooms: [String] { (home.rooms ?? []).filter { !lit.isDisjoint(with: $0.lights) }.map(\.name) }

    var body: some View {
        Button(action: home.onOpen) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "house.fill").foregroundStyle(tone).font(.system(size: 12))
                        Text("Home").font(.system(size: 12.5, weight: .semibold))
                        Label(verdict, systemImage: symbol).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tone).padding(.leading, 4)
                    }
                    ForEach(explanation, id: \.self) {
                        Text($0).font(.system(size: 11)).foregroundStyle(ink.secondary).lineLimit(3).multilineTextAlignment(.leading)
                    }
                    if let lights = home.lights, isReached {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: lights.on.isEmpty ? "lightbulb" : "lightbulb.fill").foregroundStyle(lights.on.isEmpty ? ink.secondary : Self.glow)
                                .font(.system(size: 11)).frame(width: 14)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(lights.on.isEmpty ? "All lights off" : "\(lights.on.count) light\(lights.on.count == 1 ? "" : "s") on").font(.system(size: 12, weight: .semibold))
                                if !litRooms.isEmpty {
                                    Text(litRooms.joined(separator: ", ")).font(.system(size: 11)).foregroundStyle(ink.secondary).lineLimit(2).multilineTextAlignment(.leading)
                                }
                            }
                        }
                        HStack(spacing: 7) {
                            Image(systemName: "fan.fill").foregroundStyle(ink.agent(.geminiApp)).font(.system(size: 11)).frame(width: 14)
                            Text("Ventilation \(lights.fan)").font(.system(size: 12)).monospacedDigit()
                        }
                    }
                    if let week = home.week, isReached { weekBars(week) }
                }
                Spacer(minLength: 0)
                if let rooms = home.rooms, !rooms.isEmpty { plan(rooms).opacity(isReached ? 1 : 0.4) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .notchCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Home, \(verdict)")
        .accessibilityValue(speech)
        .accessibilityHint("Opens your home's page")
    }

    private var speech: String {
        var parts = explanation
        if let lights = home.lights, isReached {
            parts.append(lights.on.isEmpty ? "all lights off" : "\(lights.on.count) lights on" + (litRooms.isEmpty ? "" : ": " + litRooms.joined(separator: ", ")))
            parts.append("ventilation \(lights.fan)")
        }
        return parts.joined(separator: ". ")
    }

    private var tone: Color {
        guard isReached, let status = home.status else { return ink.secondary }
        switch status.state {
        case .working: return Self.mint
        case .down: return ink.level(.hot)
        case .unknown: return ink.level(.warm)
        }
    }

    private var verdict: String {
        switch home.reach {
        case .off, .reading: return "Reading\u{2026}"
        case .notReached: return "Server not reached"
        case .reached:
            switch home.status?.state {
            case .working: return "Working"
            case .down: return "Not working"
            default: return "Unknown"
            }
        }
    }

    private var symbol: String {
        guard isReached else { return home.reach == .notReached ? "wifi.slash" : "ellipsis" }
        switch home.status?.state {
        case .working: return "checkmark.circle.fill"
        case .down: return "exclamationmark.triangle.fill"
        default: return "questionmark.circle"
        }
    }

    private var explanation: [String] {
        guard isReached, let status = home.status else { return [] }
        var lines = [status.cause].compactMap { $0 }
        if status.state == .down {
            if let since = status.outageSince { lines.append("Since \(Format.clock(since, now: now))") }
            lines += [status.action].compactMap { $0 }
        }
        return lines
    }

    /// Seven thin columns: how much of each day the home worked.
    private func weekBars(_ week: HomeWeek) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(week.days.suffix(7).enumerated()), id: \.offset) { _, day in
                let share = min(1, max(0, day.pct / 100))
                VStack(spacing: 2) {
                    ZStack(alignment: .bottom) {
                        Capsule().fill(share < 0.9 ? ink.level(.hot).opacity(0.45) : ink.track)
                        Capsule().fill(Self.mint).frame(height: 20 * share)
                    }
                    .frame(width: 8, height: 20)
                    Text(initial(day.date)).font(.system(size: 8.5)).foregroundStyle(ink.secondary)
                }
            }
        }
        .tip("The last 7 days", "Worked \(Format.percent(week.uptimePercent)) of the time.")
    }

    private func initial(_ date: String) -> String {
        guard let day = try? Date(date, strategy: .iso8601.year().month().day()) else { return "" }
        var utc = Date.FormatStyle.dateTime.weekday(.narrow)
        utc.timeZone = .gmt
        return day.formatted(utc)
    }

    private func plan(_ rooms: [HomeRoom]) -> some View {
        let left = rooms.map(\.x).min() ?? 0, top = rooms.map(\.y).min() ?? 0
        let width = (rooms.map { $0.x + $0.width }.max() ?? 1) - left, height = (rooms.map { $0.y + $0.depth }.max() ?? 1) - top
        let scale = min(150 / max(width, 1), 140 / max(height, 1))
        return ZStack(alignment: .topLeading) {
            ForEach(Array(rooms.enumerated()), id: \.offset) { _, room in
                let isLit = !lit.isDisjoint(with: room.lights)
                let shape = RoundedRectangle(cornerRadius: 2.5)
                let size = CGSize(width: max(2, room.width * scale - 1.5), height: max(2, room.depth * scale - 1.5))
                shape.fill(isLit ? AnyShapeStyle(RadialGradient(colors: [Color(red: 1, green: 0.886, blue: 0.659), Self.glow, Color(red: 0.70, green: 0.416, blue: 0.133)],
                                                                center: .center, startRadius: 0, endRadius: max(size.width, size.height) * 0.7))
                           : AnyShapeStyle(Color(red: 0.165, green: 0.216, blue: 0.263)))
                    .overlay(shape.strokeBorder(.white.opacity(isLit ? 0.35 : 0.1), lineWidth: 0.7))
                    .frame(width: size.width, height: size.height)
                    .shadow(color: isLit ? Self.glow.opacity(0.75) : .clear, radius: 7)
                    .offset(x: (room.x - left) * scale, y: (room.y - top) * scale)
                    .zIndex(isLit ? 1 : 0)
            }
        }
        .frame(width: width * scale, height: height * scale, alignment: .topLeading)
    }
}
