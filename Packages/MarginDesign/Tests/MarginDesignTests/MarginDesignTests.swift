import Testing
@testable import MarginDesign

@Suite struct MarginDesignTests {
    @Test func moduleLoads() {
        _ = MarginDesign.highlighter
    }
}
