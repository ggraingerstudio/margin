import Testing
@testable import MarginMCP

@Suite struct MarginMCPTests {
    @Test func bindsToLoopbackOnly() {
        #expect(MarginMCP.host == "127.0.0.1")
    }
}
