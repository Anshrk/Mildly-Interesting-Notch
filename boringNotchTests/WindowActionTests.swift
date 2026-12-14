//
//  WindowActionTests.swift
//  boringNotchTests
//
//  Tests for the window snapping geometry. These are pure maths, so they need
//  no windows, permissions or helper.
//

import XCTest
@testable import Mildly_Interesting_Notch

final class WindowActionTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1200, height: 900)

    private func rect(_ action: WindowAction, gap: CGFloat = 0, in visible: CGRect? = nil) throws -> CGRect {
        let tile = try XCTUnwrap(action.tile, "\(action) should have a tile")
        return tile.rect(in: visible ?? screen, gap: gap)
    }

    func testHalves() throws {
        XCTAssertEqual(try rect(.leftHalf), CGRect(x: 0, y: 0, width: 600, height: 900))
        XCTAssertEqual(try rect(.rightHalf), CGRect(x: 600, y: 0, width: 600, height: 900))
        XCTAssertEqual(try rect(.topHalf), CGRect(x: 0, y: 450, width: 1200, height: 450))
        XCTAssertEqual(try rect(.bottomHalf), CGRect(x: 0, y: 0, width: 1200, height: 450))
    }

    func testQuarters() throws {
        XCTAssertEqual(try rect(.topLeft), CGRect(x: 0, y: 450, width: 600, height: 450))
        XCTAssertEqual(try rect(.topRight), CGRect(x: 600, y: 450, width: 600, height: 450))
        XCTAssertEqual(try rect(.bottomLeft), CGRect(x: 0, y: 0, width: 600, height: 450))
        XCTAssertEqual(try rect(.bottomRight), CGRect(x: 600, y: 0, width: 600, height: 450))
    }

    func testThirds() throws {
        XCTAssertEqual(try rect(.firstThird), CGRect(x: 0, y: 0, width: 400, height: 900))
        XCTAssertEqual(try rect(.centerThird), CGRect(x: 400, y: 0, width: 400, height: 900))
        XCTAssertEqual(try rect(.lastThird), CGRect(x: 800, y: 0, width: 400, height: 900))
        XCTAssertEqual(try rect(.firstTwoThirds), CGRect(x: 0, y: 0, width: 800, height: 900))
        XCTAssertEqual(try rect(.lastTwoThirds), CGRect(x: 400, y: 0, width: 800, height: 900))
    }

    func testMaximizeFillsTheScreen() throws {
        XCTAssertEqual(try rect(.maximize), screen)
    }

    func testRespectsTheVisibleAreaOrigin() throws {
        // A second display, or a screen with the menu bar and Dock taken off.
        let visible = CGRect(x: 1440, y: 25, width: 1000, height: 700)
        XCTAssertEqual(try rect(.leftHalf, in: visible), CGRect(x: 1440, y: 25, width: 500, height: 700))
        XCTAssertEqual(try rect(.topRight, in: visible), CGRect(x: 1940, y: 375, width: 500, height: 350))
    }

    func testGapIsFullAtScreenEdgesAndHalfBetweenNeighbours() throws {
        let left = try rect(.leftHalf, gap: 10)
        let right = try rect(.rightHalf, gap: 10)
        XCTAssertEqual(left.minX, 10, "full gap at the left screen edge")
        XCTAssertEqual(right.maxX, 1190, "full gap at the right screen edge")
        XCTAssertEqual(right.minX - left.maxX, 10, "two half gaps make one gap between windows")
        XCTAssertEqual(left.minY, 10)
        XCTAssertEqual(left.maxY, 890)
    }

    func testTilesNeverOverlapAndStayInsideTheScreenWithAGap() throws {
        let quarters: [WindowAction] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
        let rects = try quarters.map { try rect($0, gap: 8) }
        for (i, a) in rects.enumerated() {
            XCTAssertTrue(screen.contains(a), "\(quarters[i]) leaves the screen")
            for b in rects[(i + 1)...] {
                XCTAssertFalse(a.intersects(b), "\(a) overlaps \(b)")
            }
        }
    }

    func testHugeGapNeverProducesAnEmptyRectangle() throws {
        let tiny = try rect(.leftHalf, gap: 5000)
        XCTAssertGreaterThanOrEqual(tiny.width, 1)
        XCTAssertGreaterThanOrEqual(tiny.height, 1)
    }

    func testEveryTileIsInsideTheUnitSquare() {
        for action in WindowAction.allCases {
            let tiles = (action.cycle ?? []) + [action.tile].compactMap { $0 }
            for t in tiles {
                XCTAssertTrue(t.x0 >= 0 && t.y0 >= 0 && t.x1 <= 1 && t.y1 <= 1, "\(action)")
                XCTAssertTrue(t.x0 < t.x1 && t.y0 < t.y1, "\(action) has no area")
            }
        }
    }

    func testRepeatedLeftAndRightHalfCycleThroughHalfTwoThirdsAndThird() throws {
        let left = try XCTUnwrap(WindowAction.leftHalf.cycle)
        XCTAssertEqual(left.map { $0.x1 - $0.x0 }, [0.5, 2.0 / 3.0, 1.0 / 3.0].map { CGFloat($0) }, accuracy: 0.0001)
        let right = try XCTUnwrap(WindowAction.rightHalf.cycle)
        XCTAssertEqual(right.map { $0.x1 - $0.x0 }, [0.5, 2.0 / 3.0, 1.0 / 3.0].map { CGFloat($0) }, accuracy: 0.0001)
        XCTAssertTrue(right.allSatisfy { $0.x1 == 1 }, "right cycle stays anchored to the right edge")
        XCTAssertTrue(left.allSatisfy { $0.x0 == 0 }, "left cycle stays anchored to the left edge")
        XCTAssertNil(WindowAction.topHalf.cycle)
    }

    func testActionsWithoutATileAreTheNonSnapOnes() {
        let noTile = WindowAction.allCases.filter { $0.tile == nil }
        XCTAssertEqual(Set(noTile), [
            .almostMaximize, .maximizeHeight, .center, .restore,
            .larger, .smaller, .nextDisplay, .previousDisplay,
        ])
    }

    func testEveryActionHasATitleGroupAndUniqueID() {
        let ids = WindowAction.allCases.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for action in WindowAction.allCases {
            XCTAssertFalse(action.title.isEmpty)
            XCTAssertTrue(Group.allCases.contains(action.group))
        }
    }

    func testShortcutNamesAreUnique() {
        let names = WindowAction.allShortcutNames.map(\.rawValue)
        XCTAssertEqual(Set(names).count, names.count)
    }

    private typealias Group = WindowAction.Group
}

private func XCTAssertEqual(_ a: [CGFloat], _ b: [CGFloat], accuracy: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, file: file, line: line)
    for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: accuracy, file: file, line: line) }
}
