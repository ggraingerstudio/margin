import Foundation
import MarginKit
import MarginStore
import Observation

/// The Search screen (spec: Search, GGS-116): notes and to-dos containing every word typed.
/// `#tag` finds notes with that tag instead.
@MainActor
@Observable
final class SearchModel {
    struct NoteHit: Identifiable, Hashable {
        var id: UUID
        var title: String
        var snippet: String
        var updatedAt: Date
    }

    var query = "" {
        didSet {
            if query != oldValue {
                run()
            }
        }
    }

    private(set) var notes: [NoteHit] = []
    private(set) var todos: [SearchResults.ItemMatch] = []
    /// The query the results are for; nil before the first search finishes.
    private(set) var answered: String?

    @ObservationIgnored private let database: MarginDatabase
    @ObservationIgnored private let notesModel: NotesModel
    @ObservationIgnored private var searching: Task<Void, Never>?

    init(database: MarginDatabase, notes: NotesModel) {
        self.database = database
        notesModel = notes
    }

    var trimmed: String {
        query.trimmingCharacters(in: .whitespaces)
    }

    var isEmpty: Bool {
        notes.isEmpty && todos.isEmpty
    }

    /// Every result's id, notes first, in the order they show.
    var order: [UUID] {
        notes.map(\.id) + todos.map(\.id)
    }

    /// Starts over, as the screen opens.
    func reset() {
        query = ""
    }

    private func run() {
        searching?.cancel()
        let text = trimmed
        guard !text.isEmpty else {
            notes = []
            todos = []
            answered = nil
            return
        }
        if text.hasPrefix("#") {
            let tag = text.dropFirst().lowercased()
            notes = notesModel.all
                .filter { note in note.tags.contains { $0.lowercased().hasPrefix(tag) } }
                .map { NoteHit(id: $0.id, title: $0.displayTitle, snippet: $0.previewLine, updatedAt: $0.updatedAt) }
            todos = []
            answered = text
            return
        }
        searching = Task { [database] in
            // Waits for a pause in typing, so each key doesn't start a search.
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled, let found = try? await database.search(text, limit: 30),
                  !Task.isCancelled
            else { return }
            notes = found.notes.map {
                NoteHit(
                    id: $0.id,
                    title: $0.title.isEmpty ? "Untitled" : $0.title,
                    snippet: $0.snippet,
                    updatedAt: $0.updatedAt
                )
            }
            todos = found.items.filter { $0.item.kind == .task }
            answered = text
        }
    }
}
