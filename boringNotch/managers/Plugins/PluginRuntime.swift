//
//  PluginRuntime.swift
//  boringNotch
//
//  Runs one plugin's JavaScript in its own JavaScriptCore context on its own serial queue.
//  The context starts empty: no network, files, timers or shell. The only way out is the
//  `notch` API below, and every call that touches the Mac checks the plugin's granted permissions.
//

import AppKit
import JavaScriptCore

/// What the app lends a plugin. Replaced in tests.
struct PluginServices {
    var pasteboard: NSPasteboard = .general
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    var toast: (String) -> Void = { _ in }
    var refresh: () -> Void = {}
    var preferences: () -> [String: Any] = { [:] }
}

final class PluginRuntime: @unchecked Sendable {
    static let allowedURLSchemes: Set<String> = ["http", "https", "mailto", "shortcuts", "x-apple.systempreferences"]
    static let maxSourceBytes = 512 * 1024
    static let maxStorageBytes = 1024 * 1024
    static let maxOutputBytes = 256 * 1024

    let manifest: PluginManifest
    private let directory: URL
    private let dataDirectory: URL
    private let granted: Set<String>
    private let services: PluginServices
    private let queue: DispatchQueue
    private let context: JSContext
    private var storage: [String: String] = [:]
    private var loaded = false

    private let lock = NSLock()
    private var _busySince: Date?
    /// When the plugin started running a call that has not returned. Used to spot a plugin stuck in a loop.
    var busySince: Date? { lock.lock(); defer { lock.unlock() }; return _busySince }

    init(manifest: PluginManifest, directory: URL, dataDirectory: URL, granted: Set<String>, services: PluginServices) {
        self.manifest = manifest
        self.directory = directory
        self.dataDirectory = dataDirectory
        self.granted = granted
        self.services = services
        self.queue = DispatchQueue(label: "plugin.\(manifest.id)", qos: .userInitiated)
        self.context = JSContext()
    }

    // MARK: - Loading

    /// Loads the entry file. Call once, before render or invoke.
    func load() throws {
        try queue.sync {
            guard !loaded else { return }
            lock.lock(); _busySince = Date(); lock.unlock()
            defer { lock.lock(); _busySince = nil; lock.unlock() }
            let file = directory.appendingPathComponent(manifest.entryFile).standardizedFileURL.resolvingSymlinksInPath()
            guard file.path.hasPrefix(directory.standardizedFileURL.resolvingSymlinksInPath().path + "/"),
                  let data = try? Data(contentsOf: file)
            else { throw PluginError.missingFile(manifest.entryFile) }
            guard data.count <= Self.maxSourceBytes else {
                throw PluginError.tooLarge("\(manifest.entryFile) is larger than \(Self.maxSourceBytes / 1024) KB")
            }
            loadStorage()
            installHostAPI()
            context.exception = nil
            context.evaluateScript(Self.prelude)
            context.evaluateScript(String(decoding: data, as: UTF8.self), withSourceURL: file)
            try throwIfException()
            let defined = context.evaluateScript("__plugin !== null && typeof __plugin === 'object'")?.toBool() ?? false
            guard defined else { throw PluginError.script("The plugin did not call notch.plugin({ render() { ... } })") }
            loaded = true
        }
    }

    // MARK: - Calls

    /// Runs render() and returns the UI. Blocks the calling queue; call from a background task or in tests.
    func render() throws -> PluginNode {
        let json: String = try run {
            self.call("__render", [self.preferencesJSON()])?.toString() ?? "null"
        }
        guard json.utf8.count <= Self.maxOutputBytes else { throw PluginError.tooLarge("render() returned too much data") }
        return try PluginNode.parse(json)
    }

    /// Runs one of the plugin's `actions`.
    func invoke(action: String, arg: String?) throws {
        _ = try run {
            self.call("__invoke", [self.preferencesJSON(), action, arg ?? NSNull()])
            return ""
        }
    }

    private func run<T>(_ work: @escaping () throws -> T) throws -> T {
        try queue.sync {
            lock.lock(); _busySince = Date(); lock.unlock()
            defer { lock.lock(); _busySince = nil; lock.unlock() }
            context.exception = nil
            let result = try work()
            try throwIfException()
            return result
        }
    }

    private func call(_ name: String, _ args: [Any]) -> JSValue? {
        context.objectForKeyedSubscript(name)?.call(withArguments: args)
    }

    private func preferencesJSON() -> String {
        let object = services.preferences()
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object)
        else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    private func throwIfException() throws {
        guard let exception = context.exception else { return }
        context.exception = nil
        let line = exception.objectForKeyedSubscript("line")?.toInt32() ?? 0
        let message = exception.objectForKeyedSubscript("message")?.toString() ?? exception.toString() ?? "Unknown error"
        throw PluginError.script(line > 0 ? "\(message) (line \(line))" : message)
    }

    private func fail(_ message: String) {
        context.exception = JSValue(newErrorFromMessage: message, in: context)
    }

    private func require(_ permission: PluginPermission) -> Bool {
        if granted.contains(permission.rawValue) { return true }
        fail(PluginError.permissionDenied(permission.rawValue).localizedDescription
            + " Add \"\(permission.rawValue)\" to \"permissions\" in manifest.json.")
        return false
    }

    // MARK: - Storage (always allowed, private to the plugin)

    private var storageFile: URL { dataDirectory.appendingPathComponent("storage.json") }

    private func loadStorage() {
        guard let data = try? Data(contentsOf: storageFile),
              let loaded = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        storage = loaded
    }

    private func saveStorage() -> Bool {
        guard let data = try? JSONEncoder().encode(storage), data.count <= Self.maxStorageBytes else { return false }
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        return (try? data.write(to: storageFile, options: .atomic)) != nil
    }

    // MARK: - Host API

    private func installHostAPI() {
        let host = JSValue(newObjectIn: context)!
        func add(_ name: String, _ block: Any) { host.setObject(block, forKeyedSubscript: name as NSString) }

        add("storageGet", { [unowned self] (key: String) -> Any in storage[key] ?? NSNull() } as @convention(block) (String) -> Any)
        add("storageSet", { [unowned self] (key: String, json: String) in
            guard key.count <= 128 else { return fail("Storage keys can be 128 characters at most") }
            let previous = storage[key]
            storage[key] = json
            if !saveStorage() {
                storage[key] = previous
                fail("Storage is full (\(Self.maxStorageBytes / 1024) KB per plugin)")
            }
        } as @convention(block) (String, String) -> Void)
        add("storageRemove", { [unowned self] (key: String) in
            storage[key] = nil
            _ = saveStorage()
        } as @convention(block) (String) -> Void)

        add("clipboardRead", { [unowned self] () -> Any in
            guard require(.clipboardRead) else { return NSNull() }
            return services.pasteboard.string(forType: .string) ?? NSNull()
        } as @convention(block) () -> Any)
        add("clipboardWrite", { [unowned self] (text: String) in
            guard require(.clipboardWrite) else { return }
            services.pasteboard.clearContents()
            services.pasteboard.setString(text, forType: .string)
        } as @convention(block) (String) -> Void)

        add("openURL", { [unowned self] (text: String) in
            guard require(.openURL) else { return }
            guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), Self.allowedURLSchemes.contains(scheme)
            else { return fail("Can't open \"\(text)\". Allowed: \(Self.allowedURLSchemes.sorted().joined(separator: ", "))") }
            services.openURL(url)
        } as @convention(block) (String) -> Void)
        add("runShortcut", { [unowned self] (name: String) in
            guard require(.shortcuts) else { return }
            var parts = URLComponents()
            parts.scheme = "shortcuts"; parts.host = "run-shortcut"
            parts.queryItems = [URLQueryItem(name: "name", value: name)]
            if let url = parts.url { services.openURL(url) }
        } as @convention(block) (String) -> Void)

        // These hop to the main queue after the call returns, so they must not hold the runtime.
        let toast = services.toast, refresh = services.refresh
        add("toast", { (text: String) in
            let message = String(text.prefix(200))
            DispatchQueue.main.async { toast(message) }
        } as @convention(block) (String) -> Void)
        add("refresh", { () in
            DispatchQueue.main.async { refresh() }
        } as @convention(block) () -> Void)
        add("log", { [id = manifest.id] (text: String) in
            NSLog("[plugin %@] %@", id, text)
        } as @convention(block) (String) -> Void)

        context.setObject(host, forKeyedSubscript: "__host" as NSString)
    }

    // MARK: - JavaScript side of the API

    static let prelude = """
    var __plugin = null;
    var notch = {
      plugin: function (definition) { __plugin = definition; },
      preferences: {},
      storage: {
        get: function (key, fallback) { var v = __host.storageGet(String(key)); return v === null ? fallback : JSON.parse(v); },
        set: function (key, value) {
          if (value === undefined) { __host.storageRemove(String(key)); return; }
          __host.storageSet(String(key), JSON.stringify(value));
        },
        remove: function (key) { __host.storageRemove(String(key)); }
      },
      clipboard: {
        read: function () { return __host.clipboardRead(); },
        write: function (text) { __host.clipboardWrite(String(text)); }
      },
      system: {
        openURL: function (url) { __host.openURL(String(url)); },
        runShortcut: function (name) { __host.runShortcut(String(name)); }
      },
      toast: function (message) { __host.toast(String(message)); },
      refresh: function () { __host.refresh(); },
      log: function () { __host.log(Array.prototype.slice.call(arguments).join(' ')); }
    };
    var console = { log: notch.log, warn: notch.log, error: notch.log };
    function __node(type, props) { var n = { type: type }; if (props) for (var k in props) n[k] = props[k]; return n; }
    var ui = {
      column: function (children, o) { return __node('column', Object.assign({ children: children || [] }, o)); },
      row: function (children, o) { return __node('row', Object.assign({ children: children || [] }, o)); },
      grid: function (children, o) { return __node('grid', Object.assign({ children: children || [] }, o)); },
      scroll: function (children, o) { return __node('scroll', Object.assign({ children: children || [] }, o)); },
      text: function (text, o) { return __node('text', Object.assign({ text: String(text) }, o)); },
      icon: function (name, o) { return __node('icon', Object.assign({ icon: name }, o)); },
      button: function (text, action, o) { return __node('button', Object.assign({ text: String(text), action: action }, o, (o && o.arg !== undefined) ? { arg: String(o.arg) } : null)); },
      checkbox: function (text, checked, action, o) { return __node('checkbox', Object.assign({ text: String(text), value: checked ? 1 : 0, action: action }, o, (o && o.arg !== undefined) ? { arg: String(o.arg) } : null)); },
      progress: function (value, o) { return __node('progress', Object.assign({ value: value }, o)); },
      divider: function () { return __node('divider'); },
      spacer: function () { return __node('spacer'); }
    };
    function __render(prefs) {
      notch.preferences = JSON.parse(prefs);
      if (!__plugin || typeof __plugin.render !== 'function') throw new Error('The plugin must define render()');
      return JSON.stringify(__plugin.render());
    }
    function __invoke(prefs, name, arg) {
      notch.preferences = JSON.parse(prefs);
      var actions = __plugin && __plugin.actions;
      if (!actions || typeof actions[name] !== 'function') throw new Error('Unknown action "' + name + '". Add it under actions: { ... }');
      actions[name](arg === null ? undefined : arg);
    }
    """
}
