#if DEBUG
    import AppKit
    import MarginKit
    import MarginStore

    /// Takes the App Store screenshots (GGS-234): opens each screen on sample data, saves a picture
    /// of the panel and quits. Run it with `make screenshots`, never by hand.
    ///
    /// The panel draws itself into the picture, so this needs no Screen Recording permission and
    /// nothing else on the display can end up in it.
    extension PanelController {
        static let screenshotsKey = "MarginScreenshots"

        /// How many pixels per point. The layouts show the panel a little larger than life at 2x.
        private static let screenshotScale = 4

        private struct ScreenshotError: Error {
            var message: String
        }

        func takeScreenshots(into folder: URL) async {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try await wait(for: "the sample data") { self.home.contents != nil }
                try await homeScreenshots(into: folder)
                try await listScreenshot(into: folder)
                try await noteScreenshot(into: folder)
                try await templateScreenshot(into: folder)
                exit(EXIT_SUCCESS)
            } catch {
                let message = (error as? ScreenshotError)?.message ?? error.localizedDescription
                FileHandle.standardError.write(Data("Couldn't take the screenshots: \(message)\n".utf8))
                exit(EXIT_FAILURE)
            }
        }

        private func homeScreenshots(into folder: URL) async throws {
            open(on: .home)
            try await settle()
            // A click elsewhere would close the panel.
            removeMonitors()
            try save("mac-1-home", in: folder)

            home.draft = "Call dentist tmrw 9am #personal !high"
            _ = home.dismissSuggestions()
            try await settle()
            try save("mac-2-capture", in: folder)
            home.draft = ""
        }

        private func listScreenshot(into folder: URL) async throws {
            guard let list = home.lists.first(where: { $0.title.hasPrefix("Release") }) else {
                throw ScreenshotError(message: "the sample release list is missing")
            }
            model.router.go(to: .list(id: list.id.uuidString))
            try await settle()
            try save("mac-3-list", in: folder)
        }

        /// A line made into a to-do, and the next one still being written.
        private func noteScreenshot(into folder: URL) async throws {
            try await wait(for: "the sample notes") { !self.notes.all.isEmpty }
            guard let note = notes.all.first(where: { $0.title.hasPrefix("Standup") }) else {
                throw ScreenshotError(message: "the sample standup note is missing")
            }
            model.router.go(to: .note(id: note.id.uuidString))
            try await wait(for: "the note's text") { self.notes.editor?.textView?.window != nil }
            try await settle()
            guard let editor = notes.editor, let text = editor.textView else {
                throw ScreenshotError(message: "the note didn't open")
            }
            let blockers = (text.string as NSString).range(of: "\n## Blockers")
            guard blockers.location != NSNotFound else {
                throw ScreenshotError(message: "the sample standup note has no Blockers heading")
            }
            panel.makeFirstResponder(text)
            text.setSelectedRange(NSRange(location: blockers.location, length: 0))
            text.insertText("\nAsk IT for the signing cert", replacementRange: text.selectedRange())
            _ = editor.commandReturn(choosingList: false)
            try await wait(for: "the to-do") { !editor.todos.isEmpty }
            try await settle()

            let next = (text.string as NSString).range(of: "\n## Blockers")
            text.setSelectedRange(NSRange(location: next.location, length: 0))
            text.insertText("\nSend Dana the onboarding copy by Thu", replacementRange: text.selectedRange())
            try await settle()
            try save("mac-4-note", in: folder)
        }

        /// A new list with `/` typed in it.
        private func templateScreenshot(into folder: URL) async throws {
            let body = """
            ## Build
            Bump version
            Changelog
            Tag release
            ## Distribute
            Notarize macOS build
            Windows installer
            ## Announce
            Draft post
            Post in Discord
            """
            try await commands.perform(.addTemplate(
                id: UUID(),
                name: "Release checklist",
                command: "/release",
                body: TemplateText.lines(from: body)
            ))
            let id = lists.startDraft()
            lists.draftTitle = "Release v0.4"
            guard await lists.createDraft() else {
                throw ScreenshotError(message: "the new list wasn't saved")
            }
            model.router.go(to: .list(id: id.uuidString))
            try await wait(for: "the new list") { self.lists.contents?.list.id == id }
            try await settle()
            lists.editor.newTasks[id] = "/"
            lists.editor.focus = .newTask
            try await settle()
            try save("mac-5-templates", in: folder)
        }

        /// Lets animations finish, and takes away any toast.
        private func settle() async throws {
            try await Task.sleep(for: .seconds(1))
            model.toasts.dismiss()
            try await Task.sleep(for: .seconds(1))
        }

        private func wait(for what: String, until isReady: @MainActor () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(10)
            while !isReady() {
                guard ContinuousClock.now < deadline else {
                    throw ScreenshotError(message: "waited too long for \(what)")
                }
                try await Task.sleep(for: .milliseconds(50))
            }
        }

        /// Saves the open panel, with clear corners, as a PNG.
        private func save(_ name: String, in folder: URL) throws {
            guard let view = panel.contentView else { throw ScreenshotError(message: "the panel is empty") }
            let size = CGSize(width: model.openWidth, height: model.openHeight)
            let area = CGRect(
                x: (view.bounds.width - size.width) / 2,
                y: view.isFlipped ? 0 : view.bounds.height - size.height,
                width: size.width,
                height: size.height
            )
            guard let picture = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width) * Self.screenshotScale,
                pixelsHigh: Int(size.height) * Self.screenshotScale,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else { throw ScreenshotError(message: "there's no room for a picture") }
            picture.size = size
            view.cacheDisplay(in: area, to: picture)
            guard let png = picture.representation(using: .png, properties: [:]) else {
                throw ScreenshotError(message: "\(name) couldn't be made into a PNG")
            }
            let file = folder.appending(path: "\(name).png")
            try png.write(to: file)
            print("  \(file.path)  \(picture.pixelsWide) × \(picture.pixelsHigh)")
        }
    }
#endif
