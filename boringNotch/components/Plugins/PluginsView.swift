//
//  PluginsView.swift
//  boringNotch
//
//  The Plugins tab: a launcher for enabled plugins, and the open plugin's UI drawn from its description.
//

import SwiftUI

struct PluginsView: View {
    @ObservedObject private var manager = PluginManager.shared

    var body: some View {
        Group {
            if let id = manager.openID, let plugin = manager.plugins.first(where: { $0.id == id }) {
                openPlugin(plugin)
            } else {
                launcher
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var launcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(manager.enabledPluginList) { plugin in
                    Button { manager.open(plugin.id) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: plugin.manifest.symbol)
                                .font(.system(size: 22))
                                .frame(width: 56, height: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
                            Text(plugin.manifest.name)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .frame(width: 70)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(plugin.manifest.description)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
        }
    }

    private func openPlugin(_ plugin: InstalledPlugin) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button { manager.close() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                    .help("All plugins")
                Image(systemName: plugin.manifest.symbol).foregroundStyle(.gray)
                Text(plugin.manifest.name).font(.system(size: 12, weight: .semibold))
                Spacer()
            }
            .frame(height: 20)

            if manager.unresponsive {
                message("\(plugin.manifest.name) is not responding.", action: "Turn it off") { manager.disable(plugin.id) }
            } else if let error = manager.viewError {
                message(error, action: "Reload") { manager.render() }
            } else if let tree = manager.tree {
                PluginNodeView(node: tree) { action, arg in manager.perform(action: action, arg: arg) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func message(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Text(text).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(3).multilineTextAlignment(.center)
            Button(action, action: perform).controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Draws a plugin's UI description. Only fixed elements exist, so a plugin can't show anything else.
struct PluginNodeView: View {
    let node: PluginNode
    let onAction: (String, String?) -> Void

    var body: some View {
        switch node.type {
        case "column":
            VStack(alignment: .leading, spacing: node.spacing ?? 4) { kids }
        case "row":
            HStack(spacing: node.spacing ?? 6) { kids }
        case "scroll":
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: node.spacing ?? 4) { kids }.frame(maxWidth: .infinity, alignment: .leading)
            }
        case "grid":
            let count = max(1, min(node.columns ?? 4, 12))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: node.spacing ?? 6), count: count), spacing: node.spacing ?? 6) { kids }
        case "text":
            Text(node.text ?? "")
                .font(font(node.style))
                .foregroundStyle(color(node.color) ?? .white)
                .lineLimit(node.style == "title" ? 1 : 3)
        case "icon":
            Image(systemName: node.icon ?? "questionmark")
                .font(.system(size: node.size ?? 14))
                .foregroundStyle(color(node.color) ?? .white)
        case "button":
            Button { if let action = node.action { onAction(action, node.arg) } } label: {
                HStack(spacing: 4) {
                    if let icon = node.icon { Image(systemName: icon) }
                    if let text = node.text, !text.isEmpty { Text(text).lineLimit(1) }
                }
                .font(.system(size: 11))
                .foregroundStyle(color(node.color) ?? .white)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .frame(maxWidth: node.style == "fill" ? .infinity : nil)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
        case "checkbox":
            Button { if let action = node.action { onAction(action, node.arg) } } label: {
                HStack(spacing: 6) {
                    Image(systemName: (node.value ?? 0) > 0 ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle((node.value ?? 0) > 0 ? (color(node.color) ?? .green) : .gray)
                    Text(node.text ?? "").font(.system(size: 12)).lineLimit(1)
                }
            }
            .buttonStyle(.plain)
        case "progress":
            ProgressView(value: min(max(node.value ?? 0, 0), 1))
                .tint(color(node.color) ?? .accentColor)
        case "divider":
            Divider()
        case "spacer":
            Spacer(minLength: 0)
        default:
            EmptyView()
        }
    }

    private var kids: some View {
        ForEach(Array((node.children ?? []).enumerated()), id: \.offset) { _, child in
            PluginNodeView(node: child, onAction: onAction)
        }
    }

    private func font(_ style: String?) -> Font {
        switch style {
        case "title": return .system(size: 13, weight: .semibold)
        case "caption": return .system(size: 10)
        case "mono": return .system(size: 11, design: .monospaced)
        default: return .system(size: 12)
        }
    }

    private func color(_ name: String?) -> Color? {
        switch name {
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "blue": return .blue
        case "purple": return .purple
        case "pink": return .pink
        case "gray": return .gray
        case "white": return .white
        default: return nil
        }
    }
}
