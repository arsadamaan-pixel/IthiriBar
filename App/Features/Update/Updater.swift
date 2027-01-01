import Observation
import OSLog
import Sparkle
import SwiftUI

/// Keeps a released copy up to date by itself. A copy built from the source names no address
/// for updates, and is left as it is.
@Observable
final class Updater: NSObject, SPUUpdaterDelegate {
    /// Whether nobody would notice a restart now.
    @ObservationIgnored var canRestart: () -> Bool = { false }
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var waiting: Task<Void, Never>?

    let isAvailable = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil

    /// Sparkle keeps both itself; it looks and loads only if they are on.
    var isAutomatic = false {
        didSet {
            guard isAutomatic != oldValue else { return }
            controller?.updater.automaticallyChecksForUpdates = isAutomatic
            controller?.updater.automaticallyDownloadsUpdates = isAutomatic
        }
    }

    func start() {
        guard isAvailable else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        isAutomatic = controller.updater.automaticallyChecksForUpdates
        self.controller = controller
    }

    func check() { controller?.checkForUpdates(nil) }

    /// The version, if it is another one than at the last start.
    func newVersion() -> String? {
        let key = "lastVersion", now = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let last = UserDefaults.standard.string(forKey: key)
        UserDefaults.standard.set(now, forKey: key)
        return last == nil || last == now ? nil : now
    }

    /// The app hardly ever quits, so an update that waits for that would wait for days.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        Log.app.notice("update \(item.displayVersionString, privacy: .public) is ready")
        waiting?.cancel()
        waiting = Task { [weak self] in
            while !Task.isCancelled {
                if self?.isAutomatic == true, self?.canRestart() == true { install() }
                try? await Task.sleep(for: .seconds(30))
            }
        }
        return true
    }
}

struct UpdateSettings: View {
    @Bindable private var updater = AppDependencies.shared.updater

    var body: some View {
        Section {
            if updater.isAvailable {
                Toggle("Update IthiriBar by itself", isOn: $updater.isAutomatic)
                LabeledContent("New version") { Button("Check now") { updater.check() } }
            } else {
                LabeledContent("Updates", value: "Off in this copy")
            }
        } footer: {
            Footnote(updater.isAvailable
                ? "Looks on GitHub every four hours. A new version is installed while no window of IthiriBar is open and \"Keep awake\" is off; nothing about you is sent."
                : "This copy was built from the source. Only a released copy updates itself.")
        }
    }
}
