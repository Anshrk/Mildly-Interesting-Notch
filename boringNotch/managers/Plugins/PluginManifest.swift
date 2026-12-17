//
//  PluginManifest.swift
//  boringNotch
//
//  The manifest.json every plugin ships, and the checks that decide whether it is valid.
//  The same rules are mirrored by scripts/notch-plugin.py, so keep them in sync.
//

import Foundation

enum PluginPermission: String, CaseIterable {
    case clipboardRead = "clipboard.read"
    case clipboardWrite = "clipboard.write"
    case openURL = "system.openURL"
    case shortcuts = "system.shortcuts"

    /// Shown to the user before they enable a plugin.
    var summary: String {
        switch self {
        case .clipboardRead: return "Read what is on your clipboard"
        case .clipboardWrite: return "Put text on your clipboard"
        case .openURL: return "Open web links and other URLs"
        case .shortcuts: return "Run your Shortcuts"
        }
    }
}

struct PluginPreference: Codable, Equatable {
    var name: String
    var title: String
    /// "text", "toggle" or "number".
    var type: String
    /// Stored as text for every type: "true"/"false" for toggles, digits for numbers.
    var `default`: String?
    var description: String?
}

struct PluginManifest: Codable, Equatable {
    static let supportedAPIVersion = 1

    var id: String
    var name: String
    var version: String
    var description: String
    var author: String
    var apiVersion: Int
    var icon: String?
    var main: String?
    var permissions: [String]?
    var preferences: [PluginPreference]?

    var entryFile: String { main ?? "index.js" }
    var requestedPermissions: [PluginPermission] { (permissions ?? []).compactMap(PluginPermission.init(rawValue:)) }
    var symbol: String { icon ?? "puzzlepiece.extension" }

    // MARK: - Validation

    static func parse(_ data: Data) throws -> PluginManifest {
        let manifest: PluginManifest
        do { manifest = try JSONDecoder().decode(PluginManifest.self, from: data) }
        catch { throw PluginError.invalidManifest("manifest.json is not valid: \(Self.describe(error))") }
        try manifest.validate()
        return manifest
    }

    func validate() throws {
        func fail(_ message: String) -> PluginError { .invalidManifest(message) }

        guard id.range(of: #"^[a-z0-9]+(-[a-z0-9]+)*$"#, options: .regularExpression) != nil, id.count <= 50
        else { throw fail("\"id\" must be lowercase letters, numbers and dashes, like \"habit-tracker\" (50 characters at most)") }
        guard (1...40).contains(name.trimmingCharacters(in: .whitespaces).count)
        else { throw fail("\"name\" must be 1 to 40 characters") }
        guard version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil
        else { throw fail("\"version\" must look like 1.0.0") }
        guard (1...200).contains(description.count) else { throw fail("\"description\" must be 1 to 200 characters") }
        guard (1...60).contains(author.count) else { throw fail("\"author\" must be 1 to 60 characters") }
        guard apiVersion == Self.supportedAPIVersion
        else { throw fail("\"apiVersion\" is \(apiVersion), but this app supports \(Self.supportedAPIVersion)") }

        let file = entryFile
        guard !file.hasPrefix("/"), !file.split(separator: "/").contains(".."), file.hasSuffix(".js")
        else { throw fail("\"main\" must be a .js file inside the plugin folder") }

        let known = Set(PluginPermission.allCases.map(\.rawValue))
        for permission in permissions ?? [] where !known.contains(permission) {
            throw fail("unknown permission \"\(permission)\". Known permissions: \(known.sorted().joined(separator: ", "))")
        }
        if Set(permissions ?? []).count != (permissions ?? []).count { throw fail("\"permissions\" lists the same permission twice") }

        var seen = Set<String>()
        for pref in preferences ?? [] {
            guard pref.name.range(of: #"^[a-zA-Z][a-zA-Z0-9_]*$"#, options: .regularExpression) != nil
            else { throw fail("preference name \"\(pref.name)\" must be a plain identifier like \"habits\"") }
            guard seen.insert(pref.name).inserted else { throw fail("preference \"\(pref.name)\" is listed twice") }
            guard ["text", "toggle", "number"].contains(pref.type)
            else { throw fail("preference \"\(pref.name)\" has type \"\(pref.type)\"; use text, toggle or number") }
            guard !pref.title.isEmpty else { throw fail("preference \"\(pref.name)\" needs a \"title\"") }
        }
    }

    private static func describe(_ error: Error) -> String {
        guard let decoding = error as? DecodingError else { return error.localizedDescription }
        switch decoding {
        case .keyNotFound(let key, _): return "missing \"\(key.stringValue)\""
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            let path = context.codingPath.map(\.stringValue).joined(separator: ".")
            return path.isEmpty ? context.debugDescription : "\"\(path)\": \(context.debugDescription)"
        @unknown default: return error.localizedDescription
        }
    }
}

enum PluginError: LocalizedError, Equatable {
    case invalidManifest(String)
    case missingFile(String)
    case tooLarge(String)
    case script(String)
    case permissionDenied(String)

    var errorDescription: String? {
        switch self {
        case .invalidManifest(let message): return message
        case .missingFile(let name): return "Missing file: \(name)"
        case .tooLarge(let message): return message
        case .script(let message): return message
        case .permissionDenied(let permission): return "This plugin has not been given the \"\(permission)\" permission."
        }
    }
}
