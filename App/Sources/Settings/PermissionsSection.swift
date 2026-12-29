import MarginDesign
import MarginMCP
import SwiftUI

/// Settings → Permissions: what each connected AI app may do, without going back through
/// Connect. The same switches as Connect's step 2.
struct PermissionsSection: View {
    let model: ConnectionsModel

    private var connected: [AIClient] {
        AIClient.allCases.filter { model.status($0) != nil }
    }

    var body: some View {
        SettingsGroup(
            title: "Permissions",
            searches: SettingsSearchIndex.permissions + connected.map(\.name)
        ) {
            if connected.isEmpty {
                SettingsRow(
                    title: "No AI app connected",
                    detail: "Connect one above, then choose what it may do here.",
                    also: SettingsSearchIndex.permissions
                ) { EmptyView() }
            }
            ForEach(Array(connected.enumerated()), id: \.element) { index, kind in
                if index > 0 {
                    RowDivider()
                }
                // Each row names its app, so it still makes sense alone in search results.
                let app = kind == .other ? "another app" : kind.name
                PermissionRow(
                    kind: kind,
                    permission: .addTodos,
                    title: "Let \(app) add and change things",
                    model: model
                )
                RowDivider()
                PermissionRow(kind: kind, permission: .read, title: "Let \(app) read lists and notes", model: model)
                RowDivider()
                PermissionRow(
                    kind: kind,
                    permission: .completeOrDelete,
                    title: "Let \(app) check off, skip or delete",
                    model: model
                )
            }
        }
    }
}

/// One switch for one app. Used here and on Connect.
struct PermissionRow: View {
    let kind: AIClient
    let permission: MCPPermission
    let title: String
    let model: ConnectionsModel

    var body: some View {
        SettingsRow(title: title, detail: detail, also: also) {
            MarginSwitch(
                isOn: Binding(
                    get: { model.clients[kind]?.permissions.allows(permission) ?? false },
                    set: { model.setPermission(permission, to: $0, for: kind) }
                ),
                label: title,
                target: .setting("permission.\(kind.rawValue).\(permission.rawValue)")
            )
        }
    }

    private var detail: String? {
        switch permission {
        case .addTodos: "What it adds shows “from \(kind.sourceName)”"
        case .read: nil
        case .completeOrDelete: "Off by default. ⌘Z undoes anything it does."
        }
    }

    private var also: [String] {
        ["permission", "allow", "AI"] + (permission == .completeOrDelete ? ["destructive", "remove", "complete"] : [])
    }
}
