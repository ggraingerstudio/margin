import CoreGraphics

/// Vertical room on the Notes page and in an open note's sidebar. Looser than the Figma
/// frames (N1.1, N10.1) on purpose: at their sizes the page read as cramped.
enum NoteLayout {
    /// A one-line row: a note in a folder or the sidebar, or a folder's name.
    static let rowHeight: CGFloat = 32
    /// Between one-line rows, so hover fills don't touch.
    static let rowGap: CGFloat = 2
    /// Between the page's parts: title, search, columns, and the sections in them.
    static let sectionGap: CGFloat = 20
    /// Above a heading or the first folder in the sidebar.
    static let sidebarGap: CGFloat = 16
    /// Under an open folder's notes, before the next folder.
    static let folderGap: CGFloat = 10
    /// Above and below the text of a two-line row.
    static let notePadding: CGFloat = 14
    /// Between a note's title and the line under it.
    static let titleGap: CGFloat = 4
}
