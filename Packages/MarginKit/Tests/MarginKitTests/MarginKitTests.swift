import Testing
@testable import MarginKit

struct MarginKitTests {
    @Test func schemaVersionIsSet() {
        #expect(MarginKit.schemaVersion >= 1)
    }
}
