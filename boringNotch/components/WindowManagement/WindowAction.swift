//
//  WindowAction.swift
//  boringNotch
//
//  Every window management action, with its title, group, default shortcut
//  (the same ones Rectangle uses) and, for snap actions, the part of the
//  screen it fills.
//

import AppKit
import KeyboardShortcuts

enum WindowAction: String, CaseIterable, Identifiable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case maximize, almostMaximize, maximizeHeight, center, restore
    case larger, smaller
    case nextDisplay, previousDisplay

    var id: String { rawValue }

    enum Group: String, CaseIterable, Identifiable {
        case halves = "Halves"
        case quarters = "Quarters"
        case thirds = "Thirds"
        case size = "Size and Position"
        case displays = "Displays"

        var id: String { rawValue }
    }

    var group: Group {
        switch self {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf: return .halves
        case .topLeft, .topRight, .bottomLeft, .bottomRight: return .quarters
        case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds: return .thirds
        case .maximize, .almostMaximize, .maximizeHeight, .center, .restore, .larger, .smaller: return .size
        case .nextDisplay, .previousDisplay: return .displays
        }
    }

    var title: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        case .firstThird: return "First Third"
        case .centerThird: return "Center Third"
        case .lastThird: return "Last Third"
        case .firstTwoThirds: return "First Two Thirds"
        case .lastTwoThirds: return "Last Two Thirds"
        case .maximize: return "Maximize"
        case .almostMaximize: return "Almost Maximize"
        case .maximizeHeight: return "Maximize Height"
        case .center: return "Center"
        case .restore: return "Restore"
        case .larger: return "Larger"
        case .smaller: return "Smaller"
        case .nextDisplay: return "Next Display"
        case .previousDisplay: return "Previous Display"
        }
    }

    // MARK: - Shortcuts

    private var defaultShortcut: KeyboardShortcuts.Shortcut {
        let ctrlOpt: NSEvent.ModifierFlags = [.control, .option]
        switch self {
        case .leftHalf: return .init(.leftArrow, modifiers: ctrlOpt)
        case .rightHalf: return .init(.rightArrow, modifiers: ctrlOpt)
        case .topHalf: return .init(.upArrow, modifiers: ctrlOpt)
        case .bottomHalf: return .init(.downArrow, modifiers: ctrlOpt)
        case .topLeft: return .init(.u, modifiers: ctrlOpt)
        case .topRight: return .init(.i, modifiers: ctrlOpt)
        case .bottomLeft: return .init(.j, modifiers: ctrlOpt)
        case .bottomRight: return .init(.k, modifiers: ctrlOpt)
        case .firstThird: return .init(.d, modifiers: ctrlOpt)
        case .centerThird: return .init(.f, modifiers: ctrlOpt)
        case .lastThird: return .init(.g, modifiers: ctrlOpt)
        case .firstTwoThirds: return .init(.e, modifiers: ctrlOpt)
        case .lastTwoThirds: return .init(.t, modifiers: ctrlOpt)
        case .maximize: return .init(.return, modifiers: ctrlOpt)
        case .almostMaximize: return .init(.a, modifiers: ctrlOpt)
        case .maximizeHeight: return .init(.h, modifiers: ctrlOpt)
        case .center: return .init(.c, modifiers: ctrlOpt)
        case .restore: return .init(.delete, modifiers: ctrlOpt)
        case .larger: return .init(.equal, modifiers: ctrlOpt)
        case .smaller: return .init(.minus, modifiers: ctrlOpt)
        case .nextDisplay: return .init(.rightArrow, modifiers: [.control, .option, .command])
        case .previousDisplay: return .init(.leftArrow, modifiers: [.control, .option, .command])
        }
    }

    /// Built once per action, because creating a Name registers its default.
    private static let shortcutNames: [WindowAction: KeyboardShortcuts.Name] = Dictionary(
        uniqueKeysWithValues: allCases.map {
            ($0, KeyboardShortcuts.Name("window.\($0.rawValue)", default: $0.defaultShortcut))
        }
    )

    var shortcutName: KeyboardShortcuts.Name { Self.shortcutNames[self]! }

    static var allShortcutNames: [KeyboardShortcuts.Name] { allCases.map(\.shortcutName) }

    // MARK: - Geometry

    /// The part of a screen's visible area a snap action fills, as fractions
    /// from 0 to 1 with the origin at the bottom-left.
    struct Tile {
        var x0, y0, x1, y1: CGFloat
    }

    var tile: Tile? {
        let third: CGFloat = 1.0 / 3.0
        switch self {
        case .leftHalf: return Tile(x0: 0, y0: 0, x1: 0.5, y1: 1)
        case .rightHalf: return Tile(x0: 0.5, y0: 0, x1: 1, y1: 1)
        case .topHalf: return Tile(x0: 0, y0: 0.5, x1: 1, y1: 1)
        case .bottomHalf: return Tile(x0: 0, y0: 0, x1: 1, y1: 0.5)
        case .topLeft: return Tile(x0: 0, y0: 0.5, x1: 0.5, y1: 1)
        case .topRight: return Tile(x0: 0.5, y0: 0.5, x1: 1, y1: 1)
        case .bottomLeft: return Tile(x0: 0, y0: 0, x1: 0.5, y1: 0.5)
        case .bottomRight: return Tile(x0: 0.5, y0: 0, x1: 1, y1: 0.5)
        case .firstThird: return Tile(x0: 0, y0: 0, x1: third, y1: 1)
        case .centerThird: return Tile(x0: third, y0: 0, x1: 2 * third, y1: 1)
        case .lastThird: return Tile(x0: 2 * third, y0: 0, x1: 1, y1: 1)
        case .firstTwoThirds: return Tile(x0: 0, y0: 0, x1: 2 * third, y1: 1)
        case .lastTwoThirds: return Tile(x0: third, y0: 0, x1: 1, y1: 1)
        case .maximize: return Tile(x0: 0, y0: 0, x1: 1, y1: 1)
        default: return nil
        }
    }

    /// Pressing left/right half again cycles through these tiles (half, two thirds, one third).
    var cycle: [Tile]? {
        let third: CGFloat = 1.0 / 3.0
        switch self {
        case .leftHalf:
            return [Tile(x0: 0, y0: 0, x1: 0.5, y1: 1), Tile(x0: 0, y0: 0, x1: 2 * third, y1: 1), Tile(x0: 0, y0: 0, x1: third, y1: 1)]
        case .rightHalf:
            return [Tile(x0: 0.5, y0: 0, x1: 1, y1: 1), Tile(x0: third, y0: 0, x1: 1, y1: 1), Tile(x0: 2 * third, y0: 0, x1: 1, y1: 1)]
        default:
            return nil
        }
    }
}

extension WindowAction.Tile {
    /// The rectangle for this tile inside `visible`, leaving `gap` points at
    /// screen edges and half a gap between neighboring tiles.
    func rect(in visible: CGRect, gap: CGFloat) -> CGRect {
        func inset(_ onEdge: Bool) -> CGFloat { onEdge ? gap : gap / 2 }
        let left = inset(x0 <= 0.0001)
        let right = inset(x1 >= 0.9999)
        let bottom = inset(y0 <= 0.0001)
        let top = inset(y1 >= 0.9999)
        return CGRect(
            x: visible.minX + x0 * visible.width + left,
            y: visible.minY + y0 * visible.height + bottom,
            width: max((x1 - x0) * visible.width - left - right, 1),
            height: max((y1 - y0) * visible.height - bottom - top, 1)
        ).integral
    }
}
