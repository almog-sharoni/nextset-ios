import Testing

// TEMPORARY: proves that CI reports a failing Swift Testing expectation. Removed in the next commit.
@Suite("Deliberate failure")
struct DeliberateFailureTests {
    @Test("One plus one is three")
    func arithmetic() {
        let sum = 1 + 1
        #expect(sum == 3, "deliberate failure to exercise the CI error summary")
    }
}
