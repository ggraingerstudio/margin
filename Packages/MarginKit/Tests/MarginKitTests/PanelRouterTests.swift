import Foundation
import Testing
@testable import MarginKit

struct PanelRouterTests {
    @Test func startsOnHome() {
        let router = PanelRouter()
        #expect(router.current == .home)
        #expect(!router.canGoBack)
    }

    @Test func listDetailGoesBackToLists() {
        var router = PanelRouter()
        router.go(to: .lists)
        router.push(.list(id: "a"))
        #expect(router.current.section == .lists)
        router.back()
        #expect(router.stack == [.lists])
        router.back()
        #expect(router.stack == [.lists])
    }

    @Test func openingADetailDirectlyKeepsItsIndexUnderneath() {
        var router = PanelRouter()
        router.go(to: .note(id: "n"))
        #expect(router.stack == [.notes, .note(id: "n")])
    }

    @Test func pushedScreenReturnsToWhereItCameFrom() {
        var router = PanelRouter(.search)
        router.push(.note(id: "n"))
        router.push(.note(id: "n"))
        #expect(router.stack == [.search, .note(id: "n")])
        router.back()
        #expect(router.current == .search)
    }

    @Test func navItemReturnsToTheSectionRoot() {
        var router = PanelRouter(.list(id: "a"))
        router.go(to: .lists)
        #expect(router.stack == [.lists])
    }

    @Test(arguments: PanelSection.allCases)
    func everySectionHasARootAndALink(section: PanelSection) throws {
        let link = try #require(URL(string: "margin://\(section.rawValue)"))
        #expect(PanelRoute(link: link) == PanelRoute(section))
        #expect(PanelRoute(section).section == section)
    }

    @Test(arguments: [
        ("margin://note/abc-1", PanelRoute.note(id: "abc-1")),
        ("MARGIN://List/42", .list(id: "42")),
        ("margin://home/", .home),
    ])
    func parsesLinks(link: String, route: PanelRoute) throws {
        #expect(try PanelRoute(link: #require(URL(string: link))) == route)
    }

    @Test(arguments: ["https://note/abc", "margin://note", "margin://note/a/b", "margin://home/x", "margin://nope"])
    func rejectsOtherLinks(link: String) throws {
        #expect(try PanelRoute(link: #require(URL(string: link))) == nil)
    }
}
