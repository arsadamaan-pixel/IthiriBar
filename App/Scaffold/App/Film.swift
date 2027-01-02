#if DEBUG
import AppKit
import AVFoundation
import ScreenCaptureKit
import SwiftUI
import IthiriBarKit

/// Records the app's real windows at work with sample data, for the website: one film for each
/// take, and the times of what happens in it. Only its own windows are in the picture, with
/// nothing behind them; no settings or accounts are read, and no tool changes anything.
enum Film {
    private static let notch = NotchPanelController()
    private static let sign = NotchSignController()
    private static let stage = FilmStage()
    private static var marks: [String: Double] = [:]

    static func record(to folder: URL, only: String?) async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        playUndisturbed()
        stage.lid.wantsLid = false
        notch.appearance = NSAppearance(named: .darkAqua)
        notch.root = { AnyView(FilmPage(stage: stage, notch: notch.notch?.size ?? .zero)) }
        notch.isEnabled = true
        try await pause(0.5)
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }), notch.notch != nil else { throw CocoaError(.featureUnsupported) }
        let width = screen.frame.width
        let atNotch = CGRect(x: (width - 920) / 2, y: 0, width: 920, height: 720)
        let takes: [(String, CGRect, CGFloat, () async throws -> Void)] = [
            ("sign", atNotch, 2, playSign), ("panel", atNotch, 2, playPanel),
            ("windows", CGRect(origin: .zero, size: screen.frame.size), 1.5, { try await playWindows(on: screen) }),
            ("styles", CGRect(x: (width - 1240) / 2, y: 60, width: 1240, height: 860), 2, { try await playStyles(on: screen) }),
        ]
        for (name, rect, scale, play) in takes where only == nil || only == name {
            marks = [:]
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let own = content.applications.first(where: { $0.processID == getpid() }),
                  let display = content.displays.first(where: { $0.displayID == screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID })
            else { throw CocoaError(.featureUnsupported) }
            let settings = SCStreamConfiguration()
            settings.sourceRect = rect
            settings.width = Int(rect.width * scale) / 2 * 2
            settings.height = Int(rect.height * scale) / 2 * 2
            settings.minimumFrameInterval = CMTime(value: 1, timescale: 60)
            settings.pixelFormat = kCVPixelFormatType_32BGRA
            settings.backgroundColor = .clear
            settings.showsCursor = false
            settings.ignoreShadowsDisplay = true
            settings.queueDepth = 8
            let writer = try FilmWriter(folder.appending(path: "\(name).mov"), width: settings.width, height: settings.height)
            let stream = SCStream(filter: SCContentFilter(display: display, including: [own], exceptingWindows: []), configuration: settings, delegate: nil)
            try stream.addStreamOutput(writer, type: .screen, sampleHandlerQueue: writer.queue)
            try await stream.startCapture()
            try await pause(0.6)
            try await play()
            mark("end")
            try await stream.stopCapture()
            await writer.finish()
            let times = marks.mapValues { $0 - writer.start }
            try JSONEncoder().encode(times).write(to: folder.appending(path: "\(name).json"))
            print(name, writer.frames, "pictures,", writer.dropped, "dropped")
        }
    }

    private static func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }
    private static func mark(_ name: String) { marks[name] = CACurrentMediaTime() }

    // MARK: Takes

    private static func playSign() async throws {
        func show(_ name: String, _ content: NotchSignController.Content) async throws {
            mark(name)
            sign.show(content, at: notch.notch, isClear: false, runs: true)
            try await pause(2.2)
        }
        func limits(_ agent: Agent, _ short: (Double, Double, String), _ weekly: (Double, Double, String)) -> NotchSignController.Content {
            .init(agent: agent, left: .init(name: "5h", percent: short.0, elapsed: short.1, detail: short.2, agent: agent),
                  right: .init(name: "7d", percent: weekly.0, elapsed: weekly.1, detail: weekly.2, agent: agent))
        }
        let sessions = stage.snapshot.conversations
        try await show("codex", limits(.codex, (46, 0.6, "2h"), (91, 0.43, "4d")))
        try await show("claude", limits(.claude, (23, 0.06, "4h 41m"), (13, 0.5, "3d 12h")))
        try await show("session", .session(sessions[0], among: sessions))
        func say(_ name: String, _ icon: some View, _ title: String, _ detail: String, _ symbol: String, _ level: Palette.Level, button: String? = nil) async throws {
            mark(name)
            let color = Palette.color(level, .dark)
            notch.say(NotchMessage(icon: AnyView(icon.foregroundStyle(level == .warm && button != nil ? color : Palette.agent(.claude, .dark))), title: title,
                                   detail: detail, symbol: symbol, color: color, button: button.map { ($0, {}) }) {})
            try await pause(5)
        }
        try await say("done", AgentGlyph(agent: .claude, size: 16), "Claude is done", "Build the live session reader", "checkmark.circle.fill", .calm)
        try await say("needs", AgentGlyph(agent: .claude, size: 16), "Claude needs you", "Rename the settings pane", "hand.raised.fill", .warm)
        try await say("meeting", Image(systemName: "calendar").font(.system(size: 16)), "Meeting in 5 min", "Design review", "bell.fill", .warm, button: "Join")
        sign.show(nil, at: nil, isClear: false, runs: false)
    }

    private static func playPanel() async throws {
        let working = Task {
            // As in the app: the sessions are read every two seconds.
            while !Task.isCancelled {
                try await pause(2)
                stage.work()
            }
        }
        defer { working.cancel() }
        mark("open")
        notch.open(pinned: false)
        try await pause(10)
        mark("tailscale")
        stage.tailscaleTurns = true
        try await pause(0.7)
        (stage.tailscaleTurns, stage.tailscaleIsOn) = (nil, true)
        try await pause(1.3)
        mark("awake")
        stage.lid.set(true)
        try await pause(2)
        mark("monitor")
        for step in 0...90 {
            let x = Double(step) / 90
            stage.brightness = 0.7 - 0.45 * sin(x * .pi) + 0.2 * x
            try await pause(1.0 / 60)
        }
        try await pause(1.5)
        mark("close")
        stage.lid.set(false)
        notch.close()
        try await pause(0.8)
    }

    /// The wheel, the outline and the places are the app's own. The two windows are made for the
    /// film and moved by it, so that no other app's window is touched.
    private static func playWindows(on screen: NSScreen) async throws {
        let size = screen.frame.size, area = CGRect(x: 0, y: 33, width: size.width, height: size.height - 33)
        func flip(_ rect: CGRect) -> CGRect { CGRect(x: screen.frame.minX + rect.minX, y: screen.frame.maxY - rect.maxY, width: rect.width, height: rect.height) }
        func window(_ kind: FilmWindow.Kind, _ rect: CGRect) -> NSWindow {
            let window = NSWindow(contentRect: flip(rect), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            window.contentView = NSHostingView(rootView: FilmWindow(kind: kind))
            window.setFrame(flip(rect), display: true)
            window.orderFrontRegardless()
            return window
        }
        let notes = window(.notes, CGRect(x: 640, y: 210, width: 620, height: 470)), code = window(.code, CGRect(x: 250, y: 320, width: 700, height: 480))
        let wheel = WindowWheel()
        func move(_ window: NSWindow, _ action: WindowAction, from point: CGPoint) async throws {
            window.orderFrontRegardless()
            mark("\(action.rawValue) wheel")
            let at = CGPoint(x: screen.frame.minX + point.x, y: screen.frame.maxY - point.y)
            wheel.show(at: at, nil)
            try await pause(0.4)
            mark("\(action.rawValue) points")
            wheel.show(at: at, action)
            let place = flip(action.frame(in: area, size: window.frame.size, gap: 10)!)
            wheel.outline(place)
            try await pause(0.6)
            wheel.hide()
            mark("\(action.rawValue) placed")
            window.setFrame(place, display: true)
            try await pause(0.65)
        }
        mark("start")
        try await pause(0.8)
        try await move(code, .leftHalf, from: CGPoint(x: 600, y: 560))
        try await move(notes, .topRight, from: CGPoint(x: 950, y: 440))
        try await move(notes, .rightHalf, from: CGPoint(x: 1130, y: 300))
        try await pause(0.6)
        notes.orderOut(nil)
        code.orderOut(nil)
    }

    private static func playStyles(on screen: NSScreen) async throws {
        let host = NSHostingView(rootView: Render.panels(.sample, statuses: [:]).allowsHitTesting(false))
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = host
        window.appearance = NSAppearance(named: .darkAqua)
        func place() {
            let size = host.fittingSize
            window.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - 80 - size.height, width: size.width, height: size.height), display: true)
        }
        place()
        window.orderFrontRegardless()
        try await pause(0.6)
        place()
        mark("dark")
        try await pause(3)
        window.appearance = NSAppearance(named: .aqua)
        mark("light")
        try await pause(3)
        window.orderOut(nil)
    }

    /// The film shows the movement also on a Mac that has it turned off, and a click of the
    /// person at this Mac does not close the panel in the middle of a take.
    private static func playUndisturbed() {
        let motion = class_getInstanceMethod(NSWorkspace.self, #selector(getter: NSWorkspace.accessibilityDisplayShouldReduceMotion))!
        let never: @convention(block) (AnyObject) -> Bool = { _ in false }
        method_setImplementation(motion, imp_implementationWithBlock(never))
        let clicks = class_getClassMethod(NSEvent.self, #selector(NSEvent.addGlobalMonitorForEvents(matching:handler:)))!
        let nobody: @convention(block) (AnyObject, UInt64, AnyObject) -> AnyObject? = { _, _, _ in nil }
        method_setImplementation(clicks, imp_implementationWithBlock(nobody))
    }
}

/// What changes while the panel is open.
@Observable
private final class FilmStage {
    var snapshot = Snapshot.sample
    var tailscaleIsOn = false
    var tailscaleTurns: Bool?
    var brightness = 0.7
    @ObservationIgnored let lid = LidSwitch()
    @ObservationIgnored private let still = Render.notchStates.first { $0.0 == "full" }!.1

    /// The two sessions at work use some more tokens.
    func work() {
        for (index, more) in [(0, Int.random(in: 21_000...48_000)), (1, Int.random(in: 6_000...19_000))] {
            let old = snapshot.conversations[index]
            guard let tokens = old.tokens else { continue }
            snapshot.conversations[index] = Conversation(
                agent: old.agent, id: old.id, name: old.name, project: old.project, isBusy: old.isBusy, pid: old.pid,
                contextPercent: old.contextPercent, contextTokens: old.contextTokens,
                tokens: SessionTokens(total: tokens.total + more, cached: tokens.cached + more * 9 / 10),
                model: old.model, effort: old.effort, branch: old.branch, lastActivity: .now)
        }
    }

    var extras: NotchExtras {
        var extras = still
        extras.showsAddresses = false
        let status = TailscaleStatus(data: Data("""
            {"BackendState":"\(tailscaleIsOn ? "Running" : "Stopped")","Self":{"HostName":"mac","Online":true},
            "Peer":{"a":{"HostName":"server","Online":true},"b":{"HostName":"phone","Online":true}}}
            """.utf8))!
        extras.tools = extras.tools.map { tool in
            switch tool {
            case .tailscale: .tailscale(.init(state: .ready(status), problem: nil, isTurning: tailscaleTurns))
            case .monitor: .monitor([.init(id: 1, name: "Monitor", brightness: brightness, isSoftware: false)]) { _, _ in }
            default: tool
            }
        }
        return extras
    }
}

private struct FilmPage: View {
    let stage: FilmStage
    let notch: CGSize

    var body: some View {
        NotchOverview(context: OverviewContext(snapshot: stage.snapshot, agents: Agent.allCases, sessionsReadAt: { .now }, showsForecast: true, lid: stage.lid),
                      extras: stage.extras, notch: notch, style: .orbit, opacityOverride: 1)
    }
}

/// A window to move about.
private struct FilmWindow: View {
    enum Kind { case notes, code }
    let kind: Kind

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 12, height: 12) }
                Spacer()
                Text(kind == .notes ? "Notes" : "hello.swift").font(.system(size: 13, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }
            .padding(.horizontal, 14).frame(height: 38).background(.white.opacity(kind == .notes ? 0.5 : 0.06))
            Group {
                if kind == .notes {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Today").font(.system(size: 26, weight: .bold))
                        ForEach(["Review the new design", "Answer the agent's question", "Write the release notes", "Go for a walk"], id: \.self) {
                            Label($0, systemImage: "circle").font(.system(size: 16))
                        }
                    }
                } else {
                    Text(verbatim: """
                    import Foundation

                    struct Greeting {
                        let name: String

                        func text() -> String {
                            "Hello, \\(name)!"
                        }
                    }

                    let greeting = Greeting(name: "notch")
                    print(greeting.text())
                    """).font(.system(size: 15, design: .monospaced)).lineSpacing(5)
                }
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(kind == .notes ? Color(white: 0.12) : Color(red: 0.8, green: 0.84, blue: 1))
        .background(kind == .notes ? Color(red: 0.98, green: 0.96, blue: 0.9) : Color(red: 0.09, green: 0.1, blue: 0.17))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .ignoresSafeArea()
    }
}

/// Keeps the transparency, and each picture's own time.
private nonisolated final class FilmWriter: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "film")
    private(set) var frames = 0, dropped = 0
    private(set) var start = 0.0
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput

    init(_ file: URL, width: Int, height: Int) throws {
        try? FileManager.default.removeItem(at: file)
        writer = try AVAssetWriter(outputURL: file, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.proRes4444,
                                                                       AVVideoWidthKey: width, AVVideoHeightKey: height])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        writer.startWriting()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard buffer.imageBuffer != nil else { return }
        guard input.isReadyForMoreMediaData else { dropped += 1; return }
        if frames == 0 {
            writer.startSession(atSourceTime: buffer.presentationTimeStamp)
            start = buffer.presentationTimeStamp.seconds
        }
        if input.append(buffer) { frames += 1 }
    }

    func finish() async {
        input.markAsFinished()
        await writer.finishWriting()
    }
}
#endif
