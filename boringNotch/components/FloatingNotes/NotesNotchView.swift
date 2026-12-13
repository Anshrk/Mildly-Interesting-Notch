//
//  NotesNotchView.swift
//  boringNotch
//
//  Notes tab: a compact list of notes. Clicking one opens it in the floating panel.
//

import SwiftUI

struct NotesNotchView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var manager = FloatingNotesManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Notes")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.gray)
                Spacer()
                Button {
                    manager.show()
                    vm.close()
                } label: {
                    Label("Open", systemImage: "macwindow")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.gray)
                .help("Open the floating notes window")
                Button {
                    open(manager.createNote())
                } label: {
                    Label("New", systemImage: "square.and.pencil")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.gray)
            }

            if manager.notes.isEmpty {
                Text("No notes yet.\nPress New to write one.")
                    .font(.system(size: 12))
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(manager.sortedNotes) { note in
                            NotesNotchRow(note: note) { open(note.id) }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { manager.loadIfNeeded() }
    }

    private func open(_ id: UUID) {
        manager.show(selecting: id)
        vm.close()
    }
}

private struct NotesNotchRow: View {
    let note: FloatingNote
    let onTap: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                if note.pinned {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.gray)
                }
                Text(note.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if note.favorite {
                    Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.yellow)
                }
                Text("\(note.wordCount)w")
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(hovering ? 0.12 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
