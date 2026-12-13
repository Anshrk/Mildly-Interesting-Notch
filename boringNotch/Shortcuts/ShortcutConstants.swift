//
//  Constants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 16/08/2024.
//

import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    static let clipboardHistoryPanel = Self("clipboardHistoryPanel", default: .init(.v, modifiers: [.control, .command]))
    static let screenshotArea = Self("screenshotArea", default: .init(.two, modifiers: [.command, .shift]))
    static let screenshotFullscreen = Self("screenshotFullscreen", default: .init(.one, modifiers: [.command, .shift]))
    static let screenshotWindow = Self("screenshotWindow", default: .init(.w, modifiers: [.control, .option, .shift]))
    static let screenshotText = Self("screenshotText", default: .init(.o, modifiers: [.control, .option, .command]))
    static let screenshotColor = Self("screenshotColor", default: .init(.c, modifiers: [.control, .option, .shift]))
    static let recordingArea = Self("recordingArea", default: .init(.r, modifiers: [.control, .option, .shift]))
    static let recordingFullscreen = Self("recordingFullscreen", default: .init(.g, modifiers: [.control, .option, .shift]))
    static let toggleSneakPeek = Self("toggleSneakPeek", default: .init(.h, modifiers: [.command, .shift]))
    static let toggleFloatingNotes = Self("toggleFloatingNotes", default: .init(.n, modifiers: [.option, .command]))
    static let toggleNotchOpen = Self("toggleNotchOpen", default: .init(.i, modifiers: [.command, .shift]))
}
