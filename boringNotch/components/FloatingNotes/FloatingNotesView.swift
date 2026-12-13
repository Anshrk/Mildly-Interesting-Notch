//
//  FloatingNotesView.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct FloatingNotesView: View {
    @ObservedObject var manager: FloatingNotesManager
    @Default(.floatingNotesFontSize) private var fontSize
    @Default(.floatingNotesMonospaced) private var monospaced
    @Default(.floatingNotesSidebarVisible) private var sidebarVisible
    @Default(.floatingNotesTransparent) private var transparent

    var body: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                sidebar
                    .frame(width: 170)
                    .transition(.move(edge: .leading).combined(with: .opacity))
                Divider()
            }
            editor
        }
        .background {
            // Solid black matches the notch; the frosted look is optional.
            if transparent {
                Rectangle().fill(.regularMaterial)
            } else {
                Color.black
            }
        }
        // The notch is always dark, so the notes are too, whatever the Mac's appearance is.
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.18), value: sidebarVisible)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Notes").font(.headline)
                Spacer()
                Button {
                    manager.favoritesOnly.toggle()
                } label: {
                    Image(systemName: manager.favoritesOnly ? "star.fill" : "star")
                        .foregroundStyle(manager.favoritesOnly ? Color.yellow : Color.secondary)
                }
                .buttonStyle(.borderless)
                .help("Show favorites only")
                Button {
                    manager.createNote()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.borderless)
                .help("New note")
            }
            .padding(.horizontal, 10)
            .padding(.top, 28)
            .padding(.bottom, 6)

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search notes", text: $manager.searchText)
                    .textFieldStyle(.plain)
                if !manager.searchText.isEmpty {
                    Button {
                        manager.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
            .padding(.horizontal, 8)
            .padding(.bottom, 6)

            List(selection: $manager.selectedID) {
                ForEach(manager.visibleNotes) { note in
                    row(note)
                        .tag(note.id)
                        .contextMenu { actions(for: note.id) }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .overlay {
                if manager.visibleNotes.isEmpty {
                    Text("No notes found").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func row(_ note: FloatingNote) -> some View {
        HStack(spacing: 4) {
            if note.pinned {
                Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
            }
            Text(note.title).lineLimit(1)
            Spacer(minLength: 0)
            if note.favorite {
                Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
            }
        }
    }

    // MARK: - Editor

    @ViewBuilder
    private var editor: some View {
        if let id = manager.selectedID, let note = manager.note(id) {
            VStack(spacing: 0) {
                MarkdownEditor(
                    text: Binding(
                        get: { manager.note(id)?.text ?? "" },
                        set: { manager.updateText($0, for: id) }
                    ),
                    config: .init(fontSize: fontSize, monospaced: monospaced),
                    onContentHeight: { manager.contentHeightChanged($0) }
                )
                .padding(.top, 22)
                .padding(.horizontal, 4)
                .id(id)

                footer(for: note)
            }
        } else {
            Color.clear
        }
    }

    private func footer(for note: FloatingNote) -> some View {
        HStack(spacing: 8) {
            Button {
                sidebarVisible.toggle()
            } label: {
                Image(systemName: "sidebar.left")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("\\", modifiers: .command)
            .help(sidebarVisible ? "Hide sidebar (⌘\\)" : "Show sidebar (⌘\\)")
            Button {
                transparent.toggle()
            } label: {
                Image(systemName: transparent ? "circle.lefthalf.filled" : "circle.fill")
            }
            .buttonStyle(.borderless)
            .help(transparent ? "Switch to a solid black background" : "Switch to a see-through background")
            if !sidebarVisible {
                Button {
                    manager.createNote()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.borderless)
                .help("New note")
            }
            Text(manager.statusMessage ?? stats(for: note)).lineLimit(1)
            Spacer()
            Button {
                manager.togglePinned(note.id)
            } label: {
                Image(systemName: note.pinned ? "pin.fill" : "pin")
            }
            .buttonStyle(.borderless)
            .help(note.pinned ? "Unpin" : "Pin to top")
            Button {
                manager.toggleFavorite(note.id)
            } label: {
                Image(systemName: note.favorite ? "star.fill" : "star")
                    .foregroundStyle(note.favorite ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.borderless)
            .help(note.favorite ? "Remove from favorites" : "Add to favorites")
            Menu {
                actions(for: note.id)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func stats(for note: FloatingNote) -> String {
        let read = note.readMinutes < 1 ? "< 1 min read" : "\(note.readMinutes) min read"
        return "\(note.wordCount) words · \(note.characterCount) chars · \(read)"
    }

    // MARK: - Shared actions

    @ViewBuilder
    private func actions(for id: UUID) -> some View {
        let note = manager.note(id)
        Button(note?.pinned == true ? "Unpin" : "Pin to Top") { manager.togglePinned(id) }
        Button(note?.favorite == true ? "Remove from Favorites" : "Add to Favorites") { manager.toggleFavorite(id) }
        Divider()
        Button("Duplicate") { manager.duplicate(id) }
        Button("Add Tutorial Note") { manager.createTutorialNote() }
        Button("Copy as Markdown") { manager.copyMarkdown(id) }
        Button("Export…") { manager.export(id) }
        Button("Share via AirDrop…") { manager.shareViaAirDrop(id) }
        Divider()
        Button("Delete", role: .destructive) { manager.deleteNote(id) }
    }
}
