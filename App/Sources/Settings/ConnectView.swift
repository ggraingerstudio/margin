import AppKit
import MarginDesign
import MarginMCP
import SwiftUI

/// Settings → Connections: one row per AI app (Figma H3.1).
struct ConnectionsSection: View {
    let model: ConnectionsModel
    let onConnect: (AIClient) -> Void
    @Environment(\.marginPalette) private var palette

    var body: some View {
        SettingsGroup(title: "Connections", searches: SettingsSearchIndex.connections) {
            ForEach(Array(AIClient.allCases.enumerated()), id: \.element) { index, kind in
                if index > 0 {
                    RowDivider()
                }
                SettingsRow(title: kind.name, detail: detail(kind)) {
                    if let status = model.status(kind) {
                        HStack(spacing: 6) {
                            Circle().fill(palette.done).frame(width: 6, height: 6)
                            Text(status.hasPrefix("Connected") ? "Connected" : "Set up")
                                .marginText(.small)
                                .foregroundStyle(Color.Margin.textSecondary)
                        }
                        SettingsButton(title: "Edit", target: .setting("connect.\(kind.rawValue)")) { onConnect(kind) }
                    } else {
                        SettingsButton(title: "Connect", target: .setting("connect.\(kind.rawValue)")) {
                            onConnect(kind)
                        }
                    }
                }
            }
        }
    }

    private func detail(_ kind: AIClient) -> String? {
        if let status = model.status(kind), let client = model.clients[kind] {
            let can = [
                client.permissions.addTodos ? "add, change" : nil,
                client.permissions.read ? "read" : nil,
                client.permissions.completeOrDelete ? "complete" : nil,
            ].compactMap(\.self)
            return status + (can.isEmpty ? " · can't do anything" : " · can \(can.joined(separator: ", "))")
        }
        return kind == .other ? "Cursor, Claude Code, anything that speaks MCP" : nil
    }
}

/// Connect an AI app (Figma H3.2 52:8215): what to paste into it, and what it may do.
struct ConnectView: View {
    let kind: AIClient
    let model: ConnectionsModel
    let onBack: () -> Void
    @State private var copied = false
    @Environment(\.marginPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button(action: cancel) { Image(systemName: "chevron.left") }
                    .buttonStyle(.margin(.icon))
                    .accessibilityLabel("Back")
                    .keyTarget(.back, action: cancel)
                PageTitle(title: "Connect \(kind.name)", detail: "Model Context Protocol")
            }
            step1
            SettingsGroup(title: "2 · What it can do") {
                permission(
                    .addTodos,
                    "Add and change to-dos, notes and lists",
                    detail: "What it adds shows “from \(kind.sourceName)”"
                )
                RowDivider()
                permission(.read, "Read lists and notes", detail: nil)
                RowDivider()
                permission(
                    .completeOrDelete,
                    "Check off, skip or delete",
                    detail: "Off by default. ⌘Z undoes anything it does."
                )
            }
            HStack(spacing: 8) {
                if model.status(kind) != nil {
                    SettingsButton(title: "Disconnect", target: .setting("disconnect")) {
                        model.disconnect(kind)
                        onBack()
                    }
                }
                Spacer()
                SettingsButton(title: "Cancel", target: .setting("cancel"), action: cancel)
                Button("Done", action: done)
                    .buttonStyle(.margin(.primary))
                    .keyTarget(.setting("done"), action: done)
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .onAppear { model.begin(kind) }
    }

    private var step1: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind == .claude ? "1 · Add this to Claude’s MCP settings" : "1 · Add this server")
                    .marginText(.bodyStrong)
                    .foregroundStyle(Color.Margin.textPrimary)
                Spacer()
                Button(action: copy) {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .marginText(.small)
                        .foregroundStyle(copied ? palette.done : Color.Margin.textMuted)
                }
                .buttonStyle(.plain)
                .keyTarget(.setting("copy"), action: copy)
            }
            Text(model.setup(for: kind))
                .marginText(.monoID)
                .foregroundStyle(Color.Margin.textSecondary)
                .textSelection(.enabled)
                .lineLimit(nil)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.Margin.bgInk, in: RoundedRectangle(cornerRadius: 8))
            Text(hint)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Circle()
                    .fill(model.isRunning ? palette.done : palette.overdue)
                    .frame(width: 6, height: 6)
                Text(serverLine)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textSecondary)
            }
        }
        .padding(12)
        .background(Color.Margin.bgPanel, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
    }

    private var hint: String {
        switch kind {
        case .claude:
            "Claude → Settings → Developer → Edit Config, inside \"mcpServers\". Then restart Claude."
        case .chatgpt:
            "ChatGPT → Settings → Connectors → Advanced → Developer mode, then add a server with this "
                + "address and header."
        case .other:
            "Paste it into the app's MCP servers. Apps that only run commands can use "
                + "\(ConnectionsModel.bridgePath) --token <the token above>."
        }
    }

    private var serverLine: String {
        switch model.serverState {
        case .running: "Server running on this Mac · nothing leaves it"
        case .starting: "Starting the server…"
        case .stopped: "The server isn't running"
        case let .failed(reason): "The server couldn't start: \(reason)"
        }
    }

    private func permission(_ permission: MCPPermission, _ title: String, detail: String?) -> some View {
        SettingsRow(title: title, detail: detail) {
            MarginSwitch(
                isOn: Binding(
                    get: { model.clients[kind]?.permissions.allows(permission) ?? false },
                    set: { model.setPermission(permission, to: $0, for: kind) }
                ),
                label: title,
                target: .setting("permission.\(permission.rawValue)")
            )
        }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.setup(for: kind), forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private func cancel() {
        model.cancel(kind)
        onBack()
    }

    private func done() {
        model.done(kind)
        onBack()
    }
}

extension MCPClient.Kind: @retroactive Identifiable {
    public var id: String {
        rawValue
    }
}
