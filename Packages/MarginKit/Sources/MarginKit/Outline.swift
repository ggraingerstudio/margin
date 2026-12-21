import Foundation

/// One line of a list as it is shown: the item and how far it is indented.
public struct OutlineRow: Identifiable, Hashable, Sendable {
    public var item: Item
    public var depth: Int

    public var id: UUID {
        item.id
    }

    public init(item: Item, depth: Int) {
        self.item = item
        self.depth = depth
    }
}

public enum Outline {
    /// Levels a list can nest (spec § Lists, L2).
    public static let maxDepth = 4

    /// Items from one list in reading order: each parent, then its children. A child whose
    /// parent isn't in `items` shows at the top level rather than disappearing.
    public static func rows(_ items: [Item]) -> [OutlineRow] {
        let ids = Set(items.map(\.id))
        let children = Dictionary(grouping: items) { item in
            item.parentID.flatMap { ids.contains($0) ? $0 : nil }
        }.mapValues { $0.sorted(by: precedes) }

        var rows: [OutlineRow] = []
        func append(childrenOf parent: UUID?, depth: Int) {
            for item in children[parent] ?? [] {
                rows.append(OutlineRow(item: item, depth: depth))
                append(childrenOf: item.id, depth: depth + 1)
            }
        }
        append(childrenOf: nil, depth: 0)
        return rows
    }

    /// Sibling order. Equal keys fall back to the id so the order never flickers.
    private static func precedes(_ lhs: Item, _ rhs: Item) -> Bool {
        (lhs.sortKey, lhs.id.uuidString) < (rhs.sortKey, rhs.id.uuidString)
    }
}
