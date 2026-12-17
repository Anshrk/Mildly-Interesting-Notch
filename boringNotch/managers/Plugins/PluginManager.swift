//
//  PluginManager.swift
//  boringNotch
//
//  Finds installed plugins, keeps track of which are enabled and what the user allowed them to do,
//  and drives the open plugin's view. Plugins live in Application Support/boringNotch/Plugins/<id>/.
//

import AppKit
import Defaults

struct InstalledPlugin: Identifiable, Equatable {
    var id: String { manifest.id }
    let manifest: PluginManifest
    let directory: URL
}

@MainActor
final class PluginManager: ObservableObject {
    static let shared = PluginManager()
    static let maxInstallBytes = 5 * 1024 * 1024
    /// A plugin that has been busy this long is treated as stuck.
    static let unresponsiveAfter: TimeInterval = 3

    @Published private(set) var plugins: [InstalledPlugin] = []
    /// Folders that could not be loaded, with the reason. Shown in Settings.
    @Published private(set) var loadProblems: [String: String] = [:]
    @Published private(set) var openID: String?
    @Published private(set) var tree: PluginNode?
    @Published private(set) var viewError: String?
    @Published private(set) var unresponsive = false

    let pluginsDirectory: URL
    let dataDirectory: URL
    private var runtimes: [String: PluginRuntime] = [:]
    private var renderToken = 0
    private var watchdog: Task<Void, Never>?

    init(directory: URL? = nil, dataDirectory: URL? = nil) {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))?
            .appendingPathComponent("boringNotch", isDirectory: true)
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("boringNotch")
        self.pluginsDirectory = directory ?? base.appendingPathComponent("Plugins", isDirectory: true)
        self.dataDirectory = dataDirectory ?? base.appendingPathComponent("PluginData", isDirectory: true)
        try? FileManager.default.createDirectory(at: pluginsDirectory, withIntermediateDirectories: true)
        // Plugins must be known at launch, or an enabled plugin's tab would not show until Settings is opened.
        reload()
    }

    // MARK: - Discovery

    func reload() {
        var found: [InstalledPlugin] = []
        var problems: [String: String] = [:]
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: pluginsDirectory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        for folder in folders where (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            do {
                let manifest = try Self.readManifest(in: folder)
                if manifest.id != folder.lastPathComponent {
                    throw PluginError.invalidManifest("the folder is named \"\(folder.lastPathComponent)\" but \"id\" is \"\(manifest.id)\". They must match")
                }
                found.append(InstalledPlugin(manifest: manifest, directory: folder))
            } catch {
                problems[folder.lastPathComponent] = error.localizedDescription
            }
        }
        plugins = found.sorted { $0.manifest.name.localizedCaseInsensitiveCompare($1.manifest.name) == .orderedAscending }
        loadProblems = problems
        // Anything that disappeared or changed on disk must be reloaded.
        runtimes = [:]
        if let openID, !plugins.contains(where: { $0.id == openID }) { close() }
    }

    nonisolated static func readManifest(in folder: URL) throws -> PluginManifest {
        let url = folder.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: url) else { throw PluginError.missingFile("manifest.json") }
        return try PluginManifest.parse(data)
    }

    // MARK: - Enabled state and permissions

    func isEnabled(_ id: String) -> Bool { Defaults[.enabledPlugins].contains(id) }

    func grantedPermissions(_ id: String) -> Set<String> { Set(Defaults[.pluginGrants][id] ?? []) }

    /// Permissions the plugin asks for that the user has not approved yet.
    func pendingPermissions(for plugin: InstalledPlugin) -> [PluginPermission] {
        let granted = grantedPermissions(plugin.id)
        return plugin.manifest.requestedPermissions.filter { !granted.contains($0.rawValue) }
    }

    /// Records the user's approval of everything the manifest asks for, and turns the plugin on.
    func enable(_ plugin: InstalledPlugin) {
        var grants = Defaults[.pluginGrants]
        grants[plugin.id] = plugin.manifest.permissions ?? []
        Defaults[.pluginGrants] = grants
        var enabled = Defaults[.enabledPlugins]
        if !enabled.contains(plugin.id) { enabled.append(plugin.id) }
        Defaults[.enabledPlugins] = enabled
        runtimes[plugin.id] = nil
        objectWillChange.send()
    }

    func disable(_ id: String) {
        Defaults[.enabledPlugins] = Defaults[.enabledPlugins].filter { $0 != id }
        runtimes[id] = nil
        if openID == id { close() }
        objectWillChange.send()
    }

    var enabledPluginList: [InstalledPlugin] { plugins.filter { isEnabled($0.id) } }
    var hasEnabledPlugins: Bool { !enabledPluginList.isEmpty }

    // MARK: - Install and remove

    /// Copies a plugin folder into the plugins directory after checking it. An update keeps the plugin's data
    /// but drops its approval if it now asks for more than before.
    @discardableResult
    func install(from source: URL) throws -> InstalledPlugin {
        let manifest = try Self.readManifest(in: source)
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.appendingPathComponent(manifest.entryFile).path)
        else { throw PluginError.missingFile(manifest.entryFile) }
        guard Self.folderSize(source) <= Self.maxInstallBytes
        else { throw PluginError.tooLarge("The plugin folder is larger than \(Self.maxInstallBytes / 1024 / 1024) MB") }

        let destination = pluginsDirectory.appendingPathComponent(manifest.id, isDirectory: true)
        let staging = pluginsDirectory.appendingPathComponent(".installing-\(UUID().uuidString)", isDirectory: true)
        try fm.copyItem(at: source, to: staging)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.moveItem(at: staging, to: destination)

        // An update that asks for new permissions has to be approved again.
        if !Set(manifest.permissions ?? []).isSubset(of: grantedPermissions(manifest.id)) { disable(manifest.id) }
        reload()
        guard let installed = plugins.first(where: { $0.id == manifest.id }) else { throw PluginError.missingFile("manifest.json") }
        return installed
    }

    func uninstall(_ id: String) {
        disable(id)
        try? FileManager.default.removeItem(at: pluginsDirectory.appendingPathComponent(id))
        try? FileManager.default.removeItem(at: dataDirectory.appendingPathComponent(id))
        var grants = Defaults[.pluginGrants]; grants[id] = nil; Defaults[.pluginGrants] = grants
        var prefs = Defaults[.pluginPreferences]; prefs[id] = nil; Defaults[.pluginPreferences] = prefs
        reload()
    }

    nonisolated static func folderSize(_ url: URL) -> Int {
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total = 0
        for case let file as URL in walker { total += (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return total
    }

    // MARK: - Preferences

    nonisolated static func preferenceValue(_ pref: PluginPreference, plugin id: String) -> String {
        Defaults[.pluginPreferences][id]?[pref.name] ?? pref.default ?? (pref.type == "toggle" ? "false" : "")
    }

    func preferenceValue(_ pref: PluginPreference, plugin id: String) -> String { Self.preferenceValue(pref, plugin: id) }

    func setPreference(_ value: String, named name: String, plugin id: String) {
        var all = Defaults[.pluginPreferences]
        var mine = all[id] ?? [:]
        mine[name] = value
        all[id] = mine
        Defaults[.pluginPreferences] = all
    }

    /// Preferences as the plugin sees them: text, booleans and numbers.
    nonisolated static func preferencesForScript(_ manifest: PluginManifest) -> [String: Any] {
        var result: [String: Any] = [:]
        for pref in manifest.preferences ?? [] {
            let raw = preferenceValue(pref, plugin: manifest.id)
            switch pref.type {
            case "toggle": result[pref.name] = raw == "true"
            case "number": result[pref.name] = Double(raw) ?? 0
            default: result[pref.name] = raw
            }
        }
        return result
    }

    // MARK: - Running the open plugin

    func open(_ id: String) {
        guard isEnabled(id), plugins.contains(where: { $0.id == id }) else { return }
        renderToken += 1
        openID = id
        tree = nil
        viewError = nil
        render()
    }

    func close() {
        renderToken += 1
        openID = nil
        tree = nil
        viewError = nil
        unresponsive = false
        watchdog?.cancel()
    }

    func perform(action: String, arg: String?) {
        guard let id = openID, let runtime = runtime(for: id) else { return }
        run(on: runtime) { try runtime.load(); try runtime.invoke(action: action, arg: arg); return try runtime.render() }
    }

    func render() {
        guard let id = openID, let runtime = runtime(for: id) else { return }
        run(on: runtime) { try runtime.load(); return try runtime.render() }
    }

    private func runtime(for id: String) -> PluginRuntime? {
        if let existing = runtimes[id] { return existing }
        guard let plugin = plugins.first(where: { $0.id == id }) else { return nil }
        let services = PluginServices(
            toast: { message in Task { @MainActor in ScreenshotToast.show(message) } },
            refresh: { [weak self] in Task { @MainActor in self?.render() } },
            preferences: { Self.preferencesForScript(plugin.manifest) }
        )
        let runtime = PluginRuntime(
            manifest: plugin.manifest, directory: plugin.directory,
            dataDirectory: dataDirectory.appendingPathComponent(id), granted: grantedPermissions(id), services: services)
        // The script is loaded on the plugin's own thread (see `run`), so a plugin that never returns can't freeze the app.
        runtimes[id] = runtime
        return runtime
    }

    /// Runs plugin code off the main thread and shows the result, ignoring answers that arrive late.
    private func run(on runtime: PluginRuntime, _ work: @escaping @Sendable () throws -> PluginNode) {
        // A plugin that is stuck can't take more work: it would only pile up blocked threads.
        if let since = runtime.busySince, Date().timeIntervalSince(since) > Self.unresponsiveAfter {
            unresponsive = true
            return
        }
        renderToken += 1
        let token = renderToken
        startWatchdog(runtime)
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = Result { try work() }
            await MainActor.run {
                guard let self, token == self.renderToken else { return }
                self.unresponsive = false
                self.watchdog?.cancel()
                switch result {
                case .success(let node): self.tree = node; self.viewError = nil
                case .failure(let error): self.viewError = error.localizedDescription
                }
            }
        }
    }

    private func startWatchdog(_ runtime: PluginRuntime) {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                if let since = runtime.busySince, Date().timeIntervalSince(since) > Self.unresponsiveAfter {
                    self.unresponsive = true
                }
            }
        }
    }
}
