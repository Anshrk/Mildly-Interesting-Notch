//
//  PluginTests.swift
//  boringNotchTests
//
//  Manifest rules, the JavaScript sandbox and its permissions, UI limits, and the example plugin.
//

import XCTest
@testable import Mildly_Interesting_Notch

final class PluginTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("plugin-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    // MARK: helpers

    private func manifestJSON(id: String = "demo", extra: String = "") -> String {
        """
        {"id":"\(id)","name":"Demo","version":"1.0.0","description":"A demo.","author":"Me","apiVersion":1\(extra)}
        """
    }

    private func makePlugin(id: String = "demo", js: String, permissions: [String] = [], services: PluginServices = PluginServices()) throws -> PluginRuntime {
        let dir = root.appendingPathComponent(id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let manifest = try PluginManifest.parse(Data(manifestJSON(id: id).utf8))
        try js.write(to: dir.appendingPathComponent("index.js"), atomically: true, encoding: .utf8)
        let runtime = PluginRuntime(manifest: manifest, directory: dir, dataDirectory: root.appendingPathComponent("data-\(id)"),
                                    granted: Set(permissions), services: services)
        try runtime.load()
        return runtime
    }

    // MARK: manifest

    func testValidManifestParses() throws {
        let manifest = try PluginManifest.parse(Data(manifestJSON().utf8))
        XCTAssertEqual(manifest.entryFile, "index.js")
        XCTAssertEqual(manifest.symbol, "puzzlepiece.extension")
    }

    func testManifestRejectsBadValues() {
        let bad = [
            manifestJSON(id: "Has Spaces"),
            manifestJSON(extra: #","permissions":["disk.everything"]"#),
            manifestJSON(extra: #","main":"../escape.js""#),
            manifestJSON(extra: #","main":"/etc/x.js""#),
            manifestJSON(extra: #","permissions":["system.openURL","system.openURL"]"#),
            manifestJSON(extra: #","preferences":[{"name":"a","title":"A","type":"color"}]"#),
            #"{"id":"x"}"#,
            "not json",
        ]
        for text in bad { XCTAssertThrowsError(try PluginManifest.parse(Data(text.utf8)), text) }
        XCTAssertThrowsError(try PluginManifest.parse(Data(manifestJSON().replacingOccurrences(of: #""apiVersion":1"#, with: #""apiVersion":2"#).utf8)))
    }

    // MARK: runtime

    func testRenderReturnsTheUITree() throws {
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { return ui.column([ui.text('Hi', {style:'title'}), ui.button('Go','go',{arg:'1'})]); } });")
        let node = try plugin.render()
        XCTAssertEqual(node.type, "column")
        XCTAssertEqual(node.children?.count, 2)
        XCTAssertEqual(node.children?[0].style, "title")
        XCTAssertEqual(node.children?[1].action, "go")
        XCTAssertEqual(node.children?[1].arg, "1")
    }

    func testActionsRunAndStorageSurvivesANewRuntime() throws {
        let js = """
        notch.plugin({
          render: function () { return ui.text(String(notch.storage.get('n', 0))); },
          actions: { inc: function () { notch.storage.set('n', notch.storage.get('n', 0) + 1); } }
        });
        """
        let first = try makePlugin(js: js)
        try first.invoke(action: "inc", arg: nil)
        try first.invoke(action: "inc", arg: nil)
        XCTAssertEqual(try first.render().text, "2")
        // A second runtime on the same data folder sees the saved value.
        let second = try makePlugin(js: js)
        XCTAssertEqual(try second.render().text, "2")
    }

    func testPluginsDoNotShareStorage() throws {
        let js = "notch.plugin({ render: function () { return ui.text(String(notch.storage.get('v', 'empty'))); }, actions: { set: function () { notch.storage.set('v', 'mine'); } } });"
        let a = try makePlugin(id: "alpha", js: js)
        let b = try makePlugin(id: "beta", js: js)
        try a.invoke(action: "set", arg: nil)
        XCTAssertEqual(try b.render().text, "empty")
    }

    func testTheScriptHasNoWayToTheNetworkFilesOrTimers() throws {
        let plugin = try makePlugin(js: """
        notch.plugin({ render: function () {
          return ui.text([typeof fetch, typeof XMLHttpRequest, typeof require, typeof process, typeof setTimeout].join(','));
        } });
        """)
        XCTAssertEqual(try plugin.render().text, "undefined,undefined,undefined,undefined,undefined")
    }

    func testClipboardAccessNeedsPermission() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("plugin-test-\(UUID().uuidString)"))
        pasteboard.clearContents(); pasteboard.setString("secret", forType: .string)
        var services = PluginServices(); services.pasteboard = pasteboard
        let js = "notch.plugin({ render: function () { return ui.text(String(notch.clipboard.read())); } });"

        let denied = try makePlugin(id: "denied", js: js, services: services)
        XCTAssertThrowsError(try denied.render()) { XCTAssertTrue($0.localizedDescription.contains("clipboard.read")) }

        let allowed = try makePlugin(id: "allowed", js: js, permissions: ["clipboard.read"], services: services)
        XCTAssertEqual(try allowed.render().text, "secret")
    }

    func testWritingTheClipboardNeedsItsOwnPermission() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("plugin-test-\(UUID().uuidString)"))
        var services = PluginServices(); services.pasteboard = pasteboard
        let js = "notch.plugin({ render: function () { return ui.text('x'); }, actions: { copy: function () { notch.clipboard.write('hello'); } } });"
        let readOnly = try makePlugin(id: "ro", js: js, permissions: ["clipboard.read"], services: services)
        XCTAssertThrowsError(try readOnly.invoke(action: "copy", arg: nil))
        XCTAssertNil(pasteboard.string(forType: .string))
        let writer = try makePlugin(id: "rw", js: js, permissions: ["clipboard.write"], services: services)
        try writer.invoke(action: "copy", arg: nil)
        XCTAssertEqual(pasteboard.string(forType: .string), "hello")
    }

    func testOnlyAllowedURLSchemesOpen() throws {
        var opened: [URL] = []
        var services = PluginServices(); services.openURL = { opened.append($0) }
        let js = "notch.plugin({ render: function () { return ui.text('x'); }, actions: { open: function (u) { notch.system.openURL(u); } } });"
        let plugin = try makePlugin(js: js, permissions: ["system.openURL"], services: services)
        try plugin.invoke(action: "open", arg: "https://lichess.org")
        XCTAssertThrowsError(try plugin.invoke(action: "open", arg: "file:///etc/passwd"))
        XCTAssertThrowsError(try plugin.invoke(action: "open", arg: "x-evil://run"))
        XCTAssertEqual(opened.map(\.absoluteString), ["https://lichess.org"])
    }

    func testShortcutsAreRunThroughTheShortcutsURL() throws {
        var opened: [URL] = []
        var services = PluginServices(); services.openURL = { opened.append($0) }
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { return ui.text('x'); }, actions: { run: function (n) { notch.system.runShortcut(n); } } });",
                                    permissions: ["system.shortcuts"], services: services)
        try plugin.invoke(action: "run", arg: "My Shortcut & more")
        XCTAssertEqual(opened.first?.scheme, "shortcuts")
        XCTAssertEqual(URLComponents(url: opened[0], resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "My Shortcut & more")
    }

    func testScriptErrorsComeBackWithAReadableMessage() throws {
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { throw new Error('boom'); } });")
        XCTAssertThrowsError(try plugin.render()) { XCTAssertTrue($0.localizedDescription.contains("boom")) }
        XCTAssertThrowsError(try makePlugin(id: "broken", js: "this is not javascript"))
        XCTAssertThrowsError(try makePlugin(id: "nodef", js: "var x = 1;"))
    }

    func testUnknownActionsAreReported() throws {
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { return ui.text('x'); }, actions: {} });")
        XCTAssertThrowsError(try plugin.invoke(action: "nope", arg: nil)) { XCTAssertTrue($0.localizedDescription.contains("nope")) }
    }

    func testStorageHasASizeLimit() throws {
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { return ui.text('x'); }, actions: { big: function () { notch.storage.set('k', new Array(1100000).join('a')); } } });")
        XCTAssertThrowsError(try plugin.invoke(action: "big", arg: nil)) { XCTAssertTrue($0.localizedDescription.contains("full")) }
    }

    func testPreferencesReachTheScript() throws {
        var services = PluginServices(); services.preferences = { ["name": "Ada", "loud": true, "count": 3.0] }
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { return ui.text(notch.preferences.name + notch.preferences.loud + notch.preferences.count); } });", services: services)
        XCTAssertEqual(try plugin.render().text, "Adatrue3")
    }

    // MARK: UI limits

    func testUIValidationRejectsUnknownAndOversizedTrees() throws {
        XCTAssertThrowsError(try PluginNode.parse(#"{"type":"webview"}"#))
        XCTAssertThrowsError(try PluginNode.parse("null"))
        let many = (0..<(PluginNode.maxNodes + 1)).map { _ in #"{"type":"divider"}"# }.joined(separator: ",")
        XCTAssertThrowsError(try PluginNode.parse(#"{"type":"column","children":[\#(many)]}"#))
        var deep = #"{"type":"divider"}"#
        for _ in 0..<(PluginNode.maxDepth + 1) { deep = #"{"type":"column","children":[\#(deep)]}"# }
        XCTAssertThrowsError(try PluginNode.parse(deep))
    }

    // MARK: example plugin

    private var exampleFolder: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("plugins/habit-tracker")
    }

    func testTheHabitTrackerExampleWorks() throws {
        let manifest = try PluginManifest.parse(Data(contentsOf: exampleFolder.appendingPathComponent("manifest.json")))
        var services = PluginServices(); services.preferences = { ["habits": "Read, Run"] }
        let runtime = PluginRuntime(manifest: manifest, directory: exampleFolder, dataDirectory: root.appendingPathComponent("habit"),
                                    granted: [], services: services)
        try runtime.load()
        let before = try runtime.render()
        XCTAssertEqual(before.children?.first?.children?.first?.text, "0 of 2 done today")
        try runtime.invoke(action: "toggle", arg: "Read")
        XCTAssertEqual(try runtime.render().children?.first?.children?.first?.text, "1 of 2 done today")
        try runtime.invoke(action: "toggle", arg: "Read")
        XCTAssertEqual(try runtime.render().children?.first?.children?.first?.text, "0 of 2 done today")
    }

    // MARK: manager

    @MainActor
    func testInstallReplacesAndUninstallRemoves() throws {
        let manager = PluginManager(directory: root.appendingPathComponent("Plugins"), dataDirectory: root.appendingPathComponent("PluginData"))
        let installed = try manager.install(from: exampleFolder)
        XCTAssertEqual(installed.id, "habit-tracker")
        XCTAssertEqual(manager.plugins.count, 1)
        try manager.install(from: exampleFolder) // update in place
        XCTAssertEqual(manager.plugins.count, 1)
        manager.uninstall("habit-tracker")
        XCTAssertTrue(manager.plugins.isEmpty)
    }

    @MainActor
    func testInstallRejectsBrokenFolders() throws {
        let manager = PluginManager(directory: root.appendingPathComponent("Plugins"), dataDirectory: root.appendingPathComponent("PluginData"))
        let broken = root.appendingPathComponent("broken")
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        XCTAssertThrowsError(try manager.install(from: broken)) // no manifest
        try manifestJSON().write(to: broken.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try manager.install(from: broken)) // no index.js
        XCTAssertTrue(manager.plugins.isEmpty)
    }

    // MARK: review fixes

    func testNumbersAndBooleansAsArgAreTurnedIntoText() throws {
        let plugin = try makePlugin(js: "notch.plugin({ render: function () { return ui.column([ui.button('x','a',{arg: 3}), ui.checkbox('y', true, 'a', {arg: false})]); } });")
        let node = try plugin.render()
        XCTAssertEqual(node.children?[0].arg, "3")
        XCTAssertEqual(node.children?[1].arg, "false")
        // A hand-written node with numbers still decodes.
        let raw = try PluginNode.parse(#"{"type":"grid","columns":3.0,"children":[{"type":"button","action":"a","arg":7}]}"#)
        XCTAssertEqual(raw.columns, 3)
        XCTAssertEqual(raw.children?.first?.arg, "7")
    }

    func testLoadingTwiceIsHarmless() throws {
        let plugin = try makePlugin(js: "var runs = (typeof runs === 'undefined' ? 0 : runs) + 1; notch.plugin({ render: function () { return ui.text(String(runs)); } });")
        try plugin.load()
        XCTAssertEqual(try plugin.render().text, "1")
    }

    func testToastAndRefreshAfterTheRuntimeIsGoneDoNotCrash() throws {
        let expectation = expectation(description: "toast delivered")
        var services = PluginServices()
        services.toast = { _ in expectation.fulfill() }
        var plugin: PluginRuntime? = try makePlugin(js: "notch.plugin({ render: function () { return ui.text('x'); }, actions: { go: function () { notch.toast('hi'); notch.refresh(); } } });", services: services)
        try plugin?.invoke(action: "go", arg: nil)
        plugin = nil // freed before the main-queue hop runs
        wait(for: [expectation], timeout: 2)
    }

    @MainActor
    func testPluginsAreKnownRightAfterLaunch() throws {
        let dir = root.appendingPathComponent("Plugins")
        let first = PluginManager(directory: dir, dataDirectory: root.appendingPathComponent("PluginData"))
        try first.install(from: exampleFolder)
        // A new manager, like a relaunch, finds it without Settings being opened.
        let relaunched = PluginManager(directory: dir, dataDirectory: root.appendingPathComponent("PluginData"))
        XCTAssertEqual(relaunched.plugins.map(\.id), ["habit-tracker"])
    }
}
