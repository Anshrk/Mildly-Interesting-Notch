//
//  RecordingStore.swift
//  boringNotch
//
//  Where recordings are saved: a folder you choose, or Movies/Mildly Interesting Notch.
//

import AppKit
import Defaults

enum RecordingStore {
    /// The real ~/Movies folder (the sandbox hides the real home from FileManager).
    static var defaultFolder: URL? {
        guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else { return nil }
        return URL(fileURLWithPath: String(cString: home), isDirectory: true)
            .appendingPathComponent("Movies/Mildly Interesting Notch", isDirectory: true)
    }

    struct Destination {
        let url: URL
        /// A folder you chose, whose access must be released when the recording ends.
        let scopedFolder: URL?
    }

    /// A fresh file name in the chosen folder, creating the folder if needed.
    static func nextDestination() -> Destination? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "Recording \(formatter.string(from: Date())).mp4"

        if let bookmark = Defaults[.recordingFolderBookmark] {
            var stale = false
            if let folder = try? URL(
                resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale
            ), folder.startAccessingSecurityScopedResource() {
                return Destination(url: folder.appendingPathComponent(name), scopedFolder: folder)
            }
        }
        guard let folder = defaultFolder else { return nil }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            NSLog("Could not create the recordings folder: \(error.localizedDescription)")
            return nil
        }
        return Destination(url: folder.appendingPathComponent(name), scopedFolder: nil)
    }

    @MainActor
    static func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose where recordings are saved"
        guard panel.runModal() == .OK, let url = panel.url,
              let bookmark = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        Defaults[.recordingFolderBookmark] = bookmark
        Defaults[.recordingFolderPath] = url.path
    }

    static func resetFolder() {
        Defaults[.recordingFolderBookmark] = nil
        Defaults[.recordingFolderPath] = nil
    }
}
