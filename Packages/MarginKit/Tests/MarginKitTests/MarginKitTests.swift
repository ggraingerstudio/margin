import Testing
@testable import MarginKit

@Suite struct MarginKitTests {
    @Test func schemaVersionIsSet() {
        #expect(MarginKit.schemaVersion >= 1)
    }
}
