#if DEBUG
import AppKit
import AVFoundation
import ScreenCaptureKit
import SwiftUI
import IthiriBarKit

/// Records the real panel opening at the notch and closing again, with sample data, for the website.
/// Only its own window is in the picture, with nothing behind it; no settings, tools or accounts are read.
enum Film {
    private static let room = CGSize(width: 920, height: 720)
    private static let notch = NotchPanelController()

    static func record(to file: URL) async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        moveDespiteReduceMotion()
        var (_, extras, snapshot) = Render.notchStates.first { $0.0 == "full" }!
        extras.showsAddresses = false
        let context = OverviewContext(snapshot: snapshot, agents: Agent.allCases, sessionsReadAt: { .now }, showsForecast: true, lid: LidSwitch())
        notch.appearance = NSAppearance(named: .darkAqua)
        notch.root = { [extras] in
            AnyView(NotchOverview(context: context, extras: extras, notch: notch.notch?.size ?? .zero, style: .orbit, opacityOverride: 1))
        }
        notch.isEnabled = true
        try await Task.sleep(for: .seconds(0.5))

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let own = content.windows.filter { $0.owningApplication?.processID == getpid() }
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }), !own.isEmpty,
              let display = content.displays.first(where: { $0.displayID == screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID })
        else { throw CocoaError(.featureUnsupported) }
        let settings = SCStreamConfiguration()
        settings.sourceRect = CGRect(x: (screen.frame.width - room.width) / 2, y: 0, width: room.width, height: room.height)
        settings.width = Int(room.width * 2)
        settings.height = Int(room.height * 2)
        settings.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        settings.pixelFormat = kCVPixelFormatType_32BGRA
        settings.backgroundColor = .clear
        settings.showsCursor = false
        settings.ignoreShadowsDisplay = true
        settings.queueDepth = 8

        let writer = try FilmWriter(file, width: settings.width, height: settings.height)
        let stream = SCStream(filter: SCContentFilter(display: display, including: own), configuration: settings, delegate: nil)
        try stream.addStreamOutput(writer, type: .screen, sampleHandlerQueue: writer.queue)
        try await stream.startCapture()
        try await Task.sleep(for: .seconds(1))
        notch.open(pinned: false)
        try await Task.sleep(for: .seconds(9))
        let stayedOpen = notch.isOpen
        notch.close()
        try await Task.sleep(for: .seconds(1))
        try await stream.stopCapture()
        await writer.finish()
        print(stayedOpen ? "Recorded \(writer.frames) pictures" : "A click closed the panel: record again")
    }

    /// The film shows the movement also on a Mac that has it turned off.
    private static func moveDespiteReduceMotion() {
        let getter = class_getInstanceMethod(NSWorkspace.self, #selector(getter: NSWorkspace.accessibilityDisplayShouldReduceMotion))!
        let never: @convention(block) (AnyObject) -> Bool = { _ in false }
        method_setImplementation(getter, imp_implementationWithBlock(never))
    }
}

/// Keeps the transparency, and each picture's own time.
private nonisolated final class FilmWriter: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "film")
    private(set) var frames = 0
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
        guard buffer.imageBuffer != nil, input.isReadyForMoreMediaData else { return }
        if frames == 0 { writer.startSession(atSourceTime: buffer.presentationTimeStamp) }
        if input.append(buffer) { frames += 1 }
    }

    func finish() async {
        input.markAsFinished()
        await writer.finishWriting()
    }
}
#endif
