//
//  ScreenshotStore.swift
//  boringNotch
//
//  Where screenshots are saved: a folder you choose, or Pictures/Mildly Interesting Notch/Screenshots.
//

import AppKit
import Defaults

enum ScreenshotStore {
    /// The real ~/Pictures folder (the sandbox hides the real home from FileManager).
    static var defaultFolder: URL? {
        guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else { return nil }
        return URL(fileURLWithPath: String(cString: home), isDirectory: true)
            .appendingPathComponent("Pictures/Mildly Interesting Notch/Screenshots", isDirectory: true)
    }

    /// Writes the PNG and returns where it went, or nil if it could not be saved.
    static func save(_ png: Data) -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let name = "Screenshot \(formatter.string(from: Date())).png"

        if let bookmark = Defaults[.screenshotFolderBookmark] {
            var stale = false
            if let folder = try? URL(
                resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale
            ) {
                let accessing = folder.startAccessingSecurityScopedResource()
                defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
                return write(png, into: folder, name: name)
            }
        }
        guard let folder = defaultFolder else { return nil }
        return write(png, into: folder, name: name)
    }

    private static func write(_ png: Data, into folder: URL, name: String) -> URL? {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(name)
            try png.write(to: url)
            return url
        } catch {
            NSLog("Could not save screenshot: \(error.localizedDescription)")
            return nil
        }
    }

    /// Lets the user pick a folder and remembers it, including permission to write there.
    @MainActor
    static func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose where screenshots are saved"
        guard panel.runModal() == .OK, let url = panel.url,
              let bookmark = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        Defaults[.screenshotFolderBookmark] = bookmark
        Defaults[.screenshotFolderPath] = url.path
    }

    static func resetFolder() {
        Defaults[.screenshotFolderBookmark] = nil
        Defaults[.screenshotFolderPath] = nil
    }
}
