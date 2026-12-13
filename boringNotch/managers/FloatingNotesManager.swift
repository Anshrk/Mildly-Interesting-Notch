//
//  FloatingNotesManager.swift
//  boringNotch
//
//  Stores floating notes as one Markdown file per note and owns the
//  always-on-top notes panel. Does nothing until the panel is first shown.
//
//  Notes are plain `<uuid>.md` files. Pinned/favorite flags live in a small
//  `meta.json` beside them so the Markdown files stay clean.
//

import AppKit
import Combine
import Defaults

struct FloatingNote: Identifiable, Equatable {
    let id: UUID
    var text: String
    var modified: Date
    var pinned = false
    var favorite = false

    /// First non-empty line, used as the title in lists.
    var title: String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        guard var title = line else { return "New Note" }
        while title.hasPrefix("#") { title.removeFirst() }
        title = title.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? "New Note" : title
    }

    var wordCount: Int { text.split { $0.isWhitespace || $0.isNewline }.count }
    var characterCount: Int { text.count }
    /// Reading time in minutes at 200 words per minute, 0 for very short notes.
    var readMinutes: Int { Int((Double(wordCount) / 200).rounded(.up)) }
}

private struct NoteMeta: Codable {
    var pinned = false
    var favorite = false
}

@MainActor
final class FloatingNotesManager: ObservableObject {
    static let shared = FloatingNotesManager()

    @Published private(set) var notes: [FloatingNote] = []
    @Published var selectedID: UUID?
    @Published var searchText = ""
    @Published var favoritesOnly = false
    /// A short message shown in the notes footer (for example "Link copied").
    @Published private(set) var statusMessage: String?
    private var statusTask: Task<Void, Never>?

    private let directory: URL
    private var saveTasks: [UUID: Task<Void, Never>] = [:]
    private var panel: FloatingNotesPanel?

    private init() {
        let fm = FileManager.default
        let support = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        directory = support.appendingPathComponent("boringNotch/Notes", isDirectory: true)
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    // MARK: - Lists

    /// Notes to show: filtered by search and favorites, pinned first, then newest first.
    var visibleNotes: [FloatingNote] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        return notes
            .filter { !favoritesOnly || $0.favorite }
            .filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) }
            .sorted {
                if $0.pinned != $1.pinned { return $0.pinned }
                return $0.modified > $1.modified
            }
    }

    /// All notes, pinned first, for the compact notch list.
    var sortedNotes: [FloatingNote] {
        notes.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            return $0.modified > $1.modified
        }
    }

    func note(_ id: UUID?) -> FloatingNote? {
        guard let id else { return nil }
        return notes.first { $0.id == id }
    }

    // MARK: - Panel

    var isVisible: Bool { panel?.isVisible ?? false }

    func toggle() {
        guard Defaults[.floatingNotesEnabled] else { return }
        isVisible ? hide() : show()
    }

    /// Shows the panel, optionally jumping to a specific note.
    func show(selecting id: UUID? = nil) {
        guard Defaults[.floatingNotesEnabled] else { return }
        ensureLoaded()
        if let id, notes.contains(where: { $0.id == id }) { selectedID = id }
        if selectedID == nil { selectedID = sortedNotes.first?.id }

        if panel == nil { panel = FloatingNotesPanel(manager: self) }
        panel?.alphaValue = Defaults[.floatingNotesOpacity]
        // Showing without activating the app keeps the frontmost app's focus
        // until the user clicks into the notes.
        panel?.orderFrontRegardless()
    }

    func hide() {
        flushPendingSaves()
        panel?.orderOut(nil)
    }

    /// Called when the feature is switched off in Settings.
    func disable() {
        hide()
        panel = nil
    }

    func applyOpacity() {
        panel?.alphaValue = Defaults[.floatingNotesOpacity]
    }

    /// The editor reports how tall its text is; the panel follows if auto-size is on.
    func contentHeightChanged(_ height: CGFloat) {
        guard Defaults[.floatingNotesAutoSize] else { return }
        panel?.fit(toContentHeight: height)
    }

    // MARK: - Notes

    /// Loads notes once, and creates the first note on a fresh install.
    func ensureLoaded() {
        if notes.isEmpty { load() }
        if notes.isEmpty { createTutorialNote() }
    }

    /// Adds the pinned tutorial note. It is the first note on a fresh install.
    func createTutorialNote() {
        let id = createNote(text: NotesTutorial.text)
        togglePinned(id)
    }

    /// Loads notes for read-only views (the notch list) without creating a first note.
    func loadIfNeeded() {
        if notes.isEmpty { load() }
    }

    func load() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey]
        )) ?? []
        let meta = loadMeta()

        notes = urls.compactMap { url in
            guard url.pathExtension == "md",
                  let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                  let text = try? String(contentsOf: url, encoding: .utf8)
            else { return nil }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            let m = meta[id.uuidString]
            return FloatingNote(id: id, text: text, modified: date, pinned: m?.pinned ?? false, favorite: m?.favorite ?? false)
        }
    }

    @discardableResult
    func createNote(text: String = "") -> UUID {
        let note = FloatingNote(id: UUID(), text: text, modified: Date())
        notes.insert(note, at: 0)
        selectedID = note.id
        searchText = ""
        writeToDisk(note)
        return note.id
    }

    func duplicate(_ id: UUID) {
        guard let note = note(id) else { return }
        createNote(text: note.text)
    }

    func deleteNote(_ id: UUID) {
        saveTasks[id]?.cancel()
        saveTasks[id] = nil
        try? FileManager.default.removeItem(at: fileURL(for: id))
        notes.removeAll { $0.id == id }
        if selectedID == id { selectedID = sortedNotes.first?.id }
        if notes.isEmpty { createNote() }
        saveMeta()
    }

    func updateText(_ text: String, for id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }),
              notes[index].text != text else { return }
        notes[index].text = text
        notes[index].modified = Date()
        scheduleSave(id)
    }

    func togglePinned(_ id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].pinned.toggle()
        saveMeta()
    }

    func toggleFavorite(_ id: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].favorite.toggle()
        saveMeta()
    }

    // MARK: - Export

    func copyMarkdown(_ id: UUID) {
        guard let note = note(id) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(note.text, forType: .string)
    }

    /// Saves the note as a `.md` file wherever the user picks.
    func export(_ id: UUID) {
        guard let note = note(id) else { return }
        let save = NSSavePanel()
        // No fixed type, so the name and extension can be changed freely.
        save.allowsOtherFileTypes = true
        save.isExtensionHidden = false
        save.nameFieldStringValue = suggestedFileName(for: note)
        save.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        save.begin { response in
            guard response == .OK, let url = save.url else { return }
            try? note.text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Sharing and file names

    private func showStatus(_ message: String) {
        statusMessage = message
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.statusMessage = nil
        }
    }

    /// The default file extension from Settings, without dots or spaces. Falls back to "md".
    static var defaultExtension: String {
        let cleaned = Defaults[.floatingNotesDefaultExtension].trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines))
        return cleaned.isEmpty ? "md" : cleaned
    }

    /// A file name for a note: its title plus the default extension.
    func suggestedFileName(for note: FloatingNote) -> String {
        "\(Self.cleanBaseName(note.title)).\(Self.defaultExtension)"
    }

    private static func cleanBaseName(_ text: String) -> String {
        let cleaned = text
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let name = String(cleaned.prefix(60)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Note" : name
    }

    /// Makes a typed file name safe, and adds the default extension if there is none.
    private func sanitizedFileName(_ typed: String, for note: FloatingNote) -> String {
        var name = typed
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.hasPrefix(".") { return suggestedFileName(for: note) }
        if (name as NSString).pathExtension.isEmpty { name += ".\(Self.defaultExtension)" }
        return name
    }

    /// Asks for a file name (default: title + default extension), then opens the AirDrop picker.
    func shareViaAirDrop(_ id: UUID) {
        guard let note = note(id) else { return }
        guard !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showStatus("Nothing to share: the note is empty")
            return
        }

        let alert = NSAlert()
        alert.messageText = "Share via AirDrop"
        alert.informativeText = "File name. You can change the extension too."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.stringValue = suggestedFileName(for: note)
        alert.accessoryView = field
        alert.addButton(withTitle: "Share")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        // A fresh temporary folder each time, so old shares don't pile up.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotesShare", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(sanitizedFileName(field.stringValue, for: note))
        do {
            try note.text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            showStatus("Couldn't prepare the file: \(error.localizedDescription)")
            return
        }

        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: [url]) else {
            showStatus("AirDrop isn't available. Turn on Wi-Fi and Bluetooth.")
            return
        }
        service.perform(withItems: [url])
    }

    // MARK: - Persistence

    private func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).md")
    }

    private var metaURL: URL { directory.appendingPathComponent("meta.json") }

    private func loadMeta() -> [String: NoteMeta] {
        guard let data = try? Data(contentsOf: metaURL),
              let meta = try? JSONDecoder().decode([String: NoteMeta].self, from: data)
        else { return [:] }
        return meta
    }

    private func saveMeta() {
        var meta: [String: NoteMeta] = [:]
        for note in notes where note.pinned || note.favorite {
            meta[note.id.uuidString] = NoteMeta(pinned: note.pinned, favorite: note.favorite)
        }
        if let data = try? JSONEncoder().encode(meta) {
            try? data.write(to: metaURL, options: .atomic)
        }
    }

    private func writeToDisk(_ note: FloatingNote) {
        try? note.text.write(to: fileURL(for: note.id), atomically: true, encoding: .utf8)
    }

    /// Debounced autosave so typing does not hit the disk on every keystroke.
    private func scheduleSave(_ id: UUID) {
        saveTasks[id]?.cancel()
        saveTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self,
                  let note = self.notes.first(where: { $0.id == id }) else { return }
            self.writeToDisk(note)
            self.saveTasks[id] = nil
        }
    }

    /// Writes any note whose debounce has not fired yet. Also used on quit.
    func flushPendingSaves() {
        for id in saveTasks.keys {
            saveTasks[id]?.cancel()
            if let note = notes.first(where: { $0.id == id }) { writeToDisk(note) }
        }
        saveTasks.removeAll()
    }
}
