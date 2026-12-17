//
//  PluginNode.swift
//  boringNotch
//
//  The UI description a plugin's render() returns. The app draws it natively, so plugins
//  can't draw anything else. Limits keep a broken plugin from building a huge tree.
//

import Foundation

struct PluginNode: Decodable, Equatable {
    private enum Keys: String, CodingKey {
        case type, text, icon, action, arg, value, color, style, spacing, columns, size, children
    }

    static let maxNodes = 400
    static let maxDepth = 10
    static let types: Set<String> = [
        "column", "row", "grid", "text", "icon", "button", "checkbox", "progress", "divider", "spacer", "scroll",
    ]

    var type: String
    var text: String?
    var icon: String?
    var action: String?
    var arg: String?
    var value: Double?
    var color: String?
    var style: String?
    var spacing: Double?
    var columns: Int?
    var size: Double?
    var children: [PluginNode]?

    /// Lenient about numbers: `arg` may be a number or boolean (turned into text) and `columns` may be a decimal.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        type = try c.decode(String.self, forKey: .type)
        text = try? c.decodeIfPresent(String.self, forKey: .text)
        icon = try? c.decodeIfPresent(String.self, forKey: .icon)
        action = try? c.decodeIfPresent(String.self, forKey: .action)
        if let string = try? c.decodeIfPresent(String.self, forKey: .arg) { arg = string }
        else if let number = try? c.decodeIfPresent(Double.self, forKey: .arg) {
            arg = number == number.rounded() ? String(Int(number)) : String(number)
        } else if let flag = try? c.decodeIfPresent(Bool.self, forKey: .arg) { arg = String(flag) }
        value = try? c.decodeIfPresent(Double.self, forKey: .value)
        color = try? c.decodeIfPresent(String.self, forKey: .color)
        style = try? c.decodeIfPresent(String.self, forKey: .style)
        spacing = try? c.decodeIfPresent(Double.self, forKey: .spacing)
        columns = (try? c.decodeIfPresent(Double.self, forKey: .columns)).map { Int($0) }
        size = try? c.decodeIfPresent(Double.self, forKey: .size)
        children = try c.decodeIfPresent([PluginNode].self, forKey: .children)
    }

    static func parse(_ json: String) throws -> PluginNode {
        guard let data = json.data(using: .utf8) else { throw PluginError.script("render() returned unreadable text") }
        let node: PluginNode
        do { node = try JSONDecoder().decode(PluginNode.self, from: data) }
        catch { throw PluginError.script("render() must return a UI node such as ui.column([...]). \(error.localizedDescription)") }
        var count = 0
        try node.check(depth: 1, count: &count)
        return node
    }

    private func check(depth: Int, count: inout Int) throws {
        count += 1
        guard count <= Self.maxNodes else { throw PluginError.tooLarge("The UI has more than \(Self.maxNodes) elements") }
        guard depth <= Self.maxDepth else { throw PluginError.tooLarge("The UI is nested more than \(Self.maxDepth) levels deep") }
        guard Self.types.contains(type) else {
            throw PluginError.script("Unknown UI element \"\(type)\". Use: \(Self.types.sorted().joined(separator: ", "))")
        }
        for child in children ?? [] { try child.check(depth: depth + 1, count: &count) }
    }
}
