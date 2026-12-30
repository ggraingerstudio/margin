import Foundation
import Testing
@testable import MarginKit

struct ShortcutMapTests {
    @Test func defaultsHaveNoClashes() {
        let map = ShortcutMap()
        for command in ShortcutCommand.allCases {
            for combo in command.defaults {
                #expect(map.commands(for: combo) == [command], "\(command) shares \(combo)")
            }
        }
    }

    @Test func rebindingReplacesTheDefault() {
        var map = ShortcutMap()
        #expect(map.set(KeyCombo(KeyCodes.n, [.command, .option]), for: .newItem) == nil)
        #expect(map.combos(for: .newItem) == [KeyCombo(KeyCodes.n, [.command, .option])])
        #expect(map.commands(for: KeyCombo(KeyCodes.n, .command)).isEmpty)
    }

    @Test func refusesKeysAnotherCommandHas() {
        var map = ShortcutMap()
        #expect(map.set(KeyCombo(KeyCodes.z, .command), for: .search) == .taken(by: .undo))
        #expect(map.combos(for: .search) == ShortcutCommand.search.defaults)
    }

    @Test func panelCommandsNeedAModifier() {
        var map = ShortcutMap()
        #expect(map.set(KeyCombo(KeyCodes.f), for: .search) == .needsModifier)
        #expect(map.set(KeyCombo(KeyCodes.f, .shift), for: .search) == .needsModifier)
        // A selected task's keys can be a bare letter.
        #expect(map.set(KeyCombo(KeyCodes.a), for: .dueDate) == nil)
    }

    @Test func fixedKeysStayFixed() {
        var map = ShortcutMap()
        #expect(map.set(KeyCombo(KeyCodes.upArrow), for: .skip) == .reserved)
        #expect(map.set(KeyCombo(KeyCodes.returnKey, .command), for: .search) == .reserved)
        // Arrows with ⌘ are fair game.
        #expect(map.set(KeyCombo(KeyCodes.upArrow, .command), for: .search) == nil)
    }

    @Test func clearAndReset() {
        var map = ShortcutMap()
        map.clear(.link)
        #expect(map.combos(for: .link).isEmpty)
        // Cleared keys are free for something else.
        #expect(map.set(KeyCombo(KeyCodes.k, .command), for: .search) == nil)
        map.resetAll()
        #expect(map.isDefault)
        #expect(map.combos(for: .link) == ShortcutCommand.link.defaults)
    }

    @Test func settingTheDefaultForgetsTheChange() {
        var map = ShortcutMap()
        map.set(KeyCombo(KeyCodes.n, [.command, .option]), for: .newItem)
        map.set(KeyCombo(KeyCodes.n, .command), for: .newItem)
        #expect(map.isDefault)
    }

    @Test func roundTripsThroughJSON() throws {
        var map = ShortcutMap()
        map.set(KeyCombo(KeyCodes.d, .shift), for: .dueDate)
        map.clear(.fold)
        let data = try JSONEncoder().encode(map)
        #expect(try JSONDecoder().decode(ShortcutMap.self, from: data) == map)
    }
}
