import AppKit
import IthiriBarKit

/// Brings the window a session runs in forward.
enum SessionWindow {
    static func open(_ session: Conversation) {
        guard let app = session.app else { return }
        // Opening a folder that VS Code has in a window brings that window forward. One it does
        // not have would open a new window, so its own list of windows is looked at first.
        guard app.bundleIdentifier == "com.microsoft.VSCode", let bundle = app.bundleURL, let folder = session.folder,
              case let open = openFolders(), open.count > 1, open.contains(folder) else {
            app.activate()
            return
        }
        NSWorkspace.shared.open([URL(filePath: folder, directoryHint: .isDirectory)], withApplicationAt: bundle, configuration: NSWorkspace.OpenConfiguration())
    }

    private struct Storage: Decodable {
        struct Windows: Decodable {
            struct Window: Decodable { let folder: String? }
            let lastActiveWindow: Window?
            let openedWindows: [Window]?
        }
        let windowsState: Windows?
    }

    private static func openFolders() -> Set<String> {
        let file = URL.applicationSupportDirectory.appending(path: "Code/User/globalStorage/storage.json")
        guard let data = try? Data(contentsOf: file), let state = (try? JSONDecoder().decode(Storage.self, from: data))?.windowsState else { return [] }
        let windows = (state.openedWindows ?? []) + [state.lastActiveWindow].compactMap { $0 }
        return Set(windows.compactMap { $0.folder.flatMap(URL.init(string:)) }.filter(\.isFileURL).map { $0.path(percentEncoded: false) })
    }
}
